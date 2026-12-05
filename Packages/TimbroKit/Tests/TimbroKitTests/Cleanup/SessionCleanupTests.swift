import Foundation
import Synchronization
import Testing

@testable import TimbroKit

private let fileName = "Reunião de 01-12-2026 14h03.md"
private let laterID = UUID(uuidString: "11111111-2222-4333-8444-000000000001")!

private let mine: [Segment] = [
  Segment(start: 2.9, end: 5.4, text: "Bom dia, hum, vamos começar a reunião."),
  Segment(start: 9, end: 15, text: "Ahn, preciso falar sobre o orçamento de dezembro."),
  Segment(start: 41.7, end: 44, text: "Pronto, é isso. Obrigado!"),
]
private let theirs: [Segment] = [
  Segment(start: 20, end: 24, text: "Hum, bom dia! Pode falar, estamos ouvindo.")
]

/// O modelo falso da limpeza: tira as hesitações, ou faz o que o teste mandar. Com `answering`,
/// responde só as primeiras chamadas e segura as outras até `release`.
private final class ScriptedCleanup: CleanupModel {
  private struct State {
    var asked: [String] = []
    var answering: Int?
  }

  private let state: Mutex<State>
  private let status: CleanupAvailability
  private let reply: @Sendable (String) throws -> String

  init(
    availability: CleanupAvailability = .available, answering: Int? = nil,
    reply: @escaping @Sendable (String) throws -> String = ScriptedCleanup.withoutHesitations
  ) {
    status = availability
    state = Mutex(State(answering: answering))
    self.reply = reply
  }

  var asked: [String] { state.withLock { $0.asked } }

  func release() { state.withLock { $0.answering = nil } }

  func availability(for locale: Locale) -> CleanupAvailability { status }

  func clean(_ text: String) async throws -> String {
    let call = state.withLock { state in
      state.asked.append(text)
      return state.asked.count
    }
    while let limit = state.withLock({ $0.answering }), call > limit {
      try await Task.sleep(for: .milliseconds(5))
    }
    return try reply(text)
  }

  static let withoutHesitations: @Sendable (String) throws -> String = { text in
    let kept = text.split(whereSeparator: \.isWhitespace).filter { piece in
      !CleanupText.words(String(piece)).allSatisfy(CleanupText.isAlwaysDeletable)
    }
    return CleanupTidy.tidy(kept.joined(separator: " "), of: text)
  }
}

private struct Broken: Error {}

/// O outro motor de **Transcrever de novo** (ticket 43), também com hesitações. Segura a resposta
/// enquanto o teste mandar, ou falha.
private final class SecondEngine: ParakeetTranscribing {
  private struct State {
    var held = false
    var failure: TranscriptionError?
    var heard = 0
  }
  private let state = Mutex(State())

  var held: Bool {
    get { state.withLock { $0.held } }
    set { state.withLock { $0.held = newValue } }
  }
  var failure: TranscriptionError? {
    get { state.withLock { $0.failure } }
    set { state.withLock { $0.failure = newValue } }
  }
  var heard: Int { state.withLock { $0.heard } }

  var versionForNewRecording: ParakeetVersion { .ultra }
  var installedVersion: ParakeetVersion? { .ultra }

  func transcribe(
    track: URL, language: Locale, vocabulary: [String],
    progress: @escaping @Sendable (Double) -> Void
  ) async throws -> [Segment] {
    state.withLock { $0.heard += 1 }
    while held { try await Task.sleep(for: .milliseconds(5)) }
    if let failure { throw failure }
    return track.lastPathComponent == "microfone.caf"
      ? [Segment(start: 2.9, end: 5.4, text: "Hum, vamos começar pelo cronograma, né.")]
      : [Segment(start: 20, end: 24, text: "Ahn, pode começar, estamos ouvindo.")]
  }
}

/// A limpeza no Mac depois de salvar (ticket 42): o `.md` sai como sempre, e a limpeza vem em
/// segundo plano, como a organização pelo Claude.
@MainActor
@Suite("Sessão: limpeza no Mac")
struct SessionCleanupTests {
  private func bench(_ model: ScriptedCleanup, cleans: Bool = true) throws -> Bench {
    let bench = try Bench(transcriber: ScriptedTranscriber(microphone: mine, remote: theirs))
    bench.cleanupModel = model
    bench.cleansLocally = cleans
    let ids = Mutex([fixedID, laterID])
    bench.idGenerator = { ids.withLock { $0.removeFirst() } }
    return bench
  }

  private func record(_ session: Session, _ bench: Bench) async {
    await session.start(sourceApp: firefox)
    bench.clock.advance(65)
    await session.stop()
  }

  private func record(_ bench: Bench) async -> Session {
    let session = bench.makeSession()
    await record(session, bench)
    return session
  }

  private func isCleaning(_ session: Session) -> Bool {
    if case .cleaning = session.cleanup { true } else { false }
  }

  private func finished(_ session: Session) async {
    await waitUntil { !isCleaning(session) }
  }

  private func asked(_ model: ScriptedCleanup, _ count: Int) async {
    await waitUntil { model.asked.count >= count }
  }

  private func document(_ bench: Bench) throws -> String {
    try String(contentsOf: bench.sessionFolder.appending(path: "documento.json"), encoding: .utf8)
  }

  // MARK: Depois de salvar

  @Test("salva primeiro; a limpeza vem depois e o .md vira a versão limpa")
  func cleansAfterSaving() async throws {
    let model = ScriptedCleanup(answering: 0)
    let bench = try bench(model)
    defer { bench.cleanUp() }

    let session = await record(bench)

    #expect(session.cleanup == .cleaning(percent: 0))
    #expect(session.savedNote == "Limpando no Mac…")
    #expect(try bench.exportedText().contains("Bom dia, hum, vamos começar a reunião."))
    #expect(!(try bench.exportedText()).contains("limpo"))

    model.release()
    await finished(session)

    #expect(session.cleanup == .cleaned(kept: 0))
    #expect(session.savedNote == "Limpa no Mac.")
    guard case .saved(let file, let version, _) = session.state else {
      Issue.record("a sessão deveria continuar salva")
      return
    }
    #expect(file.lastPathComponent == fileName)
    #expect(version == 2)
    #expect(bench.exportedNames() == [fileName])
    let text = try bench.exportedText()
    #expect(text.contains("\nversao: 2\nlimpo: true\n"))
    #expect(text.contains("Bom dia, vamos começar a reunião."))
    #expect(text.contains("Preciso falar sobre o orçamento de dezembro."))
    #expect(!text.contains("hum,"))
    #expect(!text.contains("Ahn"))
    // A original segue no documento, ao lado da limpa.
    let saved = try document(bench)
    #expect(saved.contains("Bom dia, hum, vamos começar a reunião."))
    #expect(saved.contains("Bom dia, vamos começar a reunião."))
    #expect(saved.contains("cleanedText"))
    let record = try #require(CleanupRecord.read(in: bench.sessionFolder))
    #expect(record.stage == .done)
    #expect(record.utterances.isEmpty)
  }

  @Test("depois de uma queda numa nova transcrição, Manter a anterior não regrava o arquivo limpo")
  func keepThePreviousLeavesTheCleanedFile() async throws {
    let engine = SecondEngine()
    let bench = try bench(ScriptedCleanup())
    bench.parakeet = engine
    defer { bench.cleanUp() }
    let old = await record(bench)
    await finished(old)
    let before = try bench.exportedText()
    #expect(before.contains("limpo: true"))
    engine.held = true
    Task { await old.retranscribe(with: .parakeet) }
    await waitUntil { engine.heard == 1 }
    let reopened = try Bench.reopening(bench)
    defer { reopened.cleanUp() }
    reopened.destinationOverride = bench.destination
    reopened.cleanupModel = ScriptedCleanup()
    reopened.cleansLocally = true
    reopened.parakeet = SecondEngine()
    let session = reopened.makeSession()
    session.resumePendingSessions()
    old.cancelRetranscription()
    engine.held = false

    session.discard()

    #expect(try reopened.exportedText() == before)
    #expect(session.cleanup == .cleaned(kept: 0))
    guard case .saved(_, let version, _) = session.state else {
      Issue.record("a anterior deveria estar salva, está em \(session.state.kind)")
      return
    }
    #expect(version == 2)
  }

  @Test("com a opção desligada ao gravar, nada é limpo")
  func switchedOff() async throws {
    let model = ScriptedCleanup()
    let bench = try bench(model, cleans: false)
    defer { bench.cleanUp() }

    let session = await record(bench)

    #expect(session.cleanup == .off)
    #expect(session.savedNote == nil)
    #expect(model.asked.isEmpty)
    #expect(CleanupRecord.read(in: bench.sessionFolder) == nil)
  }

  @Test("com o Claude organizando, a limpeza não roda: a organização já limpa")
  func claudeOrganizesInstead() async throws {
    let model = ScriptedCleanup()
    let bench = try bench(model)
    bench.claude = HeldClaude()
    defer { bench.cleanUp() }

    let session = await record(bench)

    #expect(session.organization == .organizing)
    #expect(session.cleanup == .off)
    #expect(model.asked.isEmpty)
    #expect(CleanupRecord.read(in: bench.sessionFolder) == nil)
    session.cancelOrganizations()
  }

  @Test("com o Claude desligado nas Configurações, a limpeza roda")
  func claudeSwitchedOff() async throws {
    let model = ScriptedCleanup()
    let bench = try bench(model)
    let claude = EchoClaude()
    bench.claude = claude
    bench.organizesWithClaude = false
    defer { bench.cleanUp() }

    let session = await record(bench)
    await finished(session)

    #expect(session.cleanup == .cleaned(kept: 0))
    #expect(await claude.requests.isEmpty)
  }

  @Test("o que a conferência recusa fica como foi reconhecido")
  func guardKeepsTheOriginal() async throws {
    let model = ScriptedCleanup { text in
      text.contains("orçamento")
        ? "O orçamento inventado de Brasília foi aprovado pela diretoria."
        : try ScriptedCleanup.withoutHesitations(text)
    }
    let bench = try bench(model)
    defer { bench.cleanUp() }

    let session = await record(bench)
    await finished(session)

    #expect(session.cleanup == .cleaned(kept: 1))
    #expect(session.savedNote == "Limpa no Mac. Uma fala ficou como foi reconhecida.")
    let text = try bench.exportedText()
    #expect(text.contains("Ahn, preciso falar sobre o orçamento de dezembro."))
    #expect(text.contains("Bom dia, vamos começar a reunião."))
    #expect(!text.contains("inventado"))
  }

  @Test("quando nada muda, o arquivo continua o mesmo")
  func nothingToClean() async throws {
    let model = ScriptedCleanup { $0 }
    let bench = try bench(model)
    defer { bench.cleanUp() }

    let session = await record(bench)
    await finished(session)

    #expect(session.cleanup == .unchanged)
    #expect(!(try bench.exportedText()).contains("limpo"))
    #expect(!(try bench.exportedText()).contains("versao: 2"))
  }

  @Test("com o modelo falhando, a transcrição fica e o painel diz o motivo")
  func modelFails() async throws {
    let model = ScriptedCleanup { _ in throw Broken() }
    let bench = try bench(model)
    defer { bench.cleanUp() }

    let session = await record(bench)
    await finished(session)

    #expect(session.cleanup == .failed(.modelFailed))
    #expect(
      session.savedNote == "Não limpei no Mac: o modelo da Apple falhou. A transcrição está salva.")
    #expect(!(try bench.exportedText()).contains("limpo"))
    #expect(model.asked.count == CleanupQueue.maximumFailuresInARow)
    #expect(CleanupRecord.read(in: bench.sessionFolder)?.stage == .failed)
  }

  @Test("sem o Apple Intelligence, diz o motivo sem chamar o modelo")
  func unavailable() async throws {
    let model = ScriptedCleanup(availability: .intelligenceOff)
    let bench = try bench(model)
    defer { bench.cleanUp() }

    let session = await record(bench)
    await finished(session)

    #expect(session.cleanup == .failed(.unavailable(.intelligenceOff)))
    #expect(
      session.savedNote
        == "Não limpei no Mac: o Apple Intelligence está desligado. A transcrição está salva.")
    #expect(model.asked.isEmpty)
  }

  // MARK: Fechar e reabrir

  @Test("o app fechou no meio: ao reabrir, continua da fala que faltava")
  func resumesAfterCrash() async throws {
    let held = ScriptedCleanup(answering: 1)
    let old = try bench(held)
    defer { old.cleanUp() }
    let crashed = await record(old)
    await waitUntil { CleanupRecord.read(in: old.sessionFolder)?.utterances.count == 1 }
    let model = ScriptedCleanup()
    let fresh = try Bench.reopening(old)
    fresh.cleanupModel = model
    defer { fresh.cleanUp() }
    crashed.cancelCleanups()

    let session = fresh.makeSession()
    session.resumePendingSessions()
    await waitUntil { (try? old.exportedText().contains("limpo: true")) == true }

    let text = try old.exportedText()
    #expect(text.contains("limpo: true"))
    #expect(text.contains("Bom dia, vamos começar a reunião."))
    #expect(text.contains("Preciso falar sobre o orçamento de dezembro."))
    // A primeira fala, já limpa antes da queda, não é pedida de novo.
    #expect(model.asked.count == 3)
    #expect(!model.asked.contains { $0.contains("Bom dia, hum") })
  }

  // MARK: Revisão

  @Test("salvar a revisão leva o texto limpo junto, sem limpar de novo")
  func reviewKeepsTheCleanedText() async throws {
    let model = ScriptedCleanup()
    let bench = try bench(model)
    defer { bench.cleanUp() }
    let session = await record(bench)
    await finished(session)
    let calls = model.asked.count

    let context = try #require(session.beginReview())
    var draft = context.document
    let index = try #require(draft.speakers.firstIndex { $0.kind != .you })
    draft.speakers[index].confirmedName = "Ana Teste"
    session.saveReview(draft)

    let text = try bench.exportedText()
    #expect(text.contains("revisado: true"))
    #expect(text.contains("limpo: true"))
    #expect(text.contains("Ana Teste"))
    #expect(!text.contains("Ahn"))
    #expect(model.asked.count == calls)
  }

  @Test("revisão salva com a limpeza em andamento: a versão revisada é limpa")
  func reviewWhileCleaning() async throws {
    let model = ScriptedCleanup(answering: 0)
    let bench = try bench(model)
    defer { bench.cleanUp() }
    let session = await record(bench)
    await asked(model, 1)

    let context = try #require(session.beginReview())
    var draft = context.document
    let index = try #require(draft.speakers.firstIndex { $0.kind != .you })
    draft.speakers[index].confirmedName = "Ana Teste"
    session.saveReview(draft)
    #expect(isCleaning(session))

    model.release()
    await finished(session)

    let text = try bench.exportedText()
    #expect(text.contains("limpo: true"))
    #expect(text.contains("Ana Teste"))
    #expect(!text.contains("Ahn"))
  }

  // MARK: Gravar outra reunião

  @Test("a gravação nova segura a limpeza da anterior, que termina depois")
  func waitsWhileRecording() async throws {
    let model = ScriptedCleanup(answering: 0)
    let bench = try bench(model)
    defer { bench.cleanUp() }
    let session = await record(bench)
    await asked(model, 1)

    await session.start(sourceApp: firefox)
    model.release()
    let during = model.asked.count
    try await Task.sleep(for: .milliseconds(150))

    // Gravando, nenhum pedido novo vai ao modelo.
    #expect(model.asked.count == during)
    #expect(!(try bench.exportedText()).contains("limpo"))

    bench.clock.advance(65)
    await session.stop()
    await waitUntil { session.hasEarlierNotes && !isCleaning(session) }

    #expect(try bench.exportedText().contains("limpo: true"))
    #expect(session.savedNote == "Limpa no Mac.\nA reunião anterior foi limpa no Mac.")
    #expect(
      !FileManager.default.fileExists(atPath: bench.sessionFolder.path),
      "a sessão fechada sai conforme a retenção")
  }

  // MARK: Transcrever de novo (ticket 43)

  private func retranscribing(
    _ model: ScriptedCleanup, cleans: Bool = true
  ) async throws -> (Bench, SecondEngine) {
    let engine = SecondEngine()
    let bench = try bench(model, cleans: cleans)
    bench.parakeet = engine
    return (bench, engine)
  }

  private func savedVersion(_ session: Session) -> Int? {
    if case .saved(_, let version, _) = session.state { version } else { nil }
  }

  @Test("transcrever de novo limpa o texto novo, no lugar do anterior")
  func cleansTheRetranscription() async throws {
    let model = ScriptedCleanup()
    let (bench, _) = try await retranscribing(model)
    defer { bench.cleanUp() }
    let session = await record(bench)
    await finished(session)
    #expect(savedVersion(session) == 2)

    await session.retranscribe(with: .parakeet)
    await finished(session)

    #expect(session.cleanup == .cleaned(kept: 0))
    #expect(session.savedNote == "Limpa no Mac.\nTranscrito de novo com o Parakeet Ultra.")
    #expect(savedVersion(session) == 4)
    let text = try bench.exportedText()
    #expect(text.contains("\nversao: 4\nlimpo: true\n"))
    #expect(text.contains("Vamos começar pelo cronograma."))
    #expect(text.contains("Pode começar, estamos ouvindo."))
    #expect(!text.contains("Hum"))
    #expect(!text.contains("orçamento de dezembro"))
    let saved = try document(bench)
    #expect(saved.contains("Hum, vamos começar pelo cronograma, né."))
    #expect(saved.contains("\"cleanedText\""))
  }

  @Test("a limpeza do texto anterior ainda andando não grava por cima do novo")
  func retranscriptionDropsTheOldCleanup() async throws {
    let model = ScriptedCleanup(answering: 0)
    let (bench, _) = try await retranscribing(model)
    defer { bench.cleanUp() }
    let session = await record(bench)
    await asked(model, 1)

    await session.retranscribe(with: .parakeet)
    #expect(isCleaning(session))
    model.release()
    await finished(session)

    #expect(session.cleanup == .cleaned(kept: 0))
    #expect(savedVersion(session) == 3)
    let text = try bench.exportedText()
    #expect(text.contains("Vamos começar pelo cronograma."))
    #expect(!text.contains("orçamento de dezembro"))
    #expect(bench.exportedNames() == [fileName])
  }

  @Test("se a nova transcrição não sai, a limpeza do texto anterior continua")
  func failedRetranscriptionKeepsTheCleanup() async throws {
    let model = ScriptedCleanup(answering: 0)
    let (bench, engine) = try await retranscribing(model)
    defer { bench.cleanUp() }
    engine.failure = .engineModelMissing("Parakeet Ultra")
    let session = await record(bench)
    await asked(model, 1)

    await session.retranscribe(with: .parakeet)
    #expect(isCleaning(session))
    model.release()
    await finished(session)

    #expect(session.cleanup == .cleaned(kept: 0))
    #expect(try bench.exportedText().contains("Preciso falar sobre o orçamento de dezembro."))
  }

  @Test("desligada ao gravar, transcrever de novo não limpa")
  func retranscriptionFollowsTheFrozenChoice() async throws {
    let model = ScriptedCleanup()
    let (bench, _) = try await retranscribing(model, cleans: false)
    defer { bench.cleanUp() }
    let session = await record(bench)

    await session.retranscribe(with: .parakeet)

    #expect(session.cleanup == .off)
    #expect(model.asked.isEmpty)
    #expect(try bench.exportedText().contains("Hum, vamos começar pelo cronograma, né."))
  }

  @Test("com o Claude organizando, a nova transcrição vai ao Claude, e a limpeza não roda")
  func retranscriptionGoesToClaude() async throws {
    let model = ScriptedCleanup()
    let claude = HeldClaude()
    let (bench, _) = try await retranscribing(model)
    defer { bench.cleanUp() }
    bench.claude = claude
    let session = await record(bench)

    await session.retranscribe(with: .parakeet)

    #expect(session.organization == .organizing)
    #expect(session.cleanup == .off)
    #expect(model.asked.isEmpty)
    await claude.release()
    await waitUntil { session.organization != .organizing }
  }

  @Test("a limpeza que terminou com a revisão aberta vai junto ao transcrever de novo")
  func openReviewKeepsTheCleanText() async throws {
    let model = ScriptedCleanup(answering: 0)
    let (bench, engine) = try await retranscribing(model)
    defer { bench.cleanUp() }
    engine.failure = .engineModelMissing("Parakeet Ultra")
    let session = await record(bench)
    await asked(model, 1)
    let context = try #require(session.beginReview())
    model.release()
    await finished(session)

    await session.retranscribe(with: .parakeet, keeping: context.document)

    #expect(try document(bench).contains("\"cleanedText\""))
    let review = try #require(session.beginReview())
    session.saveReview(review.document)
    #expect(try bench.exportedText().contains("limpo: true"))
  }

  @Test("com a pasta de destino fora, o texto novo é limpo depois de Tentar novamente")
  func cleansAfterAPendingExport() async throws {
    let model = ScriptedCleanup()
    let (bench, engine) = try await retranscribing(model)
    defer { bench.cleanUp() }
    let session = await record(bench)
    await finished(session)
    engine.held = true
    let running = Task { await session.retranscribe(with: .parakeet) }
    await waitUntil { engine.heard == 1 }
    try FileManager.default.removeItem(at: bench.destination)
    try Data().write(to: bench.destination)
    engine.held = false
    await running.value
    #expect(session.state.kind == "exportPending")

    try FileManager.default.removeItem(at: bench.destination)
    await session.retry()
    await finished(session)

    #expect(session.cleanup == .cleaned(kept: 0))
    let text = try bench.exportedText()
    #expect(text.contains("limpo: true"))
    #expect(text.contains("Vamos começar pelo cronograma."))
  }

  @Test("depois de uma queda na nova transcrição, Manter a anterior retoma a limpeza dela")
  func keepingThePreviousResumesItsCleanup() async throws {
    let model = ScriptedCleanup(answering: 0)
    let (bench, engine) = try await retranscribing(model)
    defer { bench.cleanUp() }
    let session = await record(bench)
    await asked(model, 1)
    engine.held = true
    Task { await session.retranscribe(with: .parakeet) }
    await waitUntil { engine.heard == 1 }
    let reopened = try Bench.reopening(bench)
    defer { reopened.cleanUp() }
    reopened.destinationOverride = bench.destination
    reopened.parakeet = SecondEngine()
    reopened.cleanupModel = ScriptedCleanup()
    let fresh = reopened.makeSession()
    fresh.resumePendingSessions()
    session.cancelRetranscription()
    session.cancelCleanups()
    engine.held = false
    #expect(fresh.state.kind == "interrupted")

    fresh.discard()
    await finished(fresh)

    #expect(fresh.cleanup == .cleaned(kept: 0))
    let text = try reopened.exportedText()
    #expect(text.contains("limpo: true"))
    #expect(text.contains("Preciso falar sobre o orçamento de dezembro."))
  }
}
