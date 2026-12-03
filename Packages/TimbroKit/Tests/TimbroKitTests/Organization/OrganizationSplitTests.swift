import Foundation
import Synchronization
import Testing

@testable import TimbroKit

/// Uma reunião de qualquer tamanho sai organizada (ticket 26): o pedido que não passa depois das
/// repetições é dividido em metades, e a visão geral de uma reunião muito longa é feita por blocos.
@Suite("Organização: dividir o que não passa")
struct OrganizationSplitTests {
  private static let emptyPart = "## Transcrição\n<<<FIM>>>"

  private enum Kind: Equatable { case whole, overview, block, merge, part }

  private static func kind(_ request: ClaudeRequest) -> Kind {
    let kinds: [(String, Kind)] = [
      (OrganizationInstructions.wholeMeeting, .whole),
      (OrganizationInstructions.overview, .overview),
      (OrganizationInstructions.blockOverview, .block),
      (OrganizationInstructions.mergedOverview, .merge),
      (OrganizationInstructions.transcriptPart, .part),
    ]
    return kinds.first { request.instructions.hasPrefix($0.0) }!.1
  }

  private static func numbers(_ request: ClaudeRequest) -> [Int] {
    EchoClaude.numbers(in: request.input)
  }

  /// Um Claude que ecoa tudo, menos os pedidos de falas que `failing` escolhe.
  private static func claude(
    failing: @escaping @Sendable (ClaudeRequest) -> Bool,
    with outcome: @escaping @Sendable () throws -> String = { emptyPart }
  ) -> ScriptedClaude {
    ScriptedClaude { request, _ in
      kind(request) == .part && failing(request) ? try outcome() : EchoClaude.answer(request)
    }
  }

  private static func utteranceIDs(_ organized: OrganizedMeeting) -> [UUID] {
    organized.topics.flatMap(\.passages).flatMap(\.utteranceIDs)
  }

  private static func organizer(_ claude: any ClaudeRunning) -> MeetingOrganizer {
    MeetingOrganizer(claude: claude, partCharacters: 1_000, smallestPartCharacters: 150)
  }

  private static let talk = SyntheticMeeting.talk(20)

  @Test("uma reunião de três horas sai inteira, com uma parte que só passa dividida três vezes")
  func veryLongMeeting() async throws {
    let document = SyntheticMeeting.threeHours()
    // A parte com a fala 700 é recusada enquanto levar mais de 40 falas.
    let claude = Self.claude(failing: {
      Self.numbers($0).contains(700) && Self.numbers($0).count > 40
    })

    let organized = try await MeetingOrganizer(claude: claude).organize(document)

    #expect(Self.utteranceIDs(organized) == document.utterances.map(\.id))
    let requests = await claude.requests
    let blocks = requests.filter { Self.kind($0) == .block }
    #expect(blocks.count >= 3)
    #expect(blocks.flatMap(Self.numbers) == Array(1...document.utterances.count))
    #expect(
      blocks.allSatisfy {
        $0.input.count <= MeetingOrganizer.defaultOverviewCharacters / 2 + 1_500
      })
    #expect(requests.filter { Self.kind($0) == .merge }.count == 1)
    #expect(!requests.contains { Self.kind($0) == .overview || Self.kind($0) == .whole })
    #expect(
      requests.allSatisfy { $0.input.count <= MeetingOrganizer.defaultPartCharacters * 2 + 1_500 })
    let around = requests.filter { Self.kind($0) == .part && Self.numbers($0).contains(700) }
    let sizes = around.map { Self.numbers($0).count }
    // Três tentativas da parte, três de cada metade dela que ainda não passou, e a que passa.
    #expect(sizes.count == 10)
    #expect(sizes.dropLast().allSatisfy { $0 > 40 } && sizes.last! <= 40)
    #expect(Set(sizes).count == 4)
  }

  @Test("o pedido que não passa nem no tamanho mínimo encerra, dizendo em que trecho")
  func stopsAtSmallestPiece() async throws {
    let claude = Self.claude(failing: { Self.numbers($0).first == 1 })

    let stop = await #expect(throws: OrganizationStop.self) {
      try await Self.organizer(claude).organize(
        Self.talk, vocabulary: [], timeZone: SyntheticMeeting.saoPaulo,
        resuming: OrganizationProgress()
      ) { _ in }
    }

    #expect(stop?.failure == .rejected(.missingUtterances))
    #expect(stop?.diagnosis.call == .part(1, of: 2).half(1).half(1))
    #expect(stop?.diagnosis.call.logName == "parte 1 de 2, trecho 1.1")
    let parts = await claude.requests.filter { Self.kind($0) == .part }
    // Três tentativas em cada um dos três tamanhos, e nada da parte 2.
    #expect(parts.count == 9)
    #expect(Set(parts.map { Self.numbers($0).count }).count == 3)
    #expect(parts.allSatisfy { Self.numbers($0).first == 1 })
  }

  @Test("a reunião curta recusada de vez passa a ir em visão geral e partes")
  func wholeMeetingFallsBackToParts() async throws {
    let claude = ScriptedClaude { request, _ in
      Self.kind(request) == .whole ? "## Resumo\ncortada" : EchoClaude.answer(request)
    }

    let organized = try await MeetingOrganizer(claude: claude).organize(SyntheticMeeting.document())

    #expect(await claude.requests.map(Self.kind) == [.whole, .whole, .whole, .overview, .part])
    #expect(organized.topics.flatMap(\.passages).count == 5)
  }

  /// Um resumo por bloco, com uma decisão só nos blocos de número par.
  private static func blockReply(_ request: ClaudeRequest) -> String {
    let block = request.input.firstMatch(of: /Bloco (\d+) de/).map { String($0.1) } ?? "?"
    let lines = numbers(request)
    let name = "\(block) (\(lines.first ?? 0)–\(lines.last ?? 0))"
    // Os blocos pares repetem uma decisão: a junção sem o Claude a escreve uma vez só.
    let decision =
      (Int(block) ?? 0) % 2 == 0
      ? "- Decisão do bloco \(block).\n- Revisar o roteiro." : "Nenhuma decisão registrada."
    return "## Resumo\nResumo do bloco \(name).\n\n## Decisões\n\(decision)\n\n"
      + "## Tarefas\nNenhuma tarefa registrada.\n\n<<<FIM>>>"
  }

  private static let merged =
    "## Resumo\nResumo juntado.\n\n## Decisões\n- Junta.\n\n## Tarefas\nNenhuma tarefa registrada."
    + "\n\n<<<FIM>>>"

  private static func blocked(_ claude: any ClaudeRunning) -> MeetingOrganizer {
    MeetingOrganizer(
      claude: claude, partCharacters: 1_000, overviewCharacters: 2_000,
      smallestPartCharacters: 150)
  }

  @Test("acima do limite, o resumo, as decisões e as tarefas saem de blocos juntados no fim")
  func longOverviewByBlocks() async throws {
    let document = SyntheticMeeting.talk(60)
    let claude = ScriptedClaude { request, _ in
      switch Self.kind(request) {
      case .block: Self.blockReply(request)
      case .merge: Self.merged
      default: EchoClaude.answer(request)
      }
    }

    let organized = try await Self.blocked(claude).organize(document)

    #expect(organized.summary == "Resumo juntado.")
    #expect(organized.decisions == "- Junta.")
    #expect(Self.utteranceIDs(organized) == document.utterances.map(\.id))
    let requests = await claude.requests
    let blocks = requests.filter { Self.kind($0) == .block }
    #expect(blocks.count >= 4)
    #expect(blocks.flatMap(Self.numbers) == Array(1...60))
    let merge = try #require(requests.first { Self.kind($0) == .merge })
    for index in blocks.indices { #expect(merge.input.contains("Resumo do bloco \(index + 1) (")) }
    // A junção vem antes das falas limpas.
    #expect(
      requests.map(Self.kind).prefix(blocks.count + 1)
        == (Array(repeating: Kind.block, count: blocks.count) + [.merge])[...])
  }

  @Test("no limite, a visão geral continua numa chamada só")
  func shortOverviewInOneCall() async throws {
    let claude = EchoClaude()

    _ = try await Self.organizer(claude).organize(Self.talk)

    let kinds = await claude.requests.map(Self.kind)
    #expect(kinds.first == .overview)
    #expect(!kinds.contains(.block) && !kinds.contains(.merge))
  }

  @Test("um bloco que não passa é dividido, e as metades entram na junção")
  func splitsRefusedBlock() async throws {
    let claude = ScriptedClaude { request, _ in
      switch Self.kind(request) {
      case .block:
        Self.numbers(request).first == 1 && Self.numbers(request).count > 6
          ? "## Resumo\ncortada" : Self.blockReply(request)
      case .merge: Self.merged
      default: EchoClaude.answer(request)
      }
    }

    let organized = try await Self.blocked(claude).organize(SyntheticMeeting.talk(60))

    #expect(organized.summary == "Resumo juntado.")
    let requests = await claude.requests
    let merge = try #require(requests.first { Self.kind($0) == .merge })
    // As duas metades do bloco 1.
    #expect(merge.input.matches(of: /Resumo do bloco 1 \(/).count == 2)
  }

  @Test("a junção recusada de vez é feita pelo app, sem perder decisão nem tarefa")
  func joinsOverviewsItself() async throws {
    let claude = ScriptedClaude { request, _ in
      switch Self.kind(request) {
      case .block: Self.blockReply(request)
      case .merge: "## Resumo\ncortada"
      default: EchoClaude.answer(request)
      }
    }

    let organized = try await Self.blocked(claude).organize(SyntheticMeeting.talk(60))

    let blocks = await claude.requests.filter { Self.kind($0) == .block }.count
    try #require(blocks >= 4)
    for index in 1...blocks { #expect(organized.summary.contains("Resumo do bloco \(index) (")) }
    var decisions = stride(from: 2, through: blocks, by: 2).map { "- Decisão do bloco \($0)." }
    decisions.insert("- Revisar o roteiro.", at: 1)
    #expect(organized.decisions == decisions.joined(separator: "\n"))
    #expect(organized.tasks == "Nenhuma tarefa registrada.")
    #expect(await claude.requests.filter { Self.kind($0) == .merge }.count == 3)
  }

  @Test(
    "o que repetir não resolve encerra na hora, sem repetir nem dividir",
    arguments: [
      OrganizationFailure.claudeNotFound, .notLoggedIn, .planLimit, .api(.missingKey),
      .api(.keychain), .api(.invalidURL), .api(.unauthorized), .api(.forbidden), .api(.notFound),
      .api(.billing), .api(.spendLimit), .api(.rateLimit), .api(.badRequest), .api(.offline),
    ])
  func endsAtOnce(_ failure: OrganizationFailure) async {
    let claude = Self.claude(failing: { _ in true }, with: { throw failure })

    await #expect(throws: failure) { try await Self.organizer(claude).organize(Self.talk) }

    #expect(await claude.requests.filter { Self.kind($0) == .part }.count == 1)
  }

  struct Recovery: Sendable, CustomTestStringConvertible {
    let failure: OrganizationFailure
    /// Quantas vezes o pedido inteiro vai antes de ser dividido.
    let attempts: Int

    var testDescription: String { "\(failure.logCode): \(attempts)" }
  }

  @Test(
    "tempo esgotado, recusa do modelo e pedido grande demais acabam divididos",
    arguments: [
      Recovery(failure: .timedOut, attempts: 2), Recovery(failure: .api(.tooLarge), attempts: 1),
      Recovery(failure: .api(.refused), attempts: 3),
      Recovery(failure: .rejected(.truncated), attempts: 3),
    ])
  func splitsAfterFailure(_ recovery: Recovery) async throws {
    let claude = Self.claude(
      failing: { Self.numbers($0).count > 7 }, with: { throw recovery.failure })

    let organized = try await Self.organizer(claude).organize(Self.talk)

    #expect(Self.utteranceIDs(organized) == Self.talk.utterances.map(\.id))
    let first = await claude.requests.filter {
      Self.kind($0) == .part && Self.numbers($0).first == 1 && Self.numbers($0).count > 7
    }
    #expect(first.count == recovery.attempts)
  }

  @Test("com o tempo sempre esgotado, o pedido se divide duas vezes e a organização encerra")
  func timeoutsDoNotSplitForever() async {
    let claude = Self.claude(failing: { _ in true }, with: { throw OrganizationFailure.timedOut })
    let organizer = MeetingOrganizer(
      claude: claude, partCharacters: 1_500, smallestPartCharacters: 150)

    let stop = await #expect(throws: OrganizationStop.self) {
      try await organizer.organize(
        SyntheticMeeting.talk(40), vocabulary: [], timeZone: SyntheticMeeting.saoPaulo,
        resuming: OrganizationProgress()
      ) { _ in }
    }

    // Duas tentativas da parte, da primeira metade e do primeiro quarto, e fim: cada uma pode
    // levar dez minutos, e as reuniões seguintes esperam na fila.
    #expect(stop?.failure == .timedOut)
    #expect(stop?.diagnosis.call.halves == [1, 1])
    #expect(await claude.requests.filter { Self.kind($0) == .part }.count == 6)
  }

  @Test(
    "erro do Claude Code ou do servidor repete o mesmo pedido, sem dividir",
    arguments: [
      OrganizationFailure.claudeFailed, .api(.overloaded), .api(.serverError), .api(.unexpected),
    ])
  func repeatsWithoutSplitting(_ failure: OrganizationFailure) async throws {
    let persistent = Self.claude(failing: { _ in true }, with: { throw failure })

    await #expect(throws: failure) { try await Self.organizer(persistent).organize(Self.talk) }

    let parts = await persistent.requests.filter { Self.kind($0) == .part }
    #expect(parts.count == 3)
    #expect(Set(parts.map(\.input)).count == 1)
    // Sem recusa, o pedido vai igual: não há o que dizer ao Claude.
    #expect(Set(parts.map(\.instructions)) == [OrganizationInstructions.transcriptPart])

    let counter = Counter()
    let once = Self.claude(
      failing: { _ in true },
      with: {
        if counter.next() == 1 { throw failure }
        return "## Transcrição\n### A\n<<<FIM>>>"
      })
    await #expect(throws: OrganizationFailure.rejected(.missingUtterances)) {
      try await Self.organizer(once).organize(Self.talk)
    }
  }

  @Test("a retomada não repete o pedido que já se dividiu nem as metades prontas")
  func resumesInsideASplit() async throws {
    let saved = Mutex(OrganizationProgress())
    // A parte 1 inteira não passa; a segunda metade esbarra no limite do plano.
    let first = ScriptedClaude { request, _ in
      guard Self.kind(request) == .part, Self.numbers(request).first == 1,
        Self.numbers(request).count > 7
      else {
        if Self.kind(request) == .part, Self.numbers(request).first != 1 {
          throw OrganizationFailure.planLimit
        }
        return EchoClaude.answer(request)
      }
      return Self.emptyPart
    }
    await #expect(throws: OrganizationStop.self) {
      try await Self.organizer(first).organize(
        Self.talk, vocabulary: [], timeZone: SyntheticMeeting.saoPaulo,
        resuming: OrganizationProgress()
      ) { event in
        if case .progress(let progress) = event { saved.withLock { $0 = progress } }
      }
    }
    let done = await first.requests.filter {
      Self.kind($0) == .part && Self.numbers($0).first == 1
    }
    let second = EchoClaude()

    let organized = try await Self.organizer(second).organize(
      Self.talk, vocabulary: [], timeZone: SyntheticMeeting.saoPaulo,
      resuming: saved.withLock { $0 }
    ) { _ in }

    #expect(Self.utteranceIDs(organized) == Self.talk.utterances.map(\.id))
    let again = await second.requests
    #expect(!again.contains { Self.kind($0) == .overview })
    #expect(!again.contains { Self.numbers($0).first == 1 })
    #expect(done.count == 4)
  }
}
