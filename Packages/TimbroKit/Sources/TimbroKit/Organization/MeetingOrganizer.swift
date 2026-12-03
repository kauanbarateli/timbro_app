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
  private let tuning: @Sendable () -> OrganizationTuning
  private let partCharacters: Int
  private let overviewCharacters: Int
  private let smallestPartCharacters: Int

  /// Sem `tuning`, uma chamada de cada vez. O app lê o dele dos `defaults` (veja `chosen`).
  public init(
    claude: any ClaudeRunning, partCharacters: Int = defaultPartCharacters,
    overviewCharacters: Int = defaultOverviewCharacters,
    smallestPartCharacters: Int = defaultSmallestPartCharacters,
    tuning: @escaping @Sendable () -> OrganizationTuning = { .serial }
  ) {
    self.init(
      resolving: { claude }, partCharacters: partCharacters,
      overviewCharacters: overviewCharacters, smallestPartCharacters: smallestPartCharacters,
      tuning: tuning)
  }

  /// `resolve` diz quem fala com o Claude no começo de cada reunião, e `tuning`, quantas chamadas
  /// andam juntas e o modelo das partes: uma troca vale na seguinte, e nenhuma reunião mistura dois.
  /// Se não der para escolher quem fala, lança a `OrganizationFailure` que o painel mostra.
  public init(
    resolving resolve: @escaping @Sendable () throws -> any ClaudeRunning,
    partCharacters: Int = defaultPartCharacters,
    overviewCharacters: Int = defaultOverviewCharacters,
    smallestPartCharacters: Int = defaultSmallestPartCharacters,
    tuning: @escaping @Sendable () -> OrganizationTuning = { .serial }
  ) {
    self.resolve = resolve
    self.tuning = tuning
    self.partCharacters = partCharacters
    self.overviewCharacters = overviewCharacters
    self.smallestPartCharacters = smallestPartCharacters
  }

  /// Se há o que organizar: alguma fala com texto.
  public static func canOrganize(_ document: SessionDocument) -> Bool {
    document.utterances.contains { !MarkdownRenderer.singleLine($0.text).isEmpty }
  }

  /// Falha com `OrganizationFailure`, ou com `CancellationError` se a tarefa foi cancelada.
  /// `guidance` é o que a pessoa pede ao Claude além do formato fixo.
  @concurrent
  public func organize(
    _ document: SessionDocument, vocabulary: [String] = [],
    guidance: OrganizationGuidance = .none, timeZone: TimeZone = .current
  ) async throws -> OrganizedMeeting {
    do {
      return try await organize(
        document, vocabulary: vocabulary, guidance: guidance, timeZone: timeZone,
        resuming: OrganizationProgress()
      ) { _ in }
    } catch let stop as OrganizationStop {
      throw stop.failure
    }
  }

  /// O mesmo, continuando do que já passou: os pedidos de `progress` que não mudaram não vão de
  /// novo. `journal` recebe o que vale guardar assim que acontece. Uma chamada que falha de vez sai
  /// como `OrganizationStop`, que diz qual foi.
  @concurrent
  func organize(
    _ document: SessionDocument, vocabulary: [String], guidance: OrganizationGuidance = .none,
    timeZone: TimeZone, resuming saved: OrganizationProgress,
    journal: @escaping @Sendable (OrganizationEvent) async -> Void
  ) async throws -> OrganizedMeeting {
    let claude = try resolve()
    let tuning = tuning()
    let caller = Caller(
      claude: claude, partModel: tuning.partModel, extras: guidance.sections,
      meter: CallMeter(limit: tuning.concurrency), journal: journal)
    let transcript = NumberedTranscript(
      document: document, vocabulary: vocabulary, timeZone: timeZone)
    do {
      let organized = try await organize(
        transcript, with: caller, guidance: guidance, concurrency: tuning.concurrency,
        resuming: saved)
      caller.meter.logTotals(completed: true)
      return organized
    } catch {
      caller.meter.logTotals(completed: false)
      throw error
    }
  }

  private func organize(
    _ transcript: NumberedTranscript, with caller: Caller, guidance: OrganizationGuidance,
    concurrency: Int, resuming saved: OrganizationProgress
  ) async throws -> OrganizedMeeting {
    var progress = saved
    if transcript.length <= partCharacters {
      let lines = transcript.lines[...]
      let input = transcript.input(lines)
      let instructions = OrganizationInstructions.wholeMeeting(guidance)
      let key = OrganizationProgress.key(instructions, input)
      if !progress.isSplit(key) {
        do {
          return try await organizeWhole(lines, instructions, input, with: caller)
        } catch let stop as OrganizationStop where stop.canSplit {
          // Em visão geral e partes, cada pedido é menor e mais simples.
          progress.splits = (progress.splits ?? []).union([key])
          await caller.journal(.split(stop.diagnosis.call))
          await caller.journal(.progress(progress))
        }
      }
    }
    return try await organizeInParts(
      transcript, with: caller, guidance: guidance, concurrency: concurrency, resuming: progress)
  }

  private func organizeWhole(
    _ lines: ArraySlice<NumberedTranscript.Line>, _ instructions: String, _ input: String,
    with caller: Caller
  ) async throws -> OrganizedMeeting {
    try await caller.ask(.whole, instructions, input, effort: .medium) {
      reply throws(OrganizationResponse.Refusal) in
      let response = try OrganizationResponse(
        reply, expecting: OrganizationResponse.Section.allCases, extras: caller.extras)
      return OrganizedMeeting(
        summary: try response.text(.summary), decisions: try response.text(.decisions),
        tasks: try response.text(.tasks), extras: response.extras,
        topics: try response.topics(covering: lines))
    }
  }

  // MARK: Reunião longa

  /// Um pedido que voltou.
  private struct Finished: Sendable {
    let pending: LongMeetingPlan.Pending
    /// Se saiu com o limite já em uma chamada de cada vez.
    let wentAlone: Bool
    let result: Result<LongMeetingPlan.Value, any Error>
  }

  /// O resumo, as decisões e as tarefas, de uma chamada ou de uma por bloco e uma que junta tudo, e
  /// as falas limpas em partes. Até `concurrency` chamadas andam ao mesmo tempo, e o que cada uma
  /// traz é guardado assim que ela termina. Uma que falha de vez cancela as outras, que só gastariam
  /// o plano; o limite de pedidos faz a reunião voltar a uma chamada de cada vez.
  private func organizeInParts(
    _ transcript: NumberedTranscript, with caller: Caller, guidance: OrganizationGuidance,
    concurrency: Int, resuming progress: OrganizationProgress
  ) async throws -> OrganizedMeeting {
    var plan = LongMeetingPlan(
      transcript, guidance: guidance, partCharacters: partCharacters,
      overviewCharacters: overviewCharacters, smallestPartCharacters: smallestPartCharacters,
      givesHint: concurrency == 1, resuming: progress)
    let ending: (any Error)? = await withTaskGroup(of: Finished.self) { group in
      var limit = concurrency
      var running = 0
      var ending: (any Error)?
      while true {
        while ending == nil, !Task.isCancelled, running < limit, let pending = plan.next() {
          let wentAlone = limit == 1
          group.addTask {
            do {
              let value = try await caller.answer(pending)
              return Finished(pending: pending, wentAlone: wentAlone, result: .success(value))
            } catch {
              return Finished(pending: pending, wentAlone: wentAlone, result: .failure(error))
            }
          }
          running += 1
        }
        guard let finished = await group.next() else { return ending }
        running -= 1
        switch finished.result {
        case .success(let value):
          // Também o que chega enquanto as outras são canceladas: já foi pago.
          plan.keep(value, for: finished.pending)
          await caller.journal(.progress(plan.progress))
        case .failure(let error):
          // Depois da primeira que encerra, o que as canceladas devolvem não importa.
          if ending != nil { continue }
          let stop = error as? OrganizationStop
          if let stop, stop.failure == .api(.rateLimit), !finished.wentAlone {
            if limit > 1 {
              limit = 1
              caller.meter.lower(to: limit)
              Log.session.notice("Organização: limite de pedidos, uma chamada de cada vez")
            }
            plan.requeue(finished.pending)
          } else if let stop, stop.canSplit, plan.split(finished.pending) {
            await caller.journal(.split(finished.pending.piece.call))
            await caller.journal(.progress(plan.progress))
          } else if let stop, stop.canSplit, finished.pending.piece.kind == .merge {
            // O resumo fica menos enxuto, e nada se perde.
            plan.joinOverviews(for: finished.pending)
            await caller.journal(.progress(plan.progress))
          } else {
            ending = error
            group.cancelAll()
          }
        }
      }
    }
    if let ending { throw ending }
    try Task.checkCancellation()
    guard let organized = plan.meeting() else { throw CancellationError() }
    return organized
  }

  /// Quem faz as chamadas de uma reunião: o mesmo Claude do começo ao fim, quem conta as chamadas e
  /// quem anota o que acontece.
  private struct Caller: Sendable {
    let claude: any ClaudeRunning
    /// O modelo das falas limpas, se for outro.
    let partModel: String?
    /// Os títulos das seções extras que a visão geral deve trazer.
    let extras: [String]
    let meter: CallMeter
    let journal: @Sendable (OrganizationEvent) async -> Void

    /// Um pedido de uma reunião longa, com a conferência do que ele pede.
    func answer(_ pending: LongMeetingPlan.Pending) async throws -> LongMeetingPlan.Value {
      let piece = pending.piece
      switch piece.kind {
      case .overview, .merge:
        return .overview(
          try await ask(piece.call, pending.instructions, pending.input, effort: .medium) {
            reply throws(OrganizationResponse.Refusal) in
            let response = try OrganizationResponse(
              reply, expecting: [.summary, .decisions, .tasks], extras: extras)
            return OrganizationProgress.Overview(
              summary: try response.text(.summary), decisions: try response.text(.decisions),
              tasks: try response.text(.tasks), extras: response.extras)
          })
      case .part:
        let (lines, continuing) = (piece.lines, pending.continuing)
        return .topics(
          try await ask(
            piece.call, pending.instructions, pending.input, effort: .low, model: partModel
          ) { reply throws(OrganizationResponse.Refusal) in
            try OrganizationResponse(reply, expecting: [.transcript])
              .topics(covering: lines, continuing: continuing)
          })
      }
    }

    /// Uma chamada, conferida por `check`. A falha que repetir resolve repete só esta chamada; a
    /// resposta recusada volta com esforço médio e a categoria da recusa. O resto encerra na hora.
    func ask<Value>(
      _ call: OrganizationCall, _ instructions: String, _ input: String,
      effort: ClaudeRequest.Effort, model: String? = nil,
      check: @Sendable (String) throws(OrganizationResponse.Refusal) -> Value
    ) async throws -> Value {
      var request = ClaudeRequest(
        instructions: instructions, input: input, effort: effort, model: model)
      var attempt = 1
      while true {
        try Task.checkCancellation()
        var reply: String?
        var usage: ClaudeUsage?
        var line: Int?
        let failure: OrganizationFailure
        let flight = meter.begin()
        do {
          let answer = try await claude.answer(to: request)
          usage = answer.usage
          try Task.checkCancellation()
          reply = answer.text
          let value = try check(answer.text)
          meter.end(flight, call, attempt: attempt, outcome: "passou", usage: usage)
          return value
        } catch let refusal as OrganizationResponse.Refusal {
          (failure, line) = (.rejected(refusal.rejection), refusal.line)
        } catch let error as OrganizationFailure {
          // Também a recusa de quem fala com o Claude: a resposta cortada no limite de tamanho.
          failure = error
        } catch {
          let outcome = error is CancellationError ? "cancelada" : "erro"
          meter.end(flight, call, attempt: attempt, outcome: outcome, usage: usage)
          throw error
        }
        meter.end(flight, call, attempt: attempt, outcome: failure.logCode, usage: usage)
        try Task.checkCancellation()
        var rejection: OrganizationRejection?
        if case .rejected(let value) = failure { rejection = value }
        let diagnosis = OrganizationDiagnosis(
          call: call, attempts: attempt, rejection: rejection, line: line)
        await journal(.attemptFailed(diagnosis, failure, reply: reply))
        guard let recovery = failure.recovery, attempt <= recovery.retries else {
          throw OrganizationStop(
            failure: failure, diagnosis: diagnosis,
            refusedReply: rejection == nil ? nil : reply)
        }
        attempt += 1
        if let rejection {
          request.instructions = OrganizationInstructions.retrying(instructions, after: rejection)
          request.effort = .medium
        }
      }
    }
  }
}
