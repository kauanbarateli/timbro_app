import Foundation
import Testing

@testable import TimbroKit

private let saoPaulo = TimeZone(identifier: "America/Sao_Paulo")!
private let fixedID = UUID(uuidString: "7F9C2E1A-3B4D-4C5E-9F60-1A2B3C4D5E6F")!

private let briefing: [Segment] = [
  Segment(start: 2.9, end: 5.4, text: "Bom dia, vamos começar a reunião."),
  Segment(
    start: 9, end: 15,
    text: "Preciso falar sobre o orçamento de dezembro, os prazos e a ação de revisão."),
  Segment(start: 41.7, end: 44, text: "Pronto, é isso. Obrigado!"),
]

/// Tudo o que um teste da sessão precisa: pastas temporárias, relógio, fontes e transcritor
/// falsos.
@MainActor
private final class Bench {
  let root: URL
  let clock = ManualClock()
  let permissions: FakePermissions
  var source = ScriptedSource()
  var transcriber: ScriptedTranscriber
  var userName: String?
  var keepAudio = false
  var idGenerator: @Sendable () -> UUID = { fixedID }

  var sessionsFolder: URL { root.appending(path: "Sessoes", directoryHint: .isDirectory) }
  var destination: URL { root.appending(path: "Documentos/Reuniões", directoryHint: .isDirectory) }

  init(
    permission: PermissionStatus = .granted, answerToRequest: Bool = true,
    transcriber: ScriptedTranscriber = ScriptedTranscriber(segments: briefing)
  ) throws {
    root = FileManager.default.temporaryDirectory.appending(
      path: "timbro-sessao-\(UUID().uuidString)", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(
      at: root.appending(path: "Documentos"), withIntermediateDirectories: true)
    permissions = FakePermissions(status: permission, answerToRequest: answerToRequest)
    self.transcriber = transcriber
  }

  func cleanUp() { try? FileManager.default.removeItem(at: root) }

  func makeSession() -> Session {
    let source = source
    return Session(
      configuration: SessionConfiguration(
        clock: clock, permissions: permissions,
        makeMicrophone: { _ in source },
        transcriber: transcriber,
        storageRoot: sessionsFolder,
        destination: { [destination] in destination },
        timeZone: saoPaulo, userName: userName, keepAudio: keepAudio,
        makeID: idGenerator))
  }

  func sessionFolders() -> [String] {
    (try? FileManager.default.contentsOfDirectory(atPath: sessionsFolder.path))?.sorted() ?? []
  }

  func exportedNames() -> [String] {
    (try? FileManager.default.contentsOfDirectory(atPath: destination.path))?.sorted() ?? []
  }

  func manifest(of id: UUID = fixedID) throws -> SessionManifest {
    let url = sessionsFolder.appending(path: id.uuidString.lowercased()).appending(
      path: "manifesto.json")
    return try SessionManifest.read(from: url)
  }
}

/// Registra cada estado que a sessão anuncia.
@MainActor
private final class StateLog {
  var states: [SessionState] = []
  var manifestStates: [String?] = []

  init(_ session: Session, watching bench: Bench? = nil) {
    session.onStateChange = { [self] state in
      states.append(state)
      manifestStates.append(try? bench?.manifest().state)
    }
  }

  var kinds: [String] {
    states.reduce(into: []) { kinds, state in
      if kinds.last != state.kind { kinds.append(state.kind) }
    }
  }
}

@MainActor
@Suite("Sessão: do microfone ao Markdown")
struct SessionTests {
  // MARK: Caminho feliz

  @Test("grava, transcreve e salva: o Markdown é o arquivo-ouro")
  func recordsAndSavesGoldenMarkdown() async throws {
    let bench = try Bench()
    defer { bench.cleanUp() }
    let session = bench.makeSession()
    let log = StateLog(session)

    await session.start()
    #expect(session.state == .recording(startedAt: bench.clock.now()))
    bench.clock.advance(65)
    await session.stop()

    let file = bench.destination.appending(path: "Reunião de 01-12-2026 14h03.md")
    #expect(session.state == .saved(file: file, version: 1, needsReview: false))
    #expect(try String(contentsOf: file, encoding: .utf8) == (try golden("microfone-simples")))
    #expect(log.kinds == ["recording", "processing", "saved"])
  }

  @Test("o contador de progresso é real, só cresce e passa pelas duas etapas")
  func processingProgressIsMonotonic() async throws {
    let bench = try Bench()
    defer { bench.cleanUp() }
    let session = bench.makeSession()
    let log = StateLog(session)

    await session.start()
    bench.clock.advance(65)
    await session.stop()

    let steps: [(ProcessingStep, Double)] = log.states.compactMap {
      if case .processing(let step, let progress) = $0 { return (step, progress) }
      return nil
    }
    #expect(steps.first?.0 == .transcribing)
    #expect(steps.last?.0 == .writingMarkdown)
    let transcribing = steps.filter { $0.0 == .transcribing }.map(\.1)
    #expect(transcribing == transcribing.sorted())
    #expect(transcribing.contains(0.25) && transcribing.contains(0.5) && transcribing.last == 1)
    // Escrever o arquivo vem depois de a transcrição terminar.
    let firstWriting = steps.firstIndex { $0.0 == .writingMarkdown }!
    #expect(steps[..<firstWriting].allSatisfy { $0.0 == .transcribing })
  }

  @Test("o manifesto é gravado a cada transição, e fica de acordo com o estado anunciado")
  func manifestFollowsEveryTransition() async throws {
    let bench = try Bench()
    defer { bench.cleanUp() }
    let session = bench.makeSession()
    let log = StateLog(session, watching: bench)

    await session.start()
    bench.clock.advance(65)
    await session.stop()

    for (state, manifest) in zip(log.states, log.manifestStates) {
      #expect(manifest == state.kind)
    }
    let final = try bench.manifest()
    #expect(final.state == "saved")
    #expect(final.duration == 65)
    #expect(final.tracks["microphone"] == "microfone.caf")
    #expect(final.exportedFile == "Reunião de 01-12-2026 14h03.md")
    #expect(final.version == 1)
  }

  @Test("a pasta da sessão guarda faixa, manifesto, transcrição bruta e documento")
  func sessionFolderLayout() async throws {
    let bench = try Bench()
    defer { bench.cleanUp() }
    let session = bench.makeSession()

    await session.start()
    bench.clock.advance(65)
    await session.stop()

    let folder = bench.sessionsFolder.appending(path: fixedID.uuidString.lowercased())
    let names = try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted()
    #expect(
      names == ["documento.json", "manifesto.json", "microfone.caf", "transcricao-bruta.json"])
    #expect(bench.transcriber.receivedTracks == [folder.appending(path: "microfone.caf")])
    #expect(bench.transcriber.receivedLanguages == ["pt-BR"])
  }

  @Test("o nome configurado substitui Você; trechos vazios não viram fala")
  func configuredNameAndEmptySegments() async throws {
    let bench = try Bench(
      transcriber: ScriptedTranscriber(segments: [
        Segment(start: 2, end: 3, text: "  Olá  "),
        Segment(start: 4, end: 5, text: "   "),
      ]))
    defer { bench.cleanUp() }
    bench.userName = "Kauan"
    let session = bench.makeSession()

    await session.start()
    bench.clock.advance(10)
    await session.stop()

    let text = try String(
      contentsOf: bench.destination.appending(path: "Reunião de 01-12-2026 14h03.md"),
      encoding: .utf8)
    #expect(text.contains("falantes: [Kauan]"))
    #expect(text.contains("**00:00:02 · Kauan** Olá\n"))
    #expect(!text.contains("00:00:04"))
  }

  @Test("silêncio vira um arquivo sem falas, e não uma falha")
  func silenceStillSaves() async throws {
    let bench = try Bench(transcriber: ScriptedTranscriber(segments: []))
    defer { bench.cleanUp() }
    let session = bench.makeSession()

    await session.start()
    bench.clock.advance(12)
    await session.stop()

    #expect(session.state.kind == "saved")
    let text = try String(
      contentsOf: bench.destination.appending(path: "Reunião de 01-12-2026 14h03.md"),
      encoding: .utf8)
    #expect(text == (try golden("sem-falas")))
  }

  @Test("dois arquivos com o mesmo nome: o segundo vira (2)")
  func nameConflictBecomesTwo() async throws {
    let bench = try Bench()
    defer { bench.cleanUp() }
    // Sessões diferentes, com identificadores diferentes, no mesmo minuto.
    bench.idGenerator = { UUID() }

    for _ in 0..<2 {
      let session = bench.makeSession()
      await session.start()
      await session.stop()
      #expect(session.state.kind == "saved")
    }

    #expect(
      bench.exportedNames() == [
        "Reunião de 01-12-2026 14h03 (2).md", "Reunião de 01-12-2026 14h03.md",
      ])
  }

  // MARK: Permissão

  @Test("microfone negado leva a needsPermission, sem criar sessão nem abrir o microfone")
  func deniedMicrophone() async throws {
    let bench = try Bench(permission: .denied)
    defer { bench.cleanUp() }
    let session = bench.makeSession()
    let log = StateLog(session)

    await session.start()

    #expect(session.state == .needsPermission(missing: [.microphone]))
    #expect(log.kinds == ["needsPermission"])
    #expect(bench.source.starts == 0)
    #expect(bench.sessionFolders().isEmpty)
    #expect(bench.permissions.requestCount == 0)
  }

  @Test("microfone ainda não decidido: pede a permissão e grava se a pessoa aceita")
  func undecidedMicrophoneAccepted() async throws {
    let bench = try Bench(permission: .notDetermined)
    defer { bench.cleanUp() }
    let session = bench.makeSession()

    await session.start()

    #expect(bench.permissions.requestCount == 1)
    #expect(session.state.kind == "recording")
  }

  @Test("microfone ainda não decidido e recusado leva a needsPermission")
  func undecidedMicrophoneRefused() async throws {
    let bench = try Bench(permission: .notDetermined, answerToRequest: false)
    defer { bench.cleanUp() }
    let session = bench.makeSession()

    await session.start()

    #expect(bench.permissions.requestCount == 1)
    #expect(session.state == .needsPermission(missing: [.microphone]))
    #expect(bench.source.starts == 0)
  }

  @Test("Tentar novamente depois de permitir nos Ajustes começa a gravar")
  func retryAfterGrantingInSettings() async throws {
    let bench = try Bench(permission: .denied)
    defer { bench.cleanUp() }
    let session = bench.makeSession()
    await session.start()

    bench.permissions.set(.granted)
    await session.retry()

    #expect(session.state.kind == "recording")
    #expect(bench.source.starts == 1)
  }

  @Test("Tentar novamente com a permissão ainda negada continua pedindo a permissão")
  func retryStillDenied() async throws {
    let bench = try Bench(permission: .denied)
    defer { bench.cleanUp() }
    let session = bench.makeSession()
    await session.start()

    await session.retry()

    #expect(session.state == .needsPermission(missing: [.microphone]))
    #expect(bench.permissions.requestCount == 0)
  }

  // MARK: Ações inválidas

  @Test("Iniciar durante a gravação e Encerrar sem gravar são ignorados")
  func invalidActionsAreIgnored() async throws {
    let bench = try Bench()
    defer { bench.cleanUp() }
    let session = bench.makeSession()

    await session.stop()
    #expect(session.state == .ready)

    await session.start()
    await session.start()
    #expect(bench.source.starts == 1)
    #expect(session.state.kind == "recording")
  }

  // MARK: Falhas

  @Test("falha do motor: failed recuperável, faixa guardada, e Tentar novamente salva")
  func transcriberFailureThenRetry() async throws {
    let transcriber = ScriptedTranscriber([
      .failure(.modelMissing("pt-BR")), .segments(briefing),
    ])
    let bench = try Bench(transcriber: transcriber)
    defer { bench.cleanUp() }
    let session = bench.makeSession()

    await session.start()
    bench.clock.advance(65)
    await session.stop()

    guard case .failed(.transcription(let message), let recoverable) = session.state else {
      Issue.record("esperava failed(transcription), veio \(session.state)")
      return
    }
    #expect(recoverable)
    #expect(message.contains("pt-BR"))
    let audio = bench.sessionsFolder.appending(
      path: "\(fixedID.uuidString.lowercased())/microfone.caf")
    #expect(FileManager.default.fileExists(atPath: audio.path))
    #expect(try bench.manifest().state == "failed")
    #expect(bench.exportedNames().isEmpty)

    await session.retry()

    #expect(session.state.kind == "saved")
    #expect(
      try String(
        contentsOf: bench.destination.appending(path: "Reunião de 01-12-2026 14h03.md"),
        encoding: .utf8)
        == (try golden("microfone-simples")))
  }

  @Test("pasta de destino impossível: failed recuperável, sem reprocessar a faixa")
  func exportFailureThenRetry() async throws {
    let bench = try Bench()
    defer { bench.cleanUp() }
    // Um arquivo no lugar da pasta Reuniões.
    try Data().write(to: bench.destination)
    let session = bench.makeSession()
    await session.start()
    bench.clock.advance(65)
    await session.stop()

    guard case .failed(.export, let recoverable) = session.state else {
      Issue.record("esperava failed(export), veio \(session.state)")
      return
    }
    #expect(recoverable)

    try FileManager.default.removeItem(at: bench.destination)
    await session.retry()

    #expect(session.state.kind == "saved")
    // A transcrição aconteceu uma vez só.
    #expect(bench.transcriber.receivedTracks.count == 1)
    #expect(bench.exportedNames() == ["Reunião de 01-12-2026 14h03.md"])
  }

  @Test("o microfone não abre: failed sem recuperação e a faixa vazia é descartada")
  func sourceFailsToStart() async throws {
    let bench = try Bench()
    defer { bench.cleanUp() }
    bench.source = ScriptedSource(startError: "dispositivo ocupado")
    let session = bench.makeSession()

    await session.start()

    guard case .failed(.capture(let message), let recoverable) = session.state else {
      Issue.record("esperava failed(capture), veio \(session.state)")
      return
    }
    #expect(!recoverable)
    #expect(message.contains("dispositivo ocupado"))

    session.dismiss()
    #expect(session.state == .ready)
  }

  // MARK: Fechar

  @Test("fechar depois de salvo volta a ready e apaga a pasta da sessão, mas não o .md")
  func dismissAfterSavedCleansAudio() async throws {
    let bench = try Bench()
    defer { bench.cleanUp() }
    let session = bench.makeSession()
    await session.start()
    bench.clock.advance(65)
    await session.stop()
    #expect(bench.sessionFolders().count == 1)

    session.dismiss()

    #expect(session.state == .ready)
    #expect(bench.sessionFolders().isEmpty)
    #expect(bench.exportedNames() == ["Reunião de 01-12-2026 14h03.md"])
  }

  @Test("com Manter áudio ligado, a pasta da sessão fica")
  func keepAudioKeepsFolder() async throws {
    let bench = try Bench()
    defer { bench.cleanUp() }
    bench.keepAudio = true
    let session = bench.makeSession()
    await session.start()
    await session.stop()

    session.dismiss()

    #expect(bench.sessionFolders().count == 1)
  }

  @Test("fechar uma falha recuperável guarda a sessão para depois")
  func dismissFailureKeepsSession() async throws {
    let bench = try Bench(transcriber: ScriptedTranscriber([.failure(.failed("quebrou"))]))
    defer { bench.cleanUp() }
    let session = bench.makeSession()
    await session.start()
    await session.stop()

    session.dismiss()

    #expect(session.state == .ready)
    #expect(bench.sessionFolders().count == 1)
  }

  @Test("depois de fechar, uma nova sessão pode começar")
  func startsAgainAfterDismiss() async throws {
    let bench = try Bench()
    defer { bench.cleanUp() }
    bench.idGenerator = { UUID() }
    let session = bench.makeSession()
    await session.start()
    await session.stop()
    session.dismiss()

    await session.start()

    #expect(session.state.kind == "recording")
  }

  // MARK: Amplitude

  @Test("a amplitude da fonte chega à sessão e volta a zero quando a gravação acaba")
  func amplitudeFollowsSource() async throws {
    let bench = try Bench()
    defer { bench.cleanUp() }
    bench.source = ScriptedSource(levels: [0.2, 0.5])
    let session = bench.makeSession()

    await session.start()
    for _ in 0..<200 where session.amplitude != 0.5 { await Task.yield() }
    #expect(session.amplitude == 0.5)

    await session.stop()
    #expect(session.amplitude == 0)
  }
}
