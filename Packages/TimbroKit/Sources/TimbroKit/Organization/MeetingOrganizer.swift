import Foundation

/// Organiza uma reunião com o Claude (especificação, seção 11.1): monta o pedido, divide a reunião
/// longa em partes, confere cada resposta e devolve o que vira o `.md`. Quem fala com o Claude é um
/// `ClaudeRunning`, o mesmo do começo ao fim de uma reunião.
public struct MeetingOrganizer: Sendable {
  /// Quanto de transcrição uma chamada de limpeza leva. A resposta tem o tamanho das falas que
  /// entram, e este é folgado para o limite de resposta.
  public static let defaultPartCharacters = 24_000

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
    let claude = try resolve()
    let transcript = NumberedTranscript(
      document: document, vocabulary: vocabulary, timeZone: timeZone)
    do {
      return transcript.length <= partCharacters
        ? try await organizeWhole(transcript, with: claude)
        : try await organizeInParts(transcript, with: claude)
    } catch let refusal as OrganizationResponse.Refusal {
      throw OrganizationFailure.rejected(refusal.rejection)
    }
  }

  private func organizeWhole(_ transcript: NumberedTranscript, with claude: any ClaudeRunning)
    async throws -> OrganizedMeeting
  {
    let lines = transcript.lines[...]
    let response = try await ask(
      claude, OrganizationInstructions.wholeMeeting, transcript.input(lines), effort: .medium,
      expecting: OrganizationResponse.Section.allCases)
    return OrganizedMeeting(
      summary: try response.text(.summary), decisions: try response.text(.decisions),
      tasks: try response.text(.tasks), topics: try response.topics(covering: lines))
  }

  /// Reunião longa: o resumo, as decisões e as tarefas saem de uma passada sobre a reunião
  /// inteira, e as falas limpas vão em partes, uma de cada vez. A primeira recusa encerra: as
  /// chamadas seguintes só gastariam o plano.
  private func organizeInParts(_ transcript: NumberedTranscript, with claude: any ClaudeRunning)
    async throws -> OrganizedMeeting
  {
    let overview = try await ask(
      claude, OrganizationInstructions.overview, transcript.input(transcript.lines[...]),
      effort: .medium, expecting: [.summary, .decisions, .tasks])
    var result = OrganizedMeeting(
      summary: try overview.text(.summary), decisions: try overview.text(.decisions),
      tasks: try overview.text(.tasks), topics: [])

    let parts = transcript.parts(upTo: partCharacters)
    for (index, part) in parts.enumerated() {
      var note = "Parte \(index + 1) de \(parts.count) de uma reunião longa."
      if let current = result.topics.last?.title {
        note +=
          " O assunto em andamento é: \(current). Se a conversa continua nele, use o mesmo título."
      }
      let response = try await ask(
        claude, OrganizationInstructions.transcriptPart, transcript.input(part, notes: [note]),
        effort: .low, expecting: [.transcript])
      for topic in try response.topics(covering: part, continuing: result.topics.last?.title) {
        if let last = result.topics.indices.last, result.topics[last].title == topic.title {
          result.topics[last].passages += topic.passages
        } else {
          result.topics.append(topic)
        }
      }
    }
    return result
  }

  private func ask(
    _ claude: any ClaudeRunning, _ instructions: String, _ input: String,
    effort: ClaudeRequest.Effort,
    expecting sections: [OrganizationResponse.Section]
  ) async throws -> OrganizationResponse {
    try Task.checkCancellation()
    let reply = try await claude.reply(
      to: ClaudeRequest(instructions: instructions, input: input, effort: effort))
    try Task.checkCancellation()
    return try OrganizationResponse(reply, expecting: sections)
  }
}
