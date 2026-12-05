import Foundation
import Synchronization
import Testing

@testable import TimbroKit

/// As instruções que Configurações tem agora. O teste as muda no meio da gravação.
private final class LiveInstructions: Sendable {
  private let current: Mutex<LocalInstructions>
  init(_ instructions: LocalInstructions) { current = Mutex(instructions) }
  var value: LocalInstructions {
    get { current.withLock { $0 } }
    set { current.withLock { $0 = newValue } }
  }
}

private let appleInstructions = LocalInstructions(engine: .apple)
private let parakeetInstructions = LocalInstructions(engine: .parakeet)

private let appleText = "Texto da Apple, que perdeu a segunda voz."
private let parakeetText = "Texto do Parakeet, inteiro e com as três vozes."
private let appleSegments = [Segment(start: 2, end: 6, text: appleText)]
private let parakeetSegments = [Segment(start: 2, end: 6, text: parakeetText)]

/// Um Parakeet falso que resolve o modelo como o de verdade: o congelado no manifesto da sessão.
private final class VersionedParakeet: ParakeetTranscribing {
  private let models: ParakeetModels
  private let versions = Mutex<[ParakeetVersion]>([])
  var used: [ParakeetVersion] { versions.withLock { $0 } }

  init(models: ParakeetModels) { self.models = models }

  var versionForNewRecording: ParakeetVersion { models.versionForNewRecording }
  var installedVersion: ParakeetVersion? { models.currentVersion }

  func transcribe(
    track: URL, language: Locale, vocabulary: [String],
    progress: @escaping @Sendable (Double) -> Void
  ) async throws -> [Segment] {
    guard let version = models.version(forTrack: track) else {
      throw TranscriptionError.engineModelMissing(TranscriptionEngine.parakeet.name)
    }
    versions.withLock { $0.append(version) }
    progress(1)
    return parakeetSegments
  }
}

/// A costura Configurações → Sessão do ticket 23: o motor de transcrição escolhido congela no
/// manifesto ao iniciar, vale para **Tentar novamente** e para a recuperação, e sem o modelo do
/// Parakeet a sessão transcreve pela Apple e avisa.
@MainActor
@Suite("Sessão: motor de transcrição congelado no manifesto")
struct SessionEngineTests {
  private let bench: Bench
  private let apple = ScriptedTranscriber(segments: appleSegments)

  init() throws {
    bench = try Bench()
  }

  private func makeSession(
    in bench: Bench? = nil, apple: any Transcriber? = nil, parakeet: (any Transcriber)?,
    instructions: LiveInstructions
  ) -> Session {
    let bench = bench ?? self.bench
    let source = bench.source
    let folder = bench.destination
    return Session(
      configuration: SessionConfiguration(
        clock: bench.clock, permissions: bench.permissions,
        makeMicrophone: { _ in source },
        stallCheck: bench.stallCheck, diskCheck: bench.disk.check, powerEvents: bench.power,
        manifestRefresh: bench.manifestRefresh,
        transcriber: apple ?? self.apple, parakeet: parakeet,
        storageRoot: bench.sessionsFolder, destination: { folder }, timeZone: sessionTimeZone,
        instructions: { instructions.value }, makeID: { fixedID }))
  }

  private func recordAndStop(_ session: Session) async {
    await session.start()
    bench.clock.advance(65)
    await session.stop()
  }

  @Test("sem escolher nada, a Apple transcreve e o Parakeet nem é chamado")
  func appleIsTheDefault() async throws {
    defer { bench.cleanUp() }
    let parakeet = ScriptedTranscriber(segments: parakeetSegments)
    let session = makeSession(
      parakeet: parakeet, instructions: LiveInstructions(LocalInstructions()))

    await recordAndStop(session)

    #expect(session.state.kind == "saved")
    #expect(apple.receivedTracks.count == 1)
    #expect(parakeet.receivedTracks.isEmpty)
    #expect(try bench.manifest().instructions?.engine == .apple)
    #expect(session.engineNote == nil)
    #expect(session.savedNote == nil)
    #expect(try bench.exportedText().contains(appleText))
  }

  @Test("o Parakeet escolhido entra no manifesto ao iniciar, e mudar no meio da gravação não vale")
  func frozenAtStart() async throws {
    defer { bench.cleanUp() }
    let parakeet = ScriptedTranscriber(segments: parakeetSegments)
    let live = LiveInstructions(parakeetInstructions)
    let session = makeSession(parakeet: parakeet, instructions: live)

    await session.start()
    #expect(try bench.manifest().instructions?.engine == .parakeet)
    live.value = appleInstructions
    bench.clock.advance(65)
    await session.stop()

    #expect(session.state.kind == "saved")
    #expect(try bench.manifest().instructions?.engine == .parakeet)
    #expect(parakeet.receivedTracks.count == 1)
    #expect(apple.receivedTracks.isEmpty)
    #expect(try bench.exportedText().contains(parakeetText))
    #expect(session.savedNote == nil)
  }

  @Test(
    "a Apple escolhida, o Parakeet que ficou configurado não é chamado, mesmo se Configurações mudar"
  )
  func appleFrozenToo() async throws {
    defer { bench.cleanUp() }
    let parakeet = ScriptedTranscriber(segments: parakeetSegments)
    let live = LiveInstructions(appleInstructions)
    let session = makeSession(parakeet: parakeet, instructions: live)

    await session.start()
    live.value = parakeetInstructions
    bench.clock.advance(65)
    await session.stop()

    #expect(parakeet.receivedTracks.isEmpty)
    #expect(try bench.exportedText().contains(appleText))
  }

  @Test("Tentar novamente depois de uma falha usa o motor congelado, não o de agora")
  func retryUsesTheFrozenEngine() async throws {
    defer { bench.cleanUp() }
    let parakeet = ScriptedTranscriber([.failure(.failed("deu ruim")), .segments(parakeetSegments)])
    let live = LiveInstructions(parakeetInstructions)
    let session = makeSession(parakeet: parakeet, instructions: live)

    await recordAndStop(session)
    #expect(session.state.kind == "failed")
    // Uma falha que não é do modelo ausente não vira Apple em silêncio.
    #expect(apple.receivedTracks.isEmpty)

    live.value = appleInstructions
    await session.retry()

    #expect(session.state.kind == "saved")
    #expect(parakeet.receivedTracks.count == 2)
    #expect(apple.receivedTracks.isEmpty)
    #expect(try bench.manifest().instructions?.engine == .parakeet)
    #expect(try bench.exportedText().contains(parakeetText))
  }

  @Test("a recuperação de uma gravação interrompida usa o motor do manifesto")
  func recoveryUsesTheManifestEngine() async throws {
    defer { bench.cleanUp() }
    let parakeet = ScriptedTranscriber(segments: parakeetSegments)
    let crashed = makeSession(
      parakeet: parakeet, instructions: LiveInstructions(parakeetInstructions))
    await crashed.start()
    bench.clock.advance(65)
    await bench.waitForMicrophone(seconds: 65)

    let fresh = try Bench.reopening(bench)
    defer { fresh.cleanUp() }
    let freshParakeet = ScriptedTranscriber(segments: parakeetSegments)
    let freshApple = ScriptedTranscriber(segments: appleSegments)
    // O app reaberto tem a Apple escolhida em Configurações: o manifesto é que manda.
    let session = makeSession(
      in: fresh, apple: freshApple, parakeet: freshParakeet,
      instructions: LiveInstructions(appleInstructions))
    session.resumePendingSessions()

    await session.recover(fixedID)

    #expect(session.state.kind == "saved")
    #expect(freshParakeet.receivedTracks.count == 1)
    #expect(freshApple.receivedTracks.isEmpty)
    #expect(try fresh.exportedText().contains(parakeetText))
    await crashed.stop()
  }

  // MARK: O modelo do Parakeet (ticket 31)

  @Test("a versão do Parakeet congela ao iniciar: o Ultra que chega no meio não troca o modelo")
  func parakeetVersionIsFrozen() async throws {
    defer { bench.cleanUp() }
    let disk = try FakeParakeetRepositories(sessions: bench.sessionsFolder)
    defer { disk.cleanUp() }
    try disk.put(.v3)
    let parakeet = VersionedParakeet(models: disk.models)
    let session = makeSession(
      parakeet: parakeet, instructions: LiveInstructions(parakeetInstructions))

    await session.start()
    #expect(try bench.manifest().instructions?.parakeetModel == .v3)
    try await disk.models.install()
    #expect(disk.has(.v3))
    bench.clock.advance(65)
    await session.stop()

    #expect(session.state.kind == "saved")
    #expect(parakeet.used == [.v3])
    #expect(apple.receivedTracks.isEmpty)
    #expect(session.engineNote == nil)
    #expect(try bench.manifest().instructions?.parakeetModel == .v3)

    disk.models.removeV3IfUnused()
    #expect(!disk.has(.v3))
  }

  @Test("depois de um kill -9 com o Ultra já instalado, a recuperação termina com o v3")
  func recoveryKeepsTheFrozenVersion() async throws {
    defer { bench.cleanUp() }
    let disk = try FakeParakeetRepositories(sessions: bench.sessionsFolder)
    defer { disk.cleanUp() }
    try disk.put(.v3)
    let crashed = makeSession(
      parakeet: VersionedParakeet(models: disk.models),
      instructions: LiveInstructions(parakeetInstructions))
    await crashed.start()
    bench.clock.advance(65)
    await bench.waitForMicrophone(seconds: 65)

    // Com o app morto, o download do Ultra termina (e a pasta do v3 fica, porque há uma gravação).
    try await disk.models.install()
    #expect(disk.has(.v3))

    let fresh = try Bench.reopening(bench)
    defer { fresh.cleanUp() }
    let parakeet = VersionedParakeet(models: disk.models)
    let session = makeSession(
      in: fresh, parakeet: parakeet, instructions: LiveInstructions(parakeetInstructions))
    session.resumePendingSessions()
    await session.recover(fixedID)

    #expect(session.state.kind == "saved")
    #expect(parakeet.used == [.v3])
    await crashed.stop()
  }

  @Test("uma gravação nova depois do Ultra congela o Ultra")
  func newRecordingsUseUltra() async throws {
    defer { bench.cleanUp() }
    let disk = try FakeParakeetRepositories(sessions: bench.sessionsFolder)
    defer { disk.cleanUp() }
    try await disk.models.install()
    let parakeet = VersionedParakeet(models: disk.models)
    let session = makeSession(
      parakeet: parakeet, instructions: LiveInstructions(parakeetInstructions))

    await recordAndStop(session)

    #expect(try bench.manifest().instructions?.parakeetModel == .ultra)
    #expect(parakeet.used == [.ultra])
  }

  @Test("com a Apple escolhida, o manifesto não ganha modelo do Parakeet")
  func appleHasNoParakeetModel() async throws {
    defer { bench.cleanUp() }
    let disk = try FakeParakeetRepositories(sessions: bench.sessionsFolder)
    defer { disk.cleanUp() }
    try disk.put(.v3)
    let session = makeSession(
      parakeet: VersionedParakeet(models: disk.models),
      instructions: LiveInstructions(appleInstructions))

    await recordAndStop(session)

    #expect(try bench.manifest().instructions?.parakeetModel == nil)
  }

  // MARK: Sem o modelo

  @Test("com o modelo do Parakeet sumido, a sessão transcreve pela Apple, avisa e não falha")
  func missingModelFallsBackToApple() async throws {
    defer { bench.cleanUp() }
    let parakeet = ScriptedTranscriber([.failure(.engineModelMissing("Parakeet v3"))])
    let session = makeSession(
      parakeet: parakeet, instructions: LiveInstructions(parakeetInstructions))
    let log = StateLog(session)

    await recordAndStop(session)

    #expect(session.state.kind == "saved")
    #expect(log.kinds == ["recording", "processing", "saved"])
    #expect(parakeet.receivedTracks.count == 1)
    #expect(apple.receivedTracks.count == 1)
    #expect(try bench.exportedText().contains(appleText))
    let note = try #require(session.engineNote)
    #expect(note.contains("Parakeet") && note.contains("Apple"))
    #expect(session.savedNote == note)
    // A escolha congelada continua sendo a que a pessoa fez: uma nova tentativa pode achar o
    // modelo de volta.
    #expect(try bench.manifest().instructions?.engine == .parakeet)
  }

  @Test("na troca para a Apple a barra recomeça do zero e depois só cresce até o fim")
  func progressRestartsOnFallback() async throws {
    defer { bench.cleanUp() }
    // O Parakeet chega a 50% da primeira faixa e perde o modelo: a Apple recomeça.
    let parakeet = ScriptedTranscriber(
      [.failure(.engineModelMissing("Parakeet v3"))], progressSteps: [0.5])
    let session = makeSession(
      parakeet: parakeet, instructions: LiveInstructions(parakeetInstructions))
    let log = StateLog(session)

    await recordAndStop(session)

    let transcribing: [Double] = log.states.compactMap {
      if case .processing(.transcribing, let progress) = $0 { return progress }
      return nil
    }
    let reset = try #require(transcribing.lastIndex(of: 0))
    #expect(reset > 0)
    let afterReset = Array(transcribing[reset...])
    #expect(afterReset == afterReset.sorted())
    #expect(afterReset.last == 1)
  }

  @Test("sem Parakeet configurado nesta versão, o motor escolhido cai na Apple com o aviso")
  func noParakeetConfigured() async throws {
    defer { bench.cleanUp() }
    let session = makeSession(
      parakeet: nil, instructions: LiveInstructions(parakeetInstructions))

    await recordAndStop(session)

    #expect(session.state.kind == "saved")
    #expect(apple.receivedTracks.count == 1)
    #expect(session.engineNote != nil)
    #expect(try bench.exportedText().contains(appleText))
  }

  @Test("uma falha do Parakeet que não é o modelo ausente falha a sessão e deixa tentar de novo")
  func otherFailuresStayFailures() async throws {
    defer { bench.cleanUp() }
    let parakeet = ScriptedTranscriber([.failure(.failed("memória"))])
    let session = makeSession(
      parakeet: parakeet, instructions: LiveInstructions(parakeetInstructions))

    await recordAndStop(session)

    guard case .failed(_, let recoverable) = session.state else {
      Issue.record("esperava falha, veio \(session.state.kind)")
      return
    }
    #expect(recoverable)
    #expect(apple.receivedTracks.isEmpty)
    #expect(session.engineNote == nil)
  }

  @Test("o aviso do motor some com a sessão, e a seguinte começa sem ele")
  func noteClearsWithTheSession() async throws {
    defer { bench.cleanUp() }
    let parakeet = ScriptedTranscriber([.failure(.engineModelMissing("Parakeet v3"))])
    let session = makeSession(
      parakeet: parakeet, instructions: LiveInstructions(parakeetInstructions))

    await recordAndStop(session)
    #expect(session.engineNote != nil)
    session.dismiss()

    #expect(session.engineNote == nil)
    #expect(session.savedNote == nil)
  }
}
