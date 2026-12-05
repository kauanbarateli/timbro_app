import Foundation
import Synchronization
import Testing

@testable import TimbroKit

private let fileName = "Reunião de 01-12-2026 14h03.md"
private let copyName = "Reunião de 01-12-2026 14h03 (revisado).md"

/// O que o outro motor ouve: as mesmas falas, escritas melhor.
private let ultraMicrophone = [
  Segment(start: 2.9, end: 5.4, text: "Ultra: bom dia, vamos começar."),
  Segment(start: 41.7, end: 44, text: "Ultra: obrigado!"),
]
private let ultraRemote = [
  Segment(start: 6.1, end: 8.4, text: "Ultra: bom dia, pode falar."),
  Segment(start: 16, end: 19, text: "Ultra: vou revisar o orçamento."),
  Segment(start: 21, end: 24, text: "Ultra: eu mando o prazo."),
  Segment(start: 30.2, end: 33, text: "Ultra: fechado."),
]

/// O que a sessão deixou salvo: o `.md`, o documento, o registro das exportações e o da
/// organização, byte a byte.
private struct SavedFiles: Equatable {
  var text: String
  var document: Data
  var ledger: ExportLedger
  var organization: OrganizationRecord?

  @MainActor
  init(of bench: Bench) throws {
    text = try String(
      contentsOf: ExportLedger.read(in: bench.sessionFolder).last?.url
        ?? bench.destination.appending(path: fileName), encoding: .utf8)
    document = try Data(contentsOf: bench.sessionFolder.appending(path: "documento.json"))
    ledger = ExportLedger.read(in: bench.sessionFolder)
    organization = OrganizationRecord.read(in: bench.sessionFolder)
  }
}

/// Um Parakeet falso: segura a resposta enquanto o teste mandar, falha quando mandar, e diz o
/// modelo congelado no manifesto da sessão que ouviu.
private final class OtherEngine: ParakeetTranscribing {
  private struct State {
    var installed: ParakeetVersion?
    var held = false
    var failure: TranscriptionError?
    var tracks: [String] = []
    var versions: [ParakeetVersion?] = []
  }
  private let state: Mutex<State>

  init(installed: ParakeetVersion? = .ultra) { state = Mutex(State(installed: installed)) }

  var held: Bool {
    get { state.withLock { $0.held } }
    set { state.withLock { $0.held = newValue } }
  }
  var failure: TranscriptionError? {
    get { state.withLock { $0.failure } }
    set { state.withLock { $0.failure = newValue } }
  }
  var tracks: [String] { state.withLock { $0.tracks } }
  var versions: [ParakeetVersion?] { state.withLock { $0.versions } }

  var versionForNewRecording: ParakeetVersion { .ultra }
  var installedVersion: ParakeetVersion? { state.withLock { $0.installed } }

  func transcribe(
    track: URL, language: Locale, vocabulary: [String],
    progress: @escaping @Sendable (Double) -> Void
  ) async throws -> [Segment] {
    let manifest = try? SessionManifest.read(
      from: track.deletingLastPathComponent().appending(path: "manifesto.json"))
    state.withLock {
      $0.tracks.append(track.lastPathComponent)
      $0.versions.append(manifest?.processingInstructions?.parakeetModel)
    }
    progress(0.5)
    while held { try await Task.sleep(for: .milliseconds(5)) }
    if let failure { throw failure }
    progress(1)
    return track.lastPathComponent == "microfone.caf" ? ultraMicrophone : ultraRemote
  }
}

@MainActor
@Suite("Sessão: transcrever de novo")
struct SessionRetranscriptionTests {
  private func makeBench(engine: OtherEngine? = OtherEngine()) throws -> Bench {
    let bench = try Bench(
      transcriber: ScriptedTranscriber(microphone: briefing, remote: meetingSpeech))
    bench.diarizer = ScriptedDiarizer(meetingTurns)
    bench.parakeet = engine
    return bench
  }

  private func record(_ bench: Bench, source: SourceApp? = firefox) async -> Session {
    let session = bench.makeSession()
    await session.start(sourceApp: source)
    bench.clock.advance(65)
    await session.stop()
    return session
  }

  /// Dá os nomes dos três participantes na revisão e salva.
  private func review(_ session: Session, names: [String] = ["Ana", "Bruno", "Carla"]) throws {
    let context = try #require(session.beginReview())
    var document = context.document
    for (speaker, name) in zip(document.speakers.filter { $0.kind != .you }, names) {
      document = Review.rename(speaker.id, to: name, in: document)
    }
    session.saveReview(document)
  }

  private func savedVersion(_ session: Session) -> Int? {
    if case .saved(_, let version, _) = session.state { return version }
    return nil
  }

  private func hasBackup(_ bench: Bench) -> Bool {
    FileManager.default.fileExists(
      atPath: bench.sessionFolder.appending(path: RetranscriptionBackup.fileName).path)
  }

  private func processing(_ session: Session) -> Bool {
    if case .processing = session.state { return true }
    return false
  }

  // MARK: Onde a ação aparece

  @Test("com o áudio no disco, oferece a Apple e o Parakeet que está lá; sem áudio, nada")
  func optionsNeedTheAudio() async throws {
    let bench = try makeBench()
    defer { bench.cleanUp() }

    let session = await record(bench)

    #expect(session.retranscriptionOptions().map(\.choice) == [.apple, .parakeet])
    #expect(session.retranscriptionOptions().map(\.name) == ["Apple", "Parakeet Ultra"])
    #expect(session.retranscriptionOptions().map(\.detail) == ["menos de 1 min", "menos de 1 min"])
    let context = try #require(session.beginReview())
    #expect(context.retranscription.map(\.choice) == [.apple, .parakeet])
    #expect(session.retranscriptionOptions().map(\.choice) == [.apple, .parakeet])
    session.saveReview(context.document)

    try FileManager.default.removeItem(at: bench.sessionFolder.appending(path: "remota.caf"))
    #expect(session.retranscriptionOptions().isEmpty)
    await session.retranscribe(with: .apple)
    #expect(bench.transcriber.receivedTracks.count == 2)

    session.dismiss()
    #expect(session.retranscriptionOptions().isEmpty)
  }

  @Test("sem o modelo, o Parakeet não é oferecido, e quem tem só o v3 vê o v3")
  func optionsNameTheInstalledModel() async throws {
    let engine = OtherEngine(installed: nil)
    let bench = try makeBench(engine: engine)
    defer { bench.cleanUp() }
    let session = await record(bench)
    #expect(session.retranscriptionOptions().map(\.choice) == [.apple])

    let v3 = try makeBench(engine: OtherEngine(installed: .v3))
    defer { v3.cleanUp() }
    let other = await record(v3)
    #expect(other.retranscriptionOptions().map(\.name) == ["Apple", "Parakeet v3"])
  }

  // MARK: O texto novo

  @Test("o outro motor ouve as mesmas faixas, e a versão 2 do arquivo guarda os nomes")
  func writesTheNextVersionWithTheNames() async throws {
    let engine = OtherEngine()
    let bench = try makeBench(engine: engine)
    defer { bench.cleanUp() }
    let session = await record(bench)
    try review(session)
    #expect(savedVersion(session) == 2)

    await session.retranscribe(with: .parakeet)

    #expect(savedVersion(session) == 3)
    #expect(
      session.retranscription
        == .finished(
          note: "Transcrito de novo com o Parakeet Ultra.", failed: false))
    #expect(session.savedNote == "Transcrito de novo com o Parakeet Ultra.")
    #expect(engine.tracks == ["microfone.caf", "remota.caf"])
    // As vozes salvas são reaproveitadas: o separador não ouve a reunião outra vez.
    #expect(bench.diarizer?.receivedTracks.count == 1)
    let text = try bench.exportedText()
    #expect(text.contains("versao: 3"))
    #expect(text.contains("revisado: false"))
    #expect(text.contains("**00:00:06 · Ana** Ultra: bom dia, pode falar."))
    #expect(text.contains("**00:00:16 · Bruno** Ultra: vou revisar o orçamento."))
    #expect(text.contains("**00:00:21 · Carla** Ultra: eu mando o prazo."))
    #expect(!text.contains("Entendido"))
    let manifest = try bench.manifest()
    #expect(manifest.state == "saved")
    #expect(manifest.retranscription == nil)
    // A cópia do que havia antes só existe durante a escrita.
    #expect(!hasBackup(bench))
    // A regra do motor congelado fica: as instruções da gravação continuam como estavam.
    #expect(manifest.instructions?.engine == .apple)
  }

  @Test("o que está na revisão aberta vai junto, e o arquivo editado por fora fica")
  func keepsTheOpenReviewAndTheEditedFile() async throws {
    let bench = try makeBench()
    defer { bench.cleanUp() }
    let session = await record(bench)
    let url = bench.destination.appending(path: fileName)
    let edited = try String(contentsOf: url, encoding: .utf8) + "\nanotação minha\n"
    try edited.write(to: url, atomically: true, encoding: .utf8)
    let context = try #require(session.beginReview())
    let draft = Review.rename("participante-1", to: "Ana", in: context.document)

    await session.retranscribe(with: .parakeet, keeping: draft)

    #expect(try bench.exportedText() == edited)
    #expect(try bench.exportedText(copyName).contains("· Ana** Ultra: bom dia, pode falar."))
    #expect(savedVersion(session) == 2)
  }

  @Test("sem turnos salvos, as vozes são separadas como no processamento normal")
  func separatesTheVoicesWhenThereAreNoTurns() async throws {
    let bench = try makeBench()
    defer { bench.cleanUp() }
    let session = await record(bench)
    try FileManager.default.removeItem(
      at: bench.sessionFolder.appending(path: "turnos-de-voz.json"))

    await session.retranscribe(with: .parakeet)

    #expect(bench.diarizer?.receivedTracks.count == 2)
    #expect(try bench.exportedText().contains("Participante 3** Ultra: eu mando o prazo."))
  }

  @Test("a Apple ouve de novo pelo transcritor de arquivo")
  func appleHearsTheFiles() async throws {
    let bench = try makeBench()
    defer { bench.cleanUp() }
    let session = await record(bench)

    await session.retranscribe(with: .apple)

    #expect(bench.transcriber.receivedTracks.count == 4)
    #expect(session.savedNote == "Transcrito de novo com a Apple.")
    #expect(savedVersion(session) == 2)
  }

  // MARK: Falha e cancelar

  @Test("se o motor falha, a transcrição anterior continua salva e o painel diz o motivo")
  func failureKeepsThePrevious() async throws {
    let engine = OtherEngine()
    let bench = try makeBench(engine: engine)
    defer { bench.cleanUp() }
    let session = await record(bench)
    let before = try bench.exportedText()
    engine.failure = .engineModelMissing("Parakeet Ultra")

    await session.retranscribe(with: .parakeet)

    #expect(savedVersion(session) == 1)
    #expect(try bench.exportedText() == before)
    let reason = TranscriptionError.engineModelMissing("Parakeet Ultra").localizedDescription
    #expect(
      session.retranscription
        == .finished(
          note: "Não transcrevi de novo com o Parakeet Ultra: \(reason) A anterior continua salva.",
          failed: true))
    #expect(try bench.manifest().retranscription == nil)
    // Não há troca de motor às escondidas: a Apple não ouviu de novo.
    #expect(bench.transcriber.receivedTracks.count == 2)
  }

  @Test("Cancelar volta ao arquivo salvo, e o que o motor trouxer depois é ignorado")
  func cancelGoesBack() async throws {
    let engine = OtherEngine()
    engine.held = true
    let bench = try makeBench(engine: engine)
    defer { bench.cleanUp() }
    let session = await record(bench)
    let before = try bench.exportedText()

    let running = Task { await session.retranscribe(with: .parakeet) }
    await waitUntil { engine.tracks.count == 1 }
    #expect(session.retranscription == .running(engine: "Parakeet Ultra"))
    #expect(try bench.manifest().retranscription?.choice == .parakeet)
    #expect(try bench.manifest().state == "processing")
    session.cancelRetranscription()

    #expect(savedVersion(session) == 1)
    #expect(session.retranscription == .none)
    engine.held = false
    await running.value
    #expect(savedVersion(session) == 1)
    #expect(try bench.exportedText() == before)
    #expect(try bench.manifest().retranscription == nil)

    // E dá para pedir outra vez.
    await session.retranscribe(with: .parakeet)
    #expect(savedVersion(session) == 2)
  }

  @Test("a pasta de destino que some deixa o texto novo pendente, e Tentar novamente grava")
  func unavailableFolderLeavesItPending() async throws {
    let engine = OtherEngine()
    engine.held = true
    let bench = try makeBench(engine: engine)
    defer { bench.cleanUp() }
    let session = await record(bench)
    let running = Task { await session.retranscribe(with: .parakeet) }
    await waitUntil { engine.tracks.count == 1 }
    try FileManager.default.removeItem(at: bench.destination)
    try Data().write(to: bench.destination)

    engine.held = false
    await running.value

    #expect(session.state.kind == "exportPending")
    #expect(!hasBackup(bench))
    try FileManager.default.removeItem(at: bench.destination)
    await session.retry()
    #expect(savedVersion(session) == 2)
    #expect(try bench.exportedText().contains("Ultra: bom dia, pode falar."))
  }

  // MARK: Queda no meio

  /// Para o motor no meio e "derruba" o app: a pasta vai como está para uma bancada nova.
  private func crashDuringRetranscription(
    _ bench: Bench, _ engine: OtherEngine
  ) async throws -> (Bench, Session) {
    engine.held = true
    let session = await record(bench)
    try review(session)
    Task { await session.retranscribe(with: .parakeet) }
    await waitUntil { engine.tracks.count == 1 }
    let reopened = try Bench.reopening(bench)
    // A pasta de destino é a mesma de antes, com o arquivo dela.
    reopened.destinationOverride = bench.destination
    reopened.diarizer = ScriptedDiarizer(meetingTurns)
    reopened.parakeet = OtherEngine()
    let fresh = reopened.makeSession()
    fresh.resumePendingSessions()
    session.cancelRetranscription()
    engine.held = false
    return (reopened, fresh)
  }

  @Test("depois de uma queda, o painel oferece continuar, e a transcrição termina")
  func crashThenContinue() async throws {
    let engine = OtherEngine()
    let bench = try makeBench(engine: engine)
    defer { bench.cleanUp() }
    // O `.md` que a sessão antiga cancelada regravar não importa: o ledger vai na cópia da pasta.
    let (reopened, session) = try await crashDuringRetranscription(bench, engine)
    defer { reopened.cleanUp() }

    guard case .interrupted(let id) = session.state else {
      Issue.record("deveria oferecer a interrompida, está em \(session.state.kind)")
      return
    }
    #expect(session.retranscription == .interrupted)
    #expect(
      session.recovery?.message(timeZone: sessionTimeZone)
        == "O Timbro fechou enquanto transcrevia de novo (Parakeet Ultra) a reunião de "
        + "01/12, às 14h03. A transcrição anterior continua salva.")

    await session.recover(id)

    #expect(savedVersion(session) == 3)
    #expect(try reopened.exportedText().contains("· Ana** Ultra: bom dia, pode falar."))
    #expect(try reopened.manifest().retranscription == nil)
  }

  @Test("depois de uma queda, Manter a anterior volta ao arquivo salvo sem apagar nada")
  func crashThenKeepThePrevious() async throws {
    let engine = OtherEngine()
    let bench = try makeBench(engine: engine)
    defer { bench.cleanUp() }
    let (reopened, session) = try await crashDuringRetranscription(bench, engine)
    defer { reopened.cleanUp() }
    let before = try reopened.exportedText()

    session.discard()

    #expect(savedVersion(session) == 2)
    #expect(try reopened.exportedText() == before)
    #expect(reopened.sessionFolders().contains(fixedID.uuidString.lowercased()))
    #expect(
      FileManager.default.fileExists(
        atPath: reopened.sessionFolder.appending(path: "remota.caf").path))
    #expect(try reopened.manifest().state == "saved")
    #expect(try reopened.manifest().retranscription == nil)
    #expect(session.retranscriptionOptions().map(\.choice) == [.apple, .parakeet])
  }

  // MARK: Manter a anterior numa reunião organizada

  /// Uma reunião gravada e organizada pelo Claude, com o que está no disco dela.
  private func organizedMeeting(
    _ bench: Bench, _ claude: HeldClaude
  ) async throws -> (session: Session, before: SavedFiles) {
    bench.claude = claude
    await claude.release()
    let session = await record(bench)
    await waitUntil { session.organization == .organized }
    let before = try SavedFiles(of: bench)
    #expect(before.text.contains("organizado"))
    #expect(savedVersion(session) == 2)
    return (session, before)
  }

  /// O app aberto de novo sobre `folders`, com a mesma pasta de destino.
  private func relaunched(_ reopened: Bench, destination: URL) -> Session {
    reopened.destinationOverride = destination
    reopened.claude = HeldClaude()
    reopened.diarizer = ScriptedDiarizer(meetingTurns)
    reopened.parakeet = OtherEngine()
    let session = reopened.makeSession()
    session.resumePendingSessions()
    return session
  }

  /// "Derruba" o app depois de o `.md` e o documento novos serem gravados e antes de o manifesto
  /// saber: a sessão pergunta se o Claude organiza bem nesse ponto.
  private func crashWhileWriting(_ bench: Bench) async throws -> (Bench, SavedFiles) {
    let claude = HeldClaude()
    let reopened = try Bench(transcriber: bench.transcriber)
    let armed = Mutex(false)
    let sessions = bench.sessionsFolder
    let copy = reopened.sessionsFolder
    bench.onOrganizesAsked = {
      armed.withLock { isArmed in
        guard isArmed else { return }
        isArmed = false
        try? FileManager.default.copyItem(at: sessions, to: copy)
      }
    }
    let (session, before) = try await organizedMeeting(bench, claude)
    // O Claude não organiza o texto novo: a sessão que "caiu" não grava mais nada no destino.
    await claude.hold()
    armed.withLock { $0 = true }
    await session.retranscribe(with: .parakeet)
    session.cancelOrganizations()
    #expect(try bench.exportedText().contains("Ultra: bom dia, pode falar."))
    #expect(try reopened.manifest().retranscription?.choice == .parakeet)
    return (reopened, before)
  }

  @Test("numa reunião organizada, Manter a anterior deixa o arquivo organizado como estava")
  func keepThePreviousLeavesTheOrganizedFile() async throws {
    let engine = OtherEngine()
    let bench = try makeBench(engine: engine)
    defer { bench.cleanUp() }
    let (old, before) = try await organizedMeeting(bench, HeldClaude())
    engine.held = true
    Task { await old.retranscribe(with: .parakeet) }
    await waitUntil { engine.tracks.count == 1 }
    let reopened = try Bench.reopening(bench)
    defer { reopened.cleanUp() }
    let session = relaunched(reopened, destination: bench.destination)
    old.cancelRetranscription()
    engine.held = false

    session.discard()

    #expect(try SavedFiles(of: reopened) == before)
    #expect(reopened.exportedNames() == [fileName])
    #expect(session.organization == .organized)
    #expect(savedVersion(session) == 2)
  }

  @Test(
    "com o texto novo já gravado, Manter a anterior devolve o organizado byte a byte",
    arguments: [true, false])
  func keepThePreviousAfterTheNewFileWasWritten(ledgerWritten: Bool) async throws {
    let bench = try makeBench()
    defer { bench.cleanUp() }
    let (reopened, before) = try await crashWhileWriting(bench)
    defer { reopened.cleanUp() }
    if !ledgerWritten {
      // A queda entre trocar o arquivo e anotar a exportação.
      var ledger = ExportLedger.read(in: reopened.sessionFolder)
      ledger.exports.removeLast()
      try ledger.write(in: reopened.sessionFolder)
    }
    let session = relaunched(reopened, destination: bench.destination)

    session.discard()

    #expect(try SavedFiles(of: reopened) == before)
    #expect(reopened.exportedNames() == [fileName])
    #expect(session.organization == .organized)
    #expect(savedVersion(session) == 2)
    #expect(try reopened.manifest().retranscription == nil)
  }

  @Test("com o texto novo já gravado, Continuar parte do que era e grava a versão seguinte")
  func continueAfterTheNewFileWasWritten() async throws {
    let bench = try makeBench()
    defer { bench.cleanUp() }
    let (reopened, _) = try await crashWhileWriting(bench)
    defer { reopened.cleanUp() }
    let session = relaunched(reopened, destination: bench.destination)
    guard case .interrupted(let id) = session.state else {
      Issue.record("deveria oferecer a interrompida, está em \(session.state.kind)")
      return
    }

    await session.recover(id)

    #expect(savedVersion(session) == 3)
    #expect(reopened.exportedNames() == [fileName])
    #expect(try reopened.exportedText().contains("Ultra: bom dia, pode falar."))
    #expect(ExportLedger.read(in: reopened.sessionFolder).exports.map(\.version) == [1, 2, 3])
  }

  // MARK: Nuvem

  @Test("a nuvem só é oferecida pronta, ouve a reunião e o pedido é apagado no serviço")
  func hearsItInTheCloud() async throws {
    let server = FakeAssemblyAI()
    let bench = try makeBench()
    defer { bench.cleanUp() }
    // Um som curto para as duas faixas subirem.
    bench.source = ScriptedSource(pieces: [.tone(from: 0, to: 4), .silence(from: 4, to: .infinity)])
    bench.remote = ScriptedSource(pieces: [
      .tone(from: 0, to: 4, frequency: 220), .silence(from: 4, to: .infinity),
    ])
    let choice = Mutex<(settings: CloudSettings?, ready: Bool)>((nil, false))
    var limits = CloudLimits()
    limits.pollInterval = .milliseconds(5)
    bench.cloud = CloudConfiguration(
      settings: { choice.withLock { $0.settings } },
      makeTranscriber: { server.client(settings: $0) }, limits: limits,
      isReady: { choice.withLock { $0.ready } })
    let session = await record(bench)
    #expect(server.uploads.isEmpty)

    #expect(session.retranscriptionOptions().map(\.choice) == [.apple, .parakeet])
    choice.withLock { $0 = (CloudSettings(), false) }
    #expect(session.retranscriptionOptions().map(\.choice) == [.apple, .parakeet])
    choice.withLock { $0.ready = true }
    let cloud = try #require(session.retranscriptionOptions().last)
    #expect(cloud.choice == .cloud)
    #expect(cloud.name == "Nuvem (AssemblyAI)")
    #expect(cloud.detail == "pela sua conta; o áudio sai do Mac")

    await session.retranscribe(with: .cloud)

    #expect(savedVersion(session) == 2)
    #expect(session.savedNote == "Transcrito de novo na nuvem.")
    #expect(try bench.exportedText().contains("Nuvem: bom dia, estamos ouvindo."))
    #expect(server.uploads.count == 2)
    await waitUntil(timeout: .seconds(30)) { server.kept.isEmpty }
    #expect(server.kept.isEmpty)
    #expect(try bench.manifest().cloud == nil)
  }

  // MARK: Organização

  @Test("a organização em andamento não grava por cima: o Claude organiza o texto novo")
  func organizesTheNewText() async throws {
    let claude = HeldClaude()
    let bench = try makeBench()
    defer { bench.cleanUp() }
    bench.claude = claude
    let session = await record(bench)
    #expect(session.organization == .organizing)

    await session.retranscribe(with: .parakeet)
    await claude.release()
    await waitUntil { session.organization != .organizing }

    #expect(session.organization == .organized)
    let text = try bench.exportedText()
    #expect(text.contains("organizado"))
    #expect(text.contains("Ultra: bom dia, pode falar."))
    #expect(!text.contains("Entendido"))
  }

  @Test("se a nova transcrição não sai, a organização de antes volta a andar")
  func resumesTheOrganization() async throws {
    let engine = OtherEngine()
    engine.failure = .engineModelMissing("Parakeet Ultra")
    let claude = HeldClaude()
    let bench = try makeBench(engine: engine)
    defer { bench.cleanUp() }
    bench.claude = claude
    let session = await record(bench)

    await session.retranscribe(with: .parakeet)

    #expect(session.organization == .organizing)
    await claude.release()
    await waitUntil { session.organization != .organizing }
    #expect(session.organization == .organized)
    #expect(try bench.exportedText().contains("Entendido"))
  }

  // MARK: Estimativa e manifesto

  @Test("a espera é dita em minutos, para cima")
  func spokenEstimate() {
    #expect(RetranscriptionEstimate.spoken(10) == "menos de 1 min")
    #expect(RetranscriptionEstimate.spoken(61) == "cerca de 2 min")
    #expect(RetranscriptionEstimate.spoken(3_605) == "cerca de 1 h 01 min")
    let apple = RetranscriptionRequest(choice: .apple)
    // Uma reunião de uma hora com as duas faixas, na Apple por arquivo.
    #expect(RetranscriptionEstimate.text(for: apple, audio: 7_200) == "cerca de 2 min")
    #expect(
      RetranscriptionEstimate.text(
        for: RetranscriptionRequest(choice: .cloud), audio: 7_200) == nil)
  }

  @Test("o modelo do Parakeet pedido vale para a pasta, mesmo com o v3 congelado")
  func requestedModelWinsOverTheFrozenOne() throws {
    let repositories = try FakeParakeetRepositories()
    defer { repositories.cleanUp() }
    try repositories.put(.v3)
    try repositories.put(.ultra)
    try repositories.put(.vocabulary)
    let folder = try repositories.putSession(state: "processing", engine: .parakeet, model: .v3)
    let track = folder.appending(path: "remota.caf")
    #expect(repositories.models.version(forTrack: track) == .v3)

    var manifest = try SessionManifest.read(from: folder.appending(path: "manifesto.json"))
    manifest.retranscription = RetranscriptionRequest(choice: .parakeet, parakeetModel: .ultra)
    try manifest.write(to: folder.appending(path: "manifesto.json"))

    #expect(repositories.models.version(forTrack: track) == .ultra)
  }
}
