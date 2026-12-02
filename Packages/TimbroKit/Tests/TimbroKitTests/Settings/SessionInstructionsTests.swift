import Foundation
import Synchronization
import Testing

@testable import TimbroKit

/// Um transcritor que lembra o que a sessão lhe pediu: o idioma e o vocabulário de cada faixa.
private final class AskedTranscriber: Transcriber {
  private let asked = Mutex<[(language: String, vocabulary: [String])]>([])

  var requests: [(language: String, vocabulary: [String])] { asked.withLock { $0 } }

  func transcribe(
    track: URL, language: Locale, vocabulary: [String],
    progress: @escaping @Sendable (Double) -> Void
  ) async throws -> [Segment] {
    asked.withLock { $0.append((language.identifier(.bcp47), vocabulary)) }
    progress(1)
    return briefing
  }
}

/// As instruções que Configurações tem agora. O teste as muda no meio da gravação.
private final class LiveInstructions: Sendable {
  private let current: Mutex<LocalInstructions>
  init(_ instructions: LocalInstructions) { current = Mutex(instructions) }
  var value: LocalInstructions {
    get { current.withLock { $0 } }
    set { current.withLock { $0 = newValue } }
  }
}

private let evening = LocalInstructions(
  language: "en-US", ownName: "Kauan", terms: ["Timbro", "Segundo Cérebro"],
  format: MarkdownFormat(timestamps: false))
private let morning = LocalInstructions(
  language: "pt-BR", ownName: "Bernardo", terms: ["FluidAudio"],
  format: MarkdownFormat(timestamps: true))

/// A costura Configurações → Sessão: as instruções do modo Local ficam congeladas no manifesto ao
/// iniciar e valem a sessão inteira (especificação, seção 7).
@MainActor
@Suite("Sessão: instruções do modo Local congeladas no manifesto")
struct SessionInstructionsTests {
  private let bench: Bench

  init() throws {
    bench = try Bench()
  }

  private func makeSession(
    transcriber: any Transcriber, instructions: (@Sendable () -> LocalInstructions)?,
    keepAudio: (@Sendable () -> Bool)? = nil, destination: (@Sendable () -> URL)? = nil,
    ids: @escaping @Sendable () -> UUID = { fixedID }
  ) -> Session {
    let source = bench.source
    let folder = bench.destination
    return Session(
      configuration: SessionConfiguration(
        clock: bench.clock, permissions: bench.permissions,
        makeMicrophone: { _ in source },
        stallCheck: bench.stallCheck, diskCheck: bench.disk.check, powerEvents: bench.power,
        transcriber: transcriber, storageRoot: bench.sessionsFolder,
        destination: destination ?? { folder }, timeZone: sessionTimeZone,
        userName: "Nome fixo", instructions: instructions, keepAudioProvider: keepAudio,
        makeID: ids))
  }

  @Test("as instruções de Configurações entram no manifesto ao iniciar e mudar no meio não vale")
  func frozenAtStart() async throws {
    defer { bench.cleanUp() }
    let live = LiveInstructions(evening)
    let transcriber = AskedTranscriber()
    let session = makeSession(transcriber: transcriber, instructions: { live.value })

    await session.start()
    #expect(try bench.manifest().instructions == evening)

    // A pessoa mexe em Configurações com a gravação em andamento.
    live.value = morning
    bench.clock.advance(65)
    await session.stop()

    #expect(session.state.kind == "saved")
    #expect(try bench.manifest().instructions == evening)
    #expect(transcriber.requests.map(\.language) == ["en-US"])
    #expect(transcriber.requests.map(\.vocabulary) == [["Timbro", "Segundo Cérebro"]])
    let text = try bench.exportedText()
    #expect(text.contains("**Kauan** Bom dia, vamos começar a reunião."))
    #expect(text.contains("falantes: [Kauan]"))
    #expect(!text.contains("00:00:02 · "))
  }

  @Test("a sessão seguinte lê as instruções de novo")
  func nextSessionReadsAgain() async throws {
    defer { bench.cleanUp() }
    let live = LiveInstructions(evening)
    let transcriber = AskedTranscriber()
    let counter = Mutex(0)
    let second = UUID(uuidString: "11111111-2222-4333-8444-555555555555")!
    let session = makeSession(
      transcriber: transcriber, instructions: { live.value },
      ids: {
        counter.withLock {
          $0 += 1
          return $0 == 1 ? fixedID : second
        }
      })

    await session.start()
    bench.clock.advance(65)
    await session.stop()
    // Dispensar apaga a pasta da sessão: o manifesto da primeira se lê antes.
    let firstInstructions = try bench.manifest(of: fixedID).instructions
    session.dismiss()
    live.value = morning

    await session.start()
    bench.clock.advance(65)
    await session.stop()

    #expect(firstInstructions == evening)
    #expect(try bench.manifest(of: second).instructions == morning)
    #expect(transcriber.requests.map(\.language) == ["en-US", "pt-BR"])
    let text = try bench.exportedText("Reunião de 01-12-2026 14h04.md")
    #expect(text.contains("Bernardo"))
    #expect(text.contains("· Bernardo**"))
  }

  @Test("tentar de novo depois de uma falha usa as instruções congeladas, não as de agora")
  func retryKeepsTheFrozenInstructions() async throws {
    defer { bench.cleanUp() }
    let live = LiveInstructions(evening)
    let transcriber = ScriptedTranscriber(
      [.failure(.modelMissing("en-US")), .segments(briefing)])
    let session = makeSession(transcriber: transcriber, instructions: { live.value })

    await session.start()
    bench.clock.advance(65)
    await session.stop()
    #expect(session.state.kind == "failed")

    live.value = morning
    await session.retry()

    #expect(session.state.kind == "saved")
    #expect(transcriber.receivedLanguages == ["en-US", "en-US"])
    #expect(try bench.manifest().instructions == evening)
    #expect(try bench.exportedText().contains("**Kauan** "))
  }

  @Test("sem instruções de Configurações, valem o idioma e o nome fixos da configuração")
  func fallsBackToTheConfiguration() async throws {
    defer { bench.cleanUp() }
    let session = makeSession(transcriber: AskedTranscriber(), instructions: nil)

    await session.start()

    #expect(
      try bench.manifest().instructions
        == LocalInstructions(language: "pt-BR", ownName: "Nome fixo"))
  }

  @Test("o manifesto de uma sessão sem instruções, de antes deste ticket, continua legível")
  func oldManifestStillReads() async throws {
    defer { bench.cleanUp() }
    let session = makeSession(transcriber: AskedTranscriber(), instructions: { evening })
    await session.start()
    let url = bench.sessionFolder.appending(path: "manifesto.json")
    var json = try #require(
      try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
    json["instructions"] = nil
    try JSONSerialization.data(withJSONObject: json).write(to: url)

    #expect(try bench.manifest().instructions == nil)
  }

  // MARK: Pasta e Manter áudio

  @Test(
    "a pasta de destino é lida a cada exportação: a escolha de Configurações vale sem reabrir o app"
  )
  func destinationIsReadEachTime() async throws {
    defer { bench.cleanUp() }
    let store = TestDefaults()
    defer { store.cleanUp() }
    let preferences = Preferences(defaults: store.defaults)
    preferences.destinationFolder = bench.root.appending(path: "Atas", directoryHint: .isDirectory)
    let session = makeSession(
      transcriber: AskedTranscriber(), instructions: nil,
      destination: { preferences.effectiveDestination })

    await session.start()
    bench.clock.advance(65)
    await session.stop()

    #expect(session.state.kind == "saved")
    let exported = bench.root.appending(path: "Atas/Reunião de 01-12-2026 14h03.md")
    #expect(FileManager.default.fileExists(atPath: exported.path))
    #expect(bench.exportedNames().isEmpty)
  }

  @Test(
    "Manter áudio é lido na hora de dispensar: ligado depois de iniciar, a pasta da sessão fica")
  func keepAudioIsReadWhenDismissing() async throws {
    defer { bench.cleanUp() }
    let store = TestDefaults()
    defer { store.cleanUp() }
    let preferences = Preferences(defaults: store.defaults)
    let session = makeSession(
      transcriber: AskedTranscriber(), instructions: nil, keepAudio: { preferences.keepAudio })

    await session.start()
    bench.clock.advance(65)
    await session.stop()
    preferences.keepAudio = true
    session.dismiss()

    #expect(bench.sessionFolders() == [fixedID.uuidString.lowercased()])
  }

  @Test("com Manter áudio desligado, dispensar apaga a pasta da sessão")
  func keepAudioOffDeletesTheFolder() async throws {
    defer { bench.cleanUp() }
    let store = TestDefaults()
    defer { store.cleanUp() }
    let preferences = Preferences(defaults: store.defaults)
    let session = makeSession(
      transcriber: AskedTranscriber(), instructions: nil, keepAudio: { preferences.keepAudio })

    await session.start()
    bench.clock.advance(65)
    await session.stop()
    session.dismiss()

    #expect(bench.sessionFolders().isEmpty)
  }
}
