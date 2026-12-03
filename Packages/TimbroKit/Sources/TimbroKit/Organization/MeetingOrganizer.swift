import Foundation

/// Organiza uma reunião com o Claude (especificação, seção 11.1): monta o pedido, divide a reunião
/// longa em partes, confere cada resposta e devolve o que vira o `.md`. O pedido que não passa
/// depois das repetições é dividido em metades: desistir é o último recurso. Quem fala com o Claude
/// é um `ClaudeRunning`, o mesmo do começo ao fim de uma reunião.
public struct MeetingOrganizer: Sendable {
  /// Quanto de transcrição uma chamada de limpeza leva. A resposta tem o tamanho das falas que
  /// entram, e este é folgado para o limite de resposta.
  public static let defaultPartCharacters = 24_000
  /// Acima disto, o resumo, as decisões e as tarefas saem de blocos juntados no fim. Uma chamada
  /// cobre até perto de duas horas de conversa; uma reunião de três horas vai em quatro blocos.
  public static let defaultOverviewCharacters = 96_000
  /// O menor pedaço em que um pedido que não passa é dividido. Cada metade continua grande o
  /// bastante para a conferência perceber uma fala resumida.
  public static let defaultSmallestPartCharacters = 1_500

  private let resolve: @Sendable () throws -> any ClaudeRunning
  private let partCharacters: Int
  private let overviewCharacters: Int
  private let smallestPartCharacters: Int

  public init(
    claude: any ClaudeRunning, partCharacters: Int = defaultPartCharacters,
    overviewCharacters: Int = defaultOverviewCharacters,
    smallestPartCharacters: Int = defaultSmallestPartCharacters
  ) {
    self.init(
      resolving: { claude }, partCharacters: partCharacters,
      overviewCharacters: overviewCharacters, smallestPartCharacters: smallestPartCharacters)
  }

  /// `resolve` diz quem fala com o Claude no começo de cada reunião: uma troca nas Configurações
  /// vale na seguinte, e nenhuma reunião mistura os dois. Se não der para escolher, lança a
  /// `OrganizationFailure` que o painel mostra.
  public init(
    resolving resolve: @escaping @Sendable () throws -> any ClaudeRunning,
    partCharacters: Int = defaultPartCharacters,
    overviewCharacters: Int = defaultOverviewCharacters,
    smallestPartCharacters: Int = defaultSmallestPartCharacters
  ) {
    self.resolve = resolve
    self.partCharacters = partCharacters
    self.overviewCharacters = overviewCharacters
    self.smallestPartCharacters = smallestPartCharacters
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

  /// O mesmo, continuando do que já passou: os pedidos de `progress` que não mudaram não vão de
  /// novo. `journal` recebe o que vale guardar antes da chamada seguinte. Uma chamada que falha de
  /// vez sai como `OrganizationStop`, que diz qual foi.
  @concurrent
  func organize(
    _ document: SessionDocument, vocabulary: [String], timeZone: TimeZone,
    resuming saved: OrganizationProgress,
    journal: @escaping @Sendable (OrganizationEvent) async -> Void
  ) async throws -> OrganizedMeeting {
    let claude = Caller(claude: try resolve(), journal: journal)
    let transcript = NumberedTranscript(
      document: document, vocabulary: vocabulary, timeZone: timeZone)
    var progress = saved
    if transcript.length <= partCharacters {
      let lines = transcript.lines[...]
      let input = transcript.input(lines)
      let key = OrganizationProgress.key(OrganizationInstructions.wholeMeeting, input)
      if !progress.isSplit(key) {
        do {
          return try await organizeWhole(lines, input, with: claude)
        } catch let stop as OrganizationStop where stop.canSplit {
          // Em visão geral e partes, cada pedido é menor e mais simples.
          await claude.split(stop.diagnosis.call, key, in: &progress)
        }
      }
    }
    return try await organizeInParts(transcript, with: claude, progress: &progress)
  }

  private func organizeWhole(
    _ lines: ArraySlice<NumberedTranscript.Line>, _ input: String, with claude: Caller
  ) async throws -> OrganizedMeeting {
    try await claude.ask(.whole, OrganizationInstructions.wholeMeeting, input, effort: .medium) {
      reply throws(OrganizationResponse.Refusal) in
      let response = try OrganizationResponse(
        reply, expecting: OrganizationResponse.Section.allCases)
      return OrganizedMeeting(
        summary: try response.text(.summary), decisions: try response.text(.decisions),
        tasks: try response.text(.tasks), topics: try response.topics(covering: lines))
    }
  }

  /// Reunião longa: primeiro o resumo, as decisões e as tarefas, depois as falas limpas em partes,
  /// uma de cada vez. O que já passou fica guardado; uma chamada que falha de vez encerra, porque
  /// as seguintes só gastariam o plano.
  private func organizeInParts(
    _ transcript: NumberedTranscript, with claude: Caller, progress: inout OrganizationProgress
  ) async throws -> OrganizedMeeting {
    let overview = try await overview(of: transcript, with: claude, progress: &progress)
    var topics: [OrganizedMeeting.Topic] = []
    let parts = transcript.parts(upTo: partCharacters)
    for (index, part) in parts.enumerated() {
      let cleaned = try await cleaned(
        part, of: transcript, call: .part(index + 1, of: parts.count),
        continuing: topics.last?.title, with: claude, progress: &progress)
      Self.append(cleaned, to: &topics)
    }
    return OrganizedMeeting(
      summary: overview.summary, decisions: overview.decisions, tasks: overview.tasks,
      topics: topics)
  }

  // MARK: Falas limpas

  /// As falas limpas de um trecho. O pedido que não passa é dividido em metades, na ordem.
  private func cleaned(
    _ lines: ArraySlice<NumberedTranscript.Line>, of transcript: NumberedTranscript,
    call: OrganizationCall, continuing: String?, with claude: Caller,
    progress: inout OrganizationProgress
  ) async throws -> [OrganizedMeeting.Topic] {
    var note = "Parte \(call.part ?? 1) de \(call.parts ?? 1) de uma reunião longa."
    if let continuing {
      note +=
        " O assunto em andamento é: \(continuing). Se a conversa continua nele, use o mesmo título."
    }
    let input = transcript.input(lines, notes: [note])
    let key = OrganizationProgress.key(OrganizationInstructions.transcriptPart, input)
    if let done = progress.topics(for: key, covering: lines) { return done }
    // No menor tamanho não há metades: o pedido passa, ou a organização para nele.
    guard let (first, second) = transcript.halves(of: lines, smallest: smallestPartCharacters)
    else {
      return try await claude.part(
        call, input, covering: lines, continuing: continuing, key: key, progress: &progress)
    }
    if !progress.isSplit(key) {
      do {
        return try await claude.part(
          call, input, covering: lines, continuing: continuing, key: key, progress: &progress)
      } catch let stop as OrganizationStop where stop.canSplit {
        await claude.split(call, key, in: &progress)
      }
    }
    var topics = try await cleaned(
      first, of: transcript, call: call.half(1), continuing: continuing, with: claude,
      progress: &progress)
    let rest = try await cleaned(
      second, of: transcript, call: call.half(2), continuing: topics.last?.title ?? continuing,
      with: claude, progress: &progress)
    Self.append(rest, to: &topics)
    return topics
  }

  /// Junta os assuntos de um trecho aos anteriores: o mesmo título em seguida é o mesmo assunto.
  private static func append(
    _ more: [OrganizedMeeting.Topic], to topics: inout [OrganizedMeeting.Topic]
  ) {
    for topic in more {
      if let last = topics.indices.last, topics[last].title == topic.title {
        topics[last].passages += topic.passages
      } else {
        topics.append(topic)
      }
    }
  }

  // MARK: Resumo, decisões e tarefas

  /// Até o limite, uma chamada sobre a reunião inteira. Acima dele, ou se ela não passa, uma por
  /// bloco e uma que junta tudo.
  private func overview(
    of transcript: NumberedTranscript, with claude: Caller, progress: inout OrganizationProgress
  ) async throws -> OrganizationProgress.Overview {
    var partials: [OrganizationProgress.Overview] = []
    if transcript.length <= overviewCharacters {
      partials = try await overviews(
        of: transcript.lines[...], in: transcript, call: .overview, with: claude,
        progress: &progress)
    } else {
      let blocks = transcript.parts(upTo: overviewCharacters / 2)
      for (index, block) in blocks.enumerated() {
        partials += try await overviews(
          of: block, in: transcript, call: .block(index + 1, of: blocks.count), with: claude,
          progress: &progress)
      }
    }
    if partials.count == 1 { return partials[0] }
    return try await merged(partials, of: transcript, with: claude, progress: &progress)
  }

  /// A visão geral de um trecho: uma, ou as das metades dele se o pedido não passa.
  private func overviews(
    of lines: ArraySlice<NumberedTranscript.Line>, in transcript: NumberedTranscript,
    call: OrganizationCall, with claude: Caller, progress: inout OrganizationProgress
  ) async throws -> [OrganizationProgress.Overview] {
    let isWholeMeeting = call == .overview
    let instructions =
      isWholeMeeting ? OrganizationInstructions.overview : OrganizationInstructions.blockOverview
    var notes: [String] = []
    if let block = call.part, let blocks = call.parts {
      notes = ["Bloco \(block) de \(blocks) de uma reunião muito longa."]
    }
    let input = transcript.input(lines, notes: notes)
    let key = OrganizationProgress.key(instructions, input)
    if let done = progress.overviews?[key] { return [done] }
    guard let (first, second) = transcript.halves(of: lines, smallest: smallestPartCharacters)
    else {
      return [try await claude.overview(call, instructions, input, key: key, progress: &progress)]
    }
    if !progress.isSplit(key) {
      do {
        return [
          try await claude.overview(call, instructions, input, key: key, progress: &progress)
        ]
      } catch let stop as OrganizationStop where stop.canSplit {
        await claude.split(call, key, in: &progress)
      }
    }
    let before = try await overviews(
      of: first, in: transcript, call: call.half(1), with: claude, progress: &progress)
    let after = try await overviews(
      of: second, in: transcript, call: call.half(2), with: claude, progress: &progress)
    return before + after
  }

  /// Junta as visões gerais parciais numa chamada final. Se ela não passa, o app junta sozinho: o
  /// resumo fica menos enxuto, e nada se perde.
  private func merged(
    _ partials: [OrganizationProgress.Overview], of transcript: NumberedTranscript,
    with claude: Caller, progress: inout OrganizationProgress
  ) async throws -> OrganizationProgress.Overview {
    let input = transcript.input(merging: partials)
    let key = OrganizationProgress.key(OrganizationInstructions.mergedOverview, input)
    if let done = progress.overviews?[key] { return done }
    do {
      return try await claude.overview(
        .merge, OrganizationInstructions.mergedOverview, input, key: key, progress: &progress)
    } catch let stop as OrganizationStop where stop.canSplit {
      let joined = OrganizationProgress.Overview(joining: partials)
      await claude.keep(joined, key: key, in: &progress)
      return joined
    }
  }

  /// Quem faz as chamadas de uma reunião: o mesmo Claude do começo ao fim, e quem anota o que
  /// acontece.
  private struct Caller: Sendable {
    let claude: any ClaudeRunning
    let journal: @Sendable (OrganizationEvent) async -> Void

    /// Uma chamada, conferida por `check`. A falha que repetir resolve repete só esta chamada; a
    /// resposta recusada volta com esforço médio e a categoria da recusa. O resto encerra na hora.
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
        var line: Int?
        let failure: OrganizationFailure
        do {
          let text = try await claude.reply(to: request)
          try Task.checkCancellation()
          reply = text
          return try check(text)
        } catch let refusal as OrganizationResponse.Refusal {
          (failure, line) = (.rejected(refusal.rejection), refusal.line)
        } catch let error as OrganizationFailure {
          // Também a recusa de quem fala com o Claude: a resposta cortada no limite de tamanho.
          failure = error
        }
        try Task.checkCancellation()
        var rejection: OrganizationRejection?
        if case .rejected(let value) = failure { rejection = value }
        let diagnosis = OrganizationDiagnosis(
          call: call, attempts: attempt, rejection: rejection, line: line)
        await journal(.attemptFailed(diagnosis, failure, reply: reply))
        guard let recovery = failure.recovery, attempt <= recovery.retries else {
          throw OrganizationStop(failure: failure, diagnosis: diagnosis)
        }
        attempt += 1
        if let rejection {
          request = ClaudeRequest(
            instructions: OrganizationInstructions.retrying(instructions, after: rejection),
            input: input, effort: .medium)
        }
      }
    }

    /// As falas limpas de um trecho, pedidas, conferidas e guardadas.
    func part(
      _ call: OrganizationCall, _ input: String,
      covering lines: ArraySlice<NumberedTranscript.Line>, continuing: String?, key: String,
      progress: inout OrganizationProgress
    ) async throws -> [OrganizedMeeting.Topic] {
      let topics = try await ask(
        call, OrganizationInstructions.transcriptPart, input, effort: .low
      ) { reply throws(OrganizationResponse.Refusal) in
        try OrganizationResponse(reply, expecting: [.transcript])
          .topics(covering: lines, continuing: continuing)
      }
      progress.parts[key] = topics
      await journal(.progress(progress))
      return topics
    }

    /// Uma visão geral, pedida, conferida e guardada.
    func overview(
      _ call: OrganizationCall, _ instructions: String, _ input: String, key: String,
      progress: inout OrganizationProgress
    ) async throws -> OrganizationProgress.Overview {
      let overview = try await ask(call, instructions, input, effort: .medium) {
        reply throws(OrganizationResponse.Refusal) in
        let response = try OrganizationResponse(reply, expecting: [.summary, .decisions, .tasks])
        return OrganizationProgress.Overview(
          summary: try response.text(.summary), decisions: try response.text(.decisions),
          tasks: try response.text(.tasks))
      }
      await keep(overview, key: key, in: &progress)
      return overview
    }

    func keep(
      _ overview: OrganizationProgress.Overview, key: String,
      in progress: inout OrganizationProgress
    ) async {
      progress.overviews = (progress.overviews ?? [:]).merging([key: overview]) { $1 }
      await journal(.progress(progress))
    }

    /// Anota que o pedido `key` vai em metades, para a retomada não o repetir inteiro.
    func split(_ call: OrganizationCall, _ key: String, in progress: inout OrganizationProgress)
      async
    {
      progress.splits = (progress.splits ?? []).union([key])
      await journal(.split(call))
      await journal(.progress(progress))
    }
  }
}
