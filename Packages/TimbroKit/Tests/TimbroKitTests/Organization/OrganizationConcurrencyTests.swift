import Foundation
import OSLog
import Synchronization
import Testing

@testable import TimbroKit

/// As chamadas independentes de uma reunião longa andam ao mesmo tempo, até o limite (ticket 30), e
/// o documento sai igual ao de uma chamada de cada vez.
@Suite("Organização: chamadas ao mesmo tempo")
struct OrganizationConcurrencyTests {
  private static let zone = SyntheticMeeting.saoPaulo
  /// Quatro partes de cinco falas, e a visão geral numa chamada só.
  private static let talk = SyntheticMeeting.talk(20)
  private static let partCharacters = 500
  private static let allCalls = ["parte 1", "parte 2", "parte 3", "parte 4", "visão geral"]

  private static func organizer(
    _ claude: any ClaudeRunning, concurrency: Int = 3, partModel: String? = nil,
    partCharacters: Int = partCharacters,
    overviewCharacters: Int = MeetingOrganizer.defaultOverviewCharacters,
    smallestPartCharacters: Int = 150
  ) -> MeetingOrganizer {
    MeetingOrganizer(
      claude: claude, partCharacters: partCharacters, overviewCharacters: overviewCharacters,
      smallestPartCharacters: smallestPartCharacters,
      tuning: { OrganizationTuning(concurrency: concurrency, partModel: partModel) })
  }

  /// Quantas partes a reunião destes testes tem, com este tamanho de parte.
  private static func parts(of document: SessionDocument, upTo characters: Int) -> Int {
    NumberedTranscript(document: document, vocabulary: [], timeZone: zone)
      .parts(upTo: characters).count
  }

  private static func names(_ requests: [ClaudeRequest]) -> [String] {
    requests.map(GatedClaude.name)
  }

  private static func numbers(_ request: ClaudeRequest) -> [Int] {
    EchoClaude.numbers(in: request.input)
  }

  private static func utteranceIDs(_ organized: OrganizedMeeting) -> [UUID] {
    organized.topics.flatMap(\.passages).flatMap(\.utteranceIDs)
  }

  /// Organiza guardando o progresso, como a fila faz.
  private static func organize(
    _ organizer: MeetingOrganizer, _ document: SessionDocument = talk,
    resuming progress: OrganizationProgress = OrganizationProgress(),
    saving saved: Saved = Saved()
  ) async throws -> OrganizedMeeting {
    try await organizer.organize(
      document, vocabulary: [], timeZone: zone, resuming: progress
    ) { event in
      if case .progress(let progress) = event { saved.progress.withLock { $0 = progress } }
    }
  }

  /// O último progresso anotado.
  final class Saved: Sendable {
    let progress = Mutex(OrganizationProgress())
    var last: OrganizationProgress { progress.withLock { $0 } }
  }

  // MARK: O limite

  @Test(
    "com o mesmo tempo por chamada, as cinco chamadas de quatro partes andam em levas do limite",
    arguments: zip([1, 2, 3, 8], [5, 3, 2, 1]))
  func rounds(limit: Int, expected: Int) async throws {
    try #require(Self.parts(of: Self.talk, upTo: Self.partCharacters) == 4)
    let claude = GatedClaude()
    let task = Task { try await Self.organize(Self.organizer(claude, concurrency: limit)) }
    var released = 0
    var rounds = 0
    while released < 5, rounds < 10 {
      let together = min(limit, 5 - released)
      #expect(await eventually { await claude.pending.count == together })
      // Nenhuma a mais chega depois.
      try await Task.sleep(for: .milliseconds(20))
      let waiting = await claude.pending.count
      #expect(waiting == together)
      await claude.release()
      released += waiting
      rounds += 1
    }
    if released < 5 { task.cancel() }

    _ = try await task.value

    #expect(rounds == expected)
    #expect(await claude.mostAtOnce == min(limit, 5))
    #expect(Self.names(await claude.requests).sorted() == Self.allCalls)
  }

  @Test("com uma chamada de cada vez, a ordem e os pedidos são os de antes")
  func serialKeepsTheOrder() async throws {
    let claude = BusyClaude()

    _ = try await Self.organize(Self.organizer(claude, concurrency: 1))

    #expect(
      Self.names(await claude.requests)
        == ["visão geral", "parte 1", "parte 2", "parte 3", "parte 4"])
    #expect(await claude.mostAtOnce == 1)
    #expect(await claude.requests.dropFirst(2).allSatisfy { $0.input.contains("em andamento") })
  }

  // MARK: O mesmo documento

  private static func overviewReply(_ summary: String) -> String {
    "## Resumo\n\(summary)\n\n## Decisões\nNenhuma decisão registrada.\n\n"
      + "## Tarefas\nNenhuma tarefa registrada.\n\n<<<FIM>>>"
  }

  /// Uma resposta que continua o assunto de uma parte na outra, como o Claude de verdade: o assunto
  /// muda a cada sete falas e, numa parte ímpar, a continuação vem antes do primeiro `###`; numa
  /// par, sob o título repetido. A visão geral diz que falas viu, e a junção, os trechos na ordem.
  private static func storyReply(_ request: ClaudeRequest) -> String {
    let lines = request.input.split(separator: "\n").map { $0.components(separatedBy: " | ") }
      .filter { $0.count >= 4 && Int($0[0]) != nil }
    let numbers = lines.map { Int($0[0])! }
    let name = GatedClaude.name(request)
    if name == "junção" {
      let seen = request.input.matches(of: /Resumo das falas (\d+) a (\d+)\./)
        .map { "\($0.1) a \($0.2)" }
      return overviewReply("Juntados: \(seen.joined(separator: "; ")).")
    }
    if !name.hasPrefix("parte") {
      return overviewReply("Resumo das falas \(numbers.first ?? 0) a \(numbers.last ?? 0).")
    }
    let isEvenPart = (name.split(separator: " ").last.flatMap { Int($0) } ?? 0) % 2 == 0
    var reply = "## Transcrição\n"
    for (index, fields) in lines.enumerated() {
      let number = numbers[index]
      if (number - 1) % 7 == 0 || (index == 0 && isEvenPart) {
        reply += "### Assunto \((number - 1) / 7 + 1)\n"
      }
      reply += "[\(number)] \(fields[3...].joined(separator: " | ")).\n"
    }
    return reply + "<<<FIM>>>"
  }

  /// O Claude da história, com as chamadas do fim respondendo antes das do começo.
  private static func story(
    refusing: @escaping @Sendable (ClaudeRequest) -> Bool = { _ in false }
  ) -> BusyClaude {
    let lastFirst: BusyClaude.Delay = { .milliseconds(max(1, 70 - (numbers($0).first ?? 60))) }
    return BusyClaude(delay: lastFirst) { request, _ in
      refusing(request) ? "## Transcrição\n<<<FIM>>>" : storyReply(request)
    }
  }

  struct Variant: Sendable, CustomTestStringConvertible {
    let testDescription: String
    var overviewCharacters = MeetingOrganizer.defaultOverviewCharacters
    /// A parte com esta fala é recusada enquanto levar mais de três.
    var refusesAround: Int?
  }

  @Test(
    "o documento sai igual, byte a byte, com uma chamada de cada vez ou três ao mesmo tempo",
    arguments: [
      Variant(testDescription: "partes"),
      Variant(testDescription: "uma parte que só passa em metades", refusesAround: 20),
      Variant(testDescription: "visão geral em blocos", overviewCharacters: 2_000),
      Variant(testDescription: "blocos e metades", overviewCharacters: 2_000, refusesAround: 47),
    ])
  func sameDocument(variant: Variant) async throws {
    let document = SyntheticMeeting.talk(60)
    func render(concurrency: Int) async throws -> (String, BusyClaude) {
      let claude = Self.story(refusing: { request in
        guard let around = variant.refusesAround, GatedClaude.name(request).hasPrefix("parte")
        else { return false }
        let numbers = Self.numbers(request)
        return numbers.contains(around) && numbers.count > 3
      })
      let organized = try await Self.organize(
        Self.organizer(
          claude, concurrency: concurrency, partCharacters: 1_000,
          overviewCharacters: variant.overviewCharacters), document)
      return (OrganizedMarkdown.render(organized, of: document, timeZone: Self.zone), claude)
    }

    let (serial, one) = try await render(concurrency: 1)
    let (parallel, three) = try await render(concurrency: 3)

    #expect(parallel == serial)
    #expect(await one.mostAtOnce == 1)
    #expect(await three.mostAtOnce == 3)
    #expect(await one.requests.count == three.requests.count)
    // Os assuntos continuados de uma parte para a outra saem uma vez cada, na ordem.
    #expect(parallel.matches(of: /### Assunto (\d+)/).map { Int($0.1)! } == Array(1...9))
    // A dica do assunto em andamento só existe com uma chamada de cada vez.
    #expect(await three.requests.allSatisfy { !$0.input.contains("em andamento") })
    #expect(await one.requests.contains { $0.input.contains("em andamento") })
  }

  @Test("em paralelo, a primeira parte continua sem assunto: fala antes do ### não passa")
  func refusesLooseSpeechInFirstPart() async {
    let claude = BusyClaude { request, _ in
      GatedClaude.name(request) == "parte 1"
        ? "## Transcrição\n[1] Olá.\n<<<FIM>>>" : EchoClaude.answer(request)
    }

    await #expect(throws: OrganizationStop.self) {
      try await Self.organize(Self.organizer(claude, smallestPartCharacters: 10_000))
    }

    #expect(Self.names(await claude.requests).count { $0 == "parte 1" } == 3)
  }

  // MARK: Repetições, divisões e falhas

  @Test("uma parte recusada em paralelo é repetida e dividida, sem atrapalhar as outras")
  func refusedPartDoesNotDisturbOthers() async throws {
    let claude = BusyClaude { request, _ in
      GatedClaude.name(request) == "parte 2" && Self.numbers(request).count > 3
        ? "## Transcrição\n<<<FIM>>>" : EchoClaude.answer(request)
    }

    let organized = try await Self.organize(Self.organizer(claude))

    #expect(Self.utteranceIDs(organized) == Self.talk.utterances.map(\.id))
    #expect(await claude.mostAtOnce == 3)
    let requests = await claude.requests
    #expect(
      Self.names(requests).filter { $0 != "parte 2" }.sorted()
        == ["parte 1", "parte 3", "parte 4", "visão geral"])
    // A parte 2 inteira três vezes, e as metades dela.
    let second = requests.filter { GatedClaude.name($0) == "parte 2" }
    #expect(second.map { Self.numbers($0).count }.sorted() == [2, 3, 5, 5, 5])
  }

  @Test(
    "o que repetir não resolve cancela as outras chamadas, guarda o que passou, e a retomada continua",
    arguments: [
      OrganizationFailure.planLimit, .notLoggedIn, .claudeNotFound, .api(.unauthorized),
      .api(.billing),
    ])
  func endingFailureCancelsOthers(_ failure: OrganizationFailure) async throws {
    let claude = GatedClaude()
    let saved = Saved()
    let task = Task { try await Self.organize(Self.organizer(claude), saving: saved) }
    #expect(await eventually { await claude.pending.count == 3 })
    #expect(Set(await claude.pending) == ["visão geral", "parte 1", "parte 2"])
    await claude.release(["parte 1"])
    #expect(await eventually { await claude.pending.contains("parte 3") })
    // O progresso de uma chamada está guardado antes de a seguinte ir.
    #expect(saved.last.parts.count == 1)
    await claude.release(["parte 2"], failing: failure)

    let stop = await #expect(throws: OrganizationStop.self) { try await task.value }

    #expect(stop?.failure == failure)
    #expect(stop?.diagnosis.call == .part(2, of: 4))
    #expect(Set(Self.names(await claude.cancelled)) == ["visão geral", "parte 3"])
    #expect(await claude.requests.count == 4)
    #expect(saved.last.parts.count == 1)

    let again = EchoClaude()
    let organized = try await Self.organize(Self.organizer(again), resuming: saved.last)

    #expect(Self.utteranceIDs(organized) == Self.talk.utterances.map(\.id))
    #expect(
      Self.names(await again.requests).sorted()
        == ["parte 2", "parte 3", "parte 4", "visão geral"])
  }

  @Test("cancelada com chamadas em andamento, todas param e nada mais é pedido")
  func cancellationStopsEveryCall() async throws {
    let claude = GatedClaude()
    let task = Task { try await Self.organize(Self.organizer(claude)) }
    #expect(await eventually { await claude.pending.count == 3 })

    task.cancel()

    await #expect(throws: CancellationError.self) { try await task.value }
    #expect(await claude.cancelled.count == 3)
    #expect(await claude.requests.count == 3)
  }

  @Test("a parada leva a resposta recusada da chamada que encerrou")
  func stopCarriesRefusedReply() async {
    let claude = BusyClaude { request, _ in
      GatedClaude.name(request) == "parte 2"
        ? "## Transcrição\n### Recusada\n<<<FIM>>>" : EchoClaude.answer(request)
    }

    let stop = await #expect(throws: OrganizationStop.self) {
      try await Self.organize(Self.organizer(claude, smallestPartCharacters: 10_000))
    }

    #expect(stop?.failure == .rejected(.missingUtterances))
    #expect(stop?.refusedReply?.contains("Recusada") == true)
  }

  /// Um 429 na parte 2, que chega antes de as outras responderem.
  private static func rateLimited(times: Int) -> BusyClaude {
    let refused = Counter()
    let secondFirst: BusyClaude.Delay = {
      .milliseconds(GatedClaude.name($0) == "parte 2" ? 1 : 150)
    }
    return BusyClaude(delay: secondFirst) { request, _ in
      if GatedClaude.name(request) == "parte 2", refused.next() <= times {
        throw OrganizationFailure.api(.rateLimit)
      }
      return EchoClaude.answer(request)
    }
  }

  @Test("um 429 de limite de pedidos não encerra: a reunião volta a ir uma chamada de cada vez")
  func rateLimitGoesOneAtATime() async throws {
    let claude = Self.rateLimited(times: 1)

    let organized = try await Self.organize(Self.organizer(claude))

    #expect(Self.utteranceIDs(organized) == Self.talk.utterances.map(\.id))
    #expect(
      Self.names(await claude.requests).sorted()
        == ["parte 1", "parte 2", "parte 2", "parte 3", "parte 4", "visão geral"])
    // As três primeiras foram juntas; dali em diante, uma de cada vez.
    #expect(await claude.atStart.sorted().suffix(2) == [2, 3])
    #expect(await claude.atStart.dropFirst(3).allSatisfy { $0 == 1 })
  }

  @Test("o 429 que persiste com uma chamada de cada vez encerra, sem pedir o resto")
  func persistentRateLimitEnds() async {
    let claude = Self.rateLimited(times: 10)
    let saved = Saved()

    let stop = await #expect(throws: OrganizationStop.self) {
      try await Self.organize(Self.organizer(claude), saving: saved)
    }

    #expect(stop?.failure == .api(.rateLimit))
    #expect(
      Self.names(await claude.requests).sorted()
        == ["parte 1", "parte 2", "parte 2", "visão geral"])
    #expect(saved.last.parts.count == 1)
    #expect(saved.last.overviews?.count == 1)
  }

  // MARK: Reunião muito longa

  @Test("os blocos andam juntos, e a junção espera todos e passa à frente das partes")
  func blocksInParallelThenMerge() async throws {
    let document = SyntheticMeeting.talk(60)
    try #require(Self.parts(of: document, upTo: 1_000) == 6)
    let claude = GatedClaude()
    let task = Task {
      try await Self.organize(
        Self.organizer(claude, partCharacters: 1_000, overviewCharacters: 2_000), document)
    }

    #expect(await eventually { await claude.pending.count == 3 })
    #expect(Set(await claude.pending) == ["bloco 1", "bloco 2", "bloco 3"])
    await claude.release()
    #expect(
      await eventually { await Set(claude.pending) == ["bloco 4", "bloco 5", "bloco 6"] })
    await claude.release()
    #expect(await eventually { await Set(claude.pending) == ["junção", "parte 1", "parte 2"] })
    await claude.release()
    #expect(await eventually { await Set(claude.pending) == ["parte 3", "parte 4", "parte 5"] })
    await claude.release()
    #expect(await eventually { await claude.pending == ["parte 6"] })
    await claude.release()

    let organized = try await task.value

    #expect(Self.utteranceIDs(organized) == document.utterances.map(\.id))
    #expect(await claude.mostAtOnce == 3)
  }

  @Test("a junção recusada de vez em paralelo é feita pelo app")
  func joinsOverviewsItself() async throws {
    let claude = BusyClaude { request, _ in
      GatedClaude.name(request) == "junção" ? "## Resumo\ncortada" : Self.storyReply(request)
    }

    let organized = try await Self.organize(
      Self.organizer(claude, partCharacters: 1_000, overviewCharacters: 2_000),
      SyntheticMeeting.talk(60))

    #expect(organized.summary.hasPrefix("Resumo das falas 1 a "))
    #expect(organized.summary.components(separatedBy: "\n\n").count == 6)
  }

  // MARK: Retomada entre os dois jeitos

  @Test(
    "o que passou com uma chamada de cada vez vale com três ao mesmo tempo, e o contrário",
    arguments: zip([1, 3], [3, 1]))
  func resumesAcrossModes(before: Int, after: Int) async throws {
    let document = Self.talk
    // A parte 3 esbarra no limite do plano depois de as outras que foram passarem.
    let thirdLast: BusyClaude.Delay = {
      .milliseconds(GatedClaude.name($0) == "parte 3" ? 300 : 1)
    }
    let first = BusyClaude(delay: thirdLast) { request, _ in
      if GatedClaude.name(request) == "parte 3" { throw OrganizationFailure.planLimit }
      return Self.storyReply(request)
    }
    let saved = Saved()
    await #expect(throws: OrganizationStop.self) {
      try await Self.organize(Self.organizer(first, concurrency: before), saving: saved)
    }
    let again = Self.story()

    let organized = try await Self.organize(
      Self.organizer(again, concurrency: after), resuming: saved.last)

    // Em série, a parte 4 nem tinha ido; em paralelo, tinha passado antes da falha.
    #expect(
      Self.names(await again.requests).sorted()
        == (before == 1 ? ["parte 3", "parte 4"] : ["parte 3"]))
    let fresh = try await Self.organize(Self.organizer(Self.story(), concurrency: 1))
    #expect(
      OrganizedMarkdown.render(organized, of: document, timeZone: Self.zone)
        == OrganizedMarkdown.render(fresh, of: document, timeZone: Self.zone))
  }

  @Test("uma divisão guardada num jeito é continuada no outro", arguments: zip([1, 3], [3, 1]))
  func resumesASplitAcrossModes(before: Int, after: Int) async throws {
    // A parte 2 só passa em metades; a parte 4 esbarra no limite do plano.
    let fourthLast: BusyClaude.Delay = {
      .milliseconds(GatedClaude.name($0) == "parte 4" ? 300 : 1)
    }
    let first = BusyClaude(delay: fourthLast) { request, _ in
      if GatedClaude.name(request) == "parte 4" { throw OrganizationFailure.planLimit }
      return GatedClaude.name(request) == "parte 2" && Self.numbers(request).count > 3
        ? "## Transcrição\n<<<FIM>>>" : Self.storyReply(request)
    }
    let saved = Saved()
    await #expect(throws: OrganizationStop.self) {
      try await Self.organize(Self.organizer(first, concurrency: before), saving: saved)
    }
    let again = Self.story()

    let organized = try await Self.organize(
      Self.organizer(again, concurrency: after), resuming: saved.last)

    #expect(Self.names(await again.requests) == ["parte 4"])
    #expect(Self.utteranceIDs(organized) == Self.talk.utterances.map(\.id))
  }

  // MARK: O modelo das partes

  @Test("organize.partModel vale só para as falas limpas, também nas repetições e nas metades")
  func partModelOnlyInParts() async throws {
    let claude = BusyClaude { request, _ in
      GatedClaude.name(request) == "parte 2" && Self.numbers(request).count > 3
        ? "## Transcrição\n<<<FIM>>>" : EchoClaude.answer(request)
    }

    _ = try await Self.organize(
      Self.organizer(
        claude, partModel: "claude-sonnet-5-5", partCharacters: 1_000, overviewCharacters: 2_000),
      SyntheticMeeting.talk(60))

    let requests = await claude.requests
    #expect(Self.names(requests).count { $0 == "parte 2" } > 3)
    #expect(Self.names(requests).contains("junção"))
    for request in requests {
      let isPart = GatedClaude.name(request).hasPrefix("parte")
      #expect(request.model == (isPart ? "claude-sonnet-5-5" : nil), "\(GatedClaude.name(request))")
    }
  }

  @Test("na reunião curta, a chamada única fica no modelo de sempre")
  func wholeMeetingKeepsTheModel() async throws {
    let claude = ScriptedClaude(replying: SyntheticMeeting.reply)

    _ = try await Self.organizer(
      claude, partModel: "claude-sonnet-5-5", partCharacters: MeetingOrganizer.defaultPartCharacters
    ).organize(SyntheticMeeting.document())

    #expect(await claude.requests.map(\.model) == [nil])
  }

  // MARK: Ajustes

  @Test("organize.concurrency e organize.partModel vêm dos defaults; sem eles, três e o de sempre")
  func tuningFromDefaults() {
    let store = TestDefaults()
    defer { store.cleanUp() }
    func tuning() -> OrganizationTuning { OrganizationTuning.read(from: store.defaults) }
    #expect(tuning() == OrganizationTuning(concurrency: 3, partModel: nil))

    // Como o `defaults write` sem `-int`, que guarda texto.
    for (stored, expected) in [("1", 1), (" 5 ", 5), ("0", 1), ("99", 8), ("três", 3)] {
      store.defaults.set(stored, forKey: "organize.concurrency")
      #expect(tuning().concurrency == expected, "\(stored)")
    }
    store.defaults.set(2, forKey: "organize.concurrency")
    #expect(tuning().concurrency == 2)

    store.defaults.set(" claude-sonnet-5-5 ", forKey: "organize.partModel")
    #expect(tuning().partModel == "claude-sonnet-5-5")
    // Uma chave colada no lugar errado não vira modelo, que iria no argumento do `claude`.
    for stored in ["", "   ", "sk-ant-api03-colada"] {
      store.defaults.set(stored, forKey: "organize.partModel")
      #expect(tuning().partModel == nil)
    }
  }

  @Test("o organizador do app anda com três chamadas ao mesmo tempo")
  func appOrganizerUsesThree() async throws {
    let store = TestDefaults()
    defer { store.cleanUp() }
    let claude = GatedClaude()
    let organizer = MeetingOrganizer.chosen(
      preferences: Preferences(defaults: store.defaults), vault: MemoryAPIKeyVault(),
      claudeCode: { claude }, tuning: { OrganizationTuning.read(from: store.defaults) })
    let task = Task { try await organizer.organize(SyntheticMeeting.talk(600)) }

    #expect(await eventually { await claude.pending.count == 3 })

    task.cancel()
    await #expect(throws: CancellationError.self) { try await task.value }
  }

  // MARK: Log

  @Test("o log público diz cada chamada e a reunião, com tempo, tokens e concorrência, sem texto")
  func publicLog() async throws {
    let model = "modelo-de-teste-\(UUID().uuidString.prefix(8))"
    let usage = ClaudeUsage(
      models: [model], inputTokens: 111, cacheCreationTokens: 0, cacheReadTokens: 0,
      outputTokens: 222, apiEquivalentUSD: nil, durationSeconds: 1)
    let refused = Counter()
    let claude = BusyClaude(usage: usage) { request, _ in
      GatedClaude.name(request) == "parte 2" && refused.next() == 1
        ? "## Transcrição\n<<<FIM>>>" : EchoClaude.answer(request)
    }
    let since = Date()

    _ = try await Self.organize(Self.organizer(claude))

    let store = try OSLogStore(scope: .currentProcessIdentifier)
    let messages = try store.getEntries(
      at: store.position(date: since),
      matching: NSPredicate(format: "subsystem == %@", "com.kauanbarateli.timbro")
    ).compactMap { ($0 as? OSLogEntryLog)?.composedMessage }.filter { $0.contains(model) }
    let calls = messages.filter { $0.hasPrefix("Organização: chamada ") }
    #expect(calls.count == 6)
    let line =
      /Organização: chamada .+, tentativa [12]: .+ em [0-9]+\.[0-9] s, entrada 111 \(\+0 no cache, 0 lidos\), saída 222 tokens, .+, concorrência [1-3] de 3/
    #expect(calls.allSatisfy { $0.wholeMatch(of: line) != nil }, "\(calls)")
    #expect(calls.contains { $0.contains("visão geral, tentativa 1: passou") })
    #expect(
      calls.contains {
        $0.contains("parte 2 de 4, tentativa 1: rejected.missingUtterances")
      })
    #expect(calls.contains { $0.contains("parte 2 de 4, tentativa 2: passou") })
    let totals = try #require(messages.first { $0.hasPrefix("Organização: 6 chamadas") })
    #expect(totals.contains("1 repetida"))
    #expect(totals.contains("saída 1332 tokens"))
    #expect(totals.contains("até 3 ao mesmo tempo (limite 3)"))
    #expect(!messages.contains { $0.contains("cronograma") || $0.contains("Assunto") })
  }
}
