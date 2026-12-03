import Foundation
import Synchronization
import Testing

@testable import TimbroKit

/// A chamada recusada é repetida sozinha (ticket 26). Com duas falas por parte, a reunião curta
/// vai em quatro chamadas: a visão geral e as partes 1 e 2, 3 e 4, e 5.
@Suite("Organização: repetir só a chamada recusada")
struct OrganizationRetryTests {
  private static func organizer(_ claude: any ClaudeRunning) -> MeetingOrganizer {
    MeetingOrganizer(claude: claude, partCharacters: 110)
  }

  private static func isPart(_ number: Int, _ request: ClaudeRequest) -> Bool {
    request.input.contains("Parte \(number) de 3")
  }

  /// Um Claude que recusa as primeiras `times` respostas que `matching` escolhe, cortando a última
  /// fala, e ecoa o resto.
  private static func refusing(
    times: Int, matching: @escaping @Sendable (ClaudeRequest) -> Bool
  ) -> ScriptedClaude {
    let refused = Counter()
    return ScriptedClaude { request, _ in
      guard matching(request), refused.next() <= times else { return EchoClaude.answer(request) }
      return "## Transcrição\n### A\n<<<FIM>>>"
    }
  }

  @Test("uma parte recusada uma vez é repetida sozinha, com esforço médio, e a reunião sai")
  func retriesRefusedPart() async throws {
    let claude = Self.refusing(times: 1) { Self.isPart(2, $0) }
    let document = SyntheticMeeting.document()

    let organized = try await Self.organizer(claude).organize(document)

    let requests = await claude.requests
    #expect(
      requests.map { EchoClaude.numbers(in: $0.input) } == [
        [1, 2, 3, 4, 5], [1, 2], [3, 4], [3, 4], [5],
      ])
    #expect(requests.map(\.effort) == [.medium, .low, .low, .medium, .low])
    #expect(requests[3].input == requests[2].input)
    #expect(requests[3].instructions.hasPrefix(requests[2].instructions))
    #expect(requests[3].instructions.contains("a resposta anterior a este pedido foi recusada"))
    #expect(requests[4].instructions == requests[1].instructions)
    #expect(
      organized.topics.flatMap(\.passages).flatMap(\.utteranceIDs)
        == document.utterances.filter { !$0.text.isEmpty }.map(\.id))
  }

  @Test("a nota da repetição diz só a categoria, em texto genérico")
  func retryNoteIsGeneric() async throws {
    let cases = [
      ("## Transcrição\n### A\n[3] Segredo da reunião.\n<<<FIM>>>", "faltaram falas"),
      ("## Transcrição\n### A\n[3-4] Segredo da reunião.\n<<<FIM>>>", "pessoas diferentes"),
      ("## Transcrição\n### A\nSegredo da reunião.", "cortada"),
      ("", "vazia"),
      ("Segredo da reunião\n<<<FIM>>>", "título"),
      ("## Transcrição\nSegredo\n### A\n[3] x\n[4] y\n<<<FIM>>>", "fora do formato"),
    ]
    var notes: [String] = []
    for (reply, expected) in cases {
      let first = Counter()
      let claude = ScriptedClaude { request, _ in
        Self.isPart(2, request) && first.next() == 1 ? reply : EchoClaude.answer(request)
      }

      _ = try await Self.organizer(claude).organize(SyntheticMeeting.document())

      let requests = await claude.requests
      let note = String(requests[3].instructions.dropFirst(requests[2].instructions.count))
      #expect(note.contains(expected), "\(note)")
      #expect(!note.contains("Segredo"))
      #expect(!note.contains("##"))
      notes.append(note)
    }
    #expect(Set(notes).count == cases.count)
  }

  @Test("a visão geral recusada também é repetida")
  func retriesRefusedOverview() async throws {
    let claude = Self.refusing(times: 2) { $0.instructions.contains("## Resumo") }

    let organized = try await Self.organizer(claude).organize(SyntheticMeeting.document())

    let requests = await claude.requests
    #expect(requests.count == 6)
    #expect(requests.prefix(3).allSatisfy { $0.instructions.contains("## Resumo") })
    #expect(organized.summary == "Reunião sintética.")
  }

  @Test("numa reunião curta, a chamada única recusada é repetida")
  func retriesShortMeeting() async throws {
    let claude = ScriptedClaude { _, call in
      call == 1 ? "## Resumo\ncortada" : SyntheticMeeting.reply
    }

    let organized = try await MeetingOrganizer(claude: claude).organize(SyntheticMeeting.document())

    #expect(await claude.requests.map(\.effort) == [.medium, .medium])
    #expect(organized.topics.map(\.title) == ["Protótipo", "Próximos passos"])
  }

  @Test("três recusas da mesma chamada encerram, e as seguintes nem são pedidas")
  func givesUpAfterThreeRefusals() async {
    let claude = Self.refusing(times: 10) { Self.isPart(2, $0) }

    await #expect(throws: OrganizationFailure.rejected(.missingUtterances)) {
      try await Self.organizer(claude).organize(SyntheticMeeting.document())
    }

    #expect(
      await claude.requests.map { EchoClaude.numbers(in: $0.input) } == [
        [1, 2, 3, 4, 5], [1, 2], [3, 4], [3, 4], [3, 4],
      ])
  }

  @Test("a recusa que vem de quem fala com o Claude, como a cortada no limite, é repetida")
  func retriesRunnerRejection() async throws {
    let claude = ScriptedClaude { request, call in
      if call == 1 { throw OrganizationFailure.rejected(.truncated) }
      return SyntheticMeeting.reply
    }

    _ = try await MeetingOrganizer(claude: claude).organize(SyntheticMeeting.document())

    #expect(await claude.requests.count == 2)
  }

  @Test(
    "o que não é recusa encerra na hora, sem repetir",
    arguments: [
      OrganizationFailure.planLimit, .notLoggedIn, .timedOut, .claudeNotFound, .claudeFailed,
      .api(.rateLimit), .api(.offline),
    ])
  func otherFailuresStopAtOnce(_ failure: OrganizationFailure) async {
    let claude = ScriptedClaude { request, call in
      if call == 3 { throw failure }
      return EchoClaude.answer(request)
    }

    await #expect(throws: failure) {
      try await Self.organizer(claude).organize(SyntheticMeeting.document())
    }
    #expect(await claude.requests.count == 3)
  }

  @Test("cancelada com a resposta recusada em mãos, não repete", arguments: [false, true])
  func cancellationStopsRetries(runnerRejects: Bool) async {
    let claude = ScriptedClaude { _, _ in
      withUnsafeCurrentTask { $0?.cancel() }
      if runnerRejects { throw OrganizationFailure.rejected(.truncated) }
      return "## Resumo\ncortada"
    }

    await #expect(throws: CancellationError.self) {
      try await Task {
        try await MeetingOrganizer(claude: claude).organize(SyntheticMeeting.document())
      }.value
    }
    #expect(await claude.requests.count == 1)
  }
}

/// Um contador que o roteiro de um Claude falso pode usar de qualquer thread.
final class Counter: Sendable {
  private let value = Mutex(0)

  /// Conta mais uma e devolve quantas são.
  func next() -> Int {
    value.withLock {
      $0 += 1
      return $0
    }
  }
}
