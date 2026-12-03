import Foundation

/// Organiza uma reunião com o Claude (especificação, seção 11.1): monta o pedido, divide a reunião
/// longa em partes, confere cada resposta e devolve o que vira o `.md`. Quem fala com o Claude é um
/// `ClaudeRunning`, o mesmo do começo ao fim de uma reunião.
public struct MeetingOrganizer: Sendable {
  /// Quanto de transcrição uma chamada de limpeza leva. A resposta tem o tamanho das falas que
  /// entram, e este é folgado para o limite de resposta.
  public static let defaultPartCharacters = 24_000
  /// Quantas vezes a mais uma chamada recusada é refeita antes de a organização falhar.
  static let retriesPerCall = 2

  private let resolve: @Sendable () throws -> any ClaudeRunning
  private let partCharacters: Int

  public init(claude: any ClaudeRunning, partCharacters: Int = defaultPartCharacters) {
    self.init(resolving: { claude }, partCharacters: partCharacters)
  }

  /// `resolve` diz quem fala com o Claude no começo de cada reunião: uma troca nas Configurações
  /// vale na seguinte, e nenhuma reunião mistura os dois. Se não der para escolher, lança a
  /// `OrganizationFailure` que o painel mostra.
  public init(
    resolving resolve: @escaping @Sendable () throws -> any ClaudeRunning,
    partCharacters: Int = defaultPartCharacters
  ) {
    self.resolve = resolve
    self.partCharacters = partCharacters
  }

  /// Se há o que organizar: alguma fala com texto.
  public static func canOrganize(_ document: SessionDocument) -> Bool {
    document.utterances.contains { !MarkdownRenderer.singleLine($0.text).isEmpty }
  }

  /// Falha com `OrganizationFailure`, ou com `CancellationError` se a tarefa foi cancelada.
  @concurrent
  public func organize(
    _ document: SessionDocument, vocabulary: [String] = [], timeZone: TimeZone = .current
  ) async throws -> OrganizedMeeting {
    do {
      return try await organize(
        document, vocabulary: vocabulary, timeZone: timeZone, resuming: OrganizationProgress()
      ) { _ in }
    } catch let stop as OrganizationStop {
      throw stop.failure
    }
  }

  /// O mesmo, continuando do que já passou: a visão geral e as partes de `progress` cujo pedido
  /// não mudou não vão de novo. `journal` recebe o que vale guardar antes da chamada seguinte. Uma
  /// chamada que falha sai como `OrganizationStop`, que diz qual foi.
  @concurrent
  func organize(
    _ document: SessionDocument, vocabulary: [String], timeZone: TimeZone,
    resuming progress: OrganizationProgress,
    journal: @escaping @Sendable (OrganizationEvent) async -> Void
  ) async throws -> OrganizedMeeting {
    let claude = Caller(claude: try resolve(), journal: journal)
    let transcript = NumberedTranscript(
      document: document, vocabulary: vocabulary, timeZone: timeZone)
    return transcript.length <= partCharacters
      ? try await organizeWhole(transcript, with: claude)
      : try await organizeInParts(transcript, with: claude, resuming: progress)
  }

  private func organizeWhole(_ transcript: NumberedTranscript, with claude: Caller) async throws
    -> OrganizedMeeting
  {
    let lines = transcript.lines[...]
    return try await claude.ask(
      .whole, OrganizationInstructions.wholeMeeting, transcript.input(lines), effort: .medium
    ) { reply throws(OrganizationResponse.Refusal) in
      let response = try OrganizationResponse(
        reply, expecting: OrganizationResponse.Section.allCases)
      return OrganizedMeeting(
        summary: try response.text(.summary), decisions: try response.text(.decisions),
        tasks: try response.text(.tasks), topics: try response.topics(covering: lines))
    }
  }

  /// Reunião longa: o resumo, as decisões e as tarefas saem de uma passada sobre a reunião
  /// inteira, e as falas limpas vão em partes, uma de cada vez. O que já passou fica guardado;
  /// uma chamada que falha de vez encerra, porque as seguintes só gastariam o plano.
  private func organizeInParts(
    _ transcript: NumberedTranscript, with claude: Caller, resuming saved: OrganizationProgress
  ) async throws -> OrganizedMeeting {
    var progress = saved
    let overview = try await overview(of: transcript, with: claude, saved: progress.overview)
    if overview != progress.overview {
      progress.overview = overview
      await claude.journal(.progress(progress))
    }
    var result = OrganizedMeeting(
      summary: overview.summary, decisions: overview.decisions, tasks: overview.tasks, topics: [])

    let parts = transcript.parts(upTo: partCharacters)
    for (index, part) in parts.enumerated() {
      let current = result.topics.last?.title
      var note = "Parte \(index + 1) de \(parts.count) de uma reunião longa."
      if let current {
        note +=
          " O assunto em andamento é: \(current). Se a conversa continua nele, use o mesmo título."
      }
      let input = transcript.input(part, notes: [note])
      let key = OrganizationProgress.key(OrganizationInstructions.transcriptPart, input)
      let topics: [OrganizedMeeting.Topic]
      if let done = progress.topics(for: key, covering: part) {
        topics = done
      } else {
        topics = try await claude.ask(
          .part(index + 1, of: parts.count), OrganizationInstructions.transcriptPart, input,
          effort: .low
        ) { reply throws(OrganizationResponse.Refusal) in
          try OrganizationResponse(reply, expecting: [.transcript])
            .topics(covering: part, continuing: current)
        }
        progress.parts[key] = topics
        await claude.journal(.progress(progress))
      }
      for topic in topics {
        if let last = result.topics.indices.last, result.topics[last].title == topic.title {
          result.topics[last].passages += topic.passages
        } else {
          result.topics.append(topic)
        }
      }
    }
    return result
  }

  /// A visão geral da reunião longa: a guardada, se o pedido é o mesmo, ou uma nova.
  private func overview(
    of transcript: NumberedTranscript, with claude: Caller, saved: OrganizationProgress.Overview?
  ) async throws -> OrganizationProgress.Overview {
    let input = transcript.input(transcript.lines[...])
    let key = OrganizationProgress.key(OrganizationInstructions.overview, input)
    if let saved, saved.request == key { return saved }
    return try await claude.ask(
      .overview, OrganizationInstructions.overview, input, effort: .medium
    ) { reply throws(OrganizationResponse.Refusal) in
      let response = try OrganizationResponse(reply, expecting: [.summary, .decisions, .tasks])
      return OrganizationProgress.Overview(
        request: key, summary: try response.text(.summary),
        decisions: try response.text(.decisions), tasks: try response.text(.tasks))
    }
  }

  /// Quem faz as chamadas de uma reunião: o mesmo Claude do começo ao fim, e quem anota o que
  /// acontece.
  private struct Caller: Sendable {
    let claude: any ClaudeRunning
    let journal: @Sendable (OrganizationEvent) async -> Void

    /// Uma chamada, conferida por `check`. A resposta recusada repete só esta chamada, com esforço
    /// médio e a categoria da recusa; as outras falhas encerram na hora.
    func ask<Value>(
      _ call: OrganizationCall, _ instructions: String, _ input: String,
      effort: ClaudeRequest.Effort,
      check: @Sendable (String) throws(OrganizationResponse.Refusal) -> Value
    ) async throws -> Value {
      var request = ClaudeRequest(instructions: instructions, input: input, effort: effort)
      var attempt = 1
      while true {
        try Task.checkCancellation()
        var reply: String?
        let refusal: OrganizationResponse.Refusal
        do {
          let text = try await claude.reply(to: request)
          try Task.checkCancellation()
          reply = text
          return try check(text)
        } catch let error as OrganizationResponse.Refusal {
          refusal = error
        } catch OrganizationFailure.rejected(let rejection) {
          // Quem fala com o Claude também recusa: a resposta cortada no limite de tamanho.
          refusal = OrganizationResponse.Refusal(rejection: rejection)
        } catch let failure as OrganizationFailure {
          throw OrganizationStop(
            failure: failure, diagnosis: OrganizationDiagnosis(call: call, attempts: attempt))
        }
        let diagnosis = OrganizationDiagnosis(
          call: call, attempts: attempt, rejection: refusal.rejection, line: refusal.line)
        await journal(.refused(diagnosis, reply: reply))
        guard attempt <= MeetingOrganizer.retriesPerCall else {
          throw OrganizationStop(failure: .rejected(refusal.rejection), diagnosis: diagnosis)
        }
        attempt += 1
        request = ClaudeRequest(
          instructions: OrganizationInstructions.retrying(instructions, after: refusal.rejection),
          input: input, effort: .medium)
      }
    }
  }
}
