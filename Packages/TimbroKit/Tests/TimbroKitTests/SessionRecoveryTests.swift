import Foundation
import Testing

@testable import TimbroKit

private let day: TimeInterval = 24 * 60 * 60

@MainActor
@Suite("Sessão: recuperação ao reabrir o app")
struct SessionRecoveryTests {
  /// Grava `seconds` de silêncio com o microfone falso e deixa a sessão aberta: o processo vai
  /// cair aqui, com a pasta como está no disco.
  private func recording(_ bench: Bench, seconds: Double = 65) async -> Session {
    let session = bench.makeSession()
    await session.start()
    bench.clock.advance(seconds)
    await bench.waitForMicrophone(seconds: seconds)
    return session
  }

  // MARK: Oferecer

  @Test("depois de uma queda durante a gravação, oferece processar e não mexe na pasta")
  func offersRecoveryAfterACrash() async throws {
    let bench = try Bench()
    defer { bench.cleanUp() }
    let crashed = await recording(bench)
    let fresh = try Bench.reopening(bench)
    defer { fresh.cleanUp() }
    let before = try fresh.sessionManifestBytes()
    let session = fresh.makeSession()
    let log = StateLog(session)

    session.resumePendingSessions()

    #expect(session.state == .interrupted(sessionID: fixedID))
    #expect(log.kinds == ["interrupted"])
    let summary = try #require(session.recovery)
    #expect(abs(summary.recordedDuration - 65) < 0.01)
    #expect(summary.sourceName == nil)
    #expect(summary.startedAt == bench.clock.now().addingTimeInterval(-65))
    // O manifesto continua dizendo onde a gravação parou.
    #expect(try fresh.sessionManifestBytes() == before)
    #expect(try fresh.manifest().state == "recording")
    #expect(fresh.exportedNames().isEmpty)
    await crashed.stop()
  }

  @Test("com a gravação pausada quando o app caiu, também oferece")
  func offersRecoveryWhenCrashedWhilePaused() async throws {
    let bench = try Bench()
    defer { bench.cleanUp() }
    let crashed = await recording(bench, seconds: 20)
    await crashed.pause()
    let fresh = try Bench.reopening(bench)
    defer { fresh.cleanUp() }
    let session = fresh.makeSession()

    session.resumePendingSessions()

    #expect(try fresh.manifest().state == "paused")
    #expect(session.state == .interrupted(sessionID: fixedID))
    #expect(abs((session.recovery?.recordedDuration ?? 0) - 20) < 0.01)
    await crashed.stop()
  }

  @Test("com uma sessão sem nada a retomar, abrir o app não muda nada")
  func nothingToResume() async throws {
    let bench = try Bench()
    defer { bench.cleanUp() }
    let session = bench.makeSession()
    let log = StateLog(session)

    session.resumePendingSessions()

    #expect(session.state == .ready)
    #expect(log.states.isEmpty)
    #expect(session.recovery == nil)
    #expect(session.retentionNotice == nil)
  }

  @Test("Iniciar fica desabilitado enquanto a gravação interrompida não é resolvida")
  func startIsBlockedWhileInterrupted() async throws {
    let bench = try Bench()
    defer { bench.cleanUp() }
    let crashed = await recording(bench, seconds: 10)
    let fresh = try Bench.reopening(bench)
    defer { fresh.cleanUp() }
    let session = fresh.makeSession()
    session.resumePendingSessions()

    await session.start()

    #expect(session.state == .interrupted(sessionID: fixedID))
    #expect(fresh.source.starts == 0)
    await crashed.stop()
  }

  // MARK: Processar o que foi gravado

  @Test("Processar usa as faixas que sobraram e entrega o mesmo Markdown de uma gravação inteira")
  func recoveringProducesTheMarkdown() async throws {
    let bench = try Bench()
    defer { bench.cleanUp() }
    let crashed = await recording(bench)
    let fresh = try Bench.reopening(bench)
    defer { fresh.cleanUp() }
    let session = fresh.makeSession()
    let log = StateLog(session, watching: fresh)
    session.resumePendingSessions()

    await session.recover(fixedID)

    #expect(session.state.kind == "saved")
    #expect(log.kinds == ["interrupted", "processing", "saved"])
    #expect(try fresh.exportedText() == (try golden("microfone-simples")))
    // Transcreveu a faixa que estava na pasta, e não a de outra sessão.
    #expect(
      fresh.transcriber.receivedTracks.map(\.lastPathComponent) == ["microfone.caf"])
    #expect(
      fresh.transcriber.receivedTracks.first?.deletingLastPathComponent()
        .resolvingSymlinksInPath().path == fresh.sessionFolder.resolvingSymlinksInPath().path)
    let manifest = try fresh.manifest()
    #expect(manifest.state == "saved")
    #expect(manifest.duration.map { abs($0 - 65) < 0.01 } == true)
    #expect(manifest.exportedFile == "Reunião de 01-12-2026 14h03.md")
    #expect(session.recovery == nil)
    await crashed.stop()
  }

  @Test("as pausas e as lacunas já registradas valem: entram no manifesto e no Markdown")
  func pausesAndGapsAlreadyRecordedHold() async throws {
    let bench = try Bench(
      transcriber: ScriptedTranscriber(segments: [
        Segment(start: 2, end: 5, text: "Bom dia, vamos começar.")
      ]))
    defer { bench.cleanUp() }
    bench.manifestRefresh = .milliseconds(5)
    // O microfone entrega até 10 s, fica pausado de 10 s a 40 s, volta a 40 s, mas só entrega de
    // novo a partir de 44 s: 4 s de lacuna, que na linha do tempo cai de 10 s a 14 s.
    bench.source = ScriptedSource(pieces: [
      .silence(from: 0, to: 10), .silence(from: 44, to: .infinity),
    ])
    let crashed = bench.makeSession()
    await crashed.start()
    bench.clock.advance(10)
    await crashed.pause()
    bench.clock.advance(30)
    await crashed.resume()
    bench.clock.advance(4)
    bench.clock.advance(6)  // 44 a 50: a fonte volta, e o gravador registra a lacuna
    await bench.waitForMicrophone(seconds: 20)
    await waitUntil { ((try? bench.manifest().gaps) ?? nil)?.isEmpty == false }
    // A queda do app: o manifesto já tem a lacuna, que só o relatório de encerramento traria.
    let onDisk = try bench.manifest()
    #expect(onDisk.state == "recording")
    #expect(onDisk.gaps?.count == 1)
    #expect(onDisk.pauses?.count == 1)

    let fresh = try Bench.reopening(bench)
    defer { fresh.cleanUp() }
    let session = fresh.makeSession()
    session.resumePendingSessions()
    await session.recover(fixedID)

    #expect(session.state.kind == "saved")
    let manifest = try fresh.manifest()
    #expect(manifest.pauses?.map(\.reason) == ["user"])
    #expect(manifest.pauses?.map(\.start) == [10])
    #expect(manifest.pauses?.map(\.duration) == [30])
    #expect(manifest.gaps?.map(\.track) == ["microphone"])
    #expect(manifest.gaps?.first?.kind == .interruption)
    #expect(
      manifest.gaps?.first.map { abs($0.start - 10) < 0.01 && abs($0.duration - 4) < 0.01 } == true)
    #expect(try fresh.exportedText() == (try golden("recuperada-com-pausa-e-lacuna")))
    await crashed.stop()
  }

  @Test("a gravação encerrada por falta de disco guarda o motivo, e a recuperação o anota")
  func diskFullReasonSurvives() async throws {
    let bench = try Bench()
    defer { bench.cleanUp() }
    let crashed = await recording(bench, seconds: 30)
    // O processo cai logo depois de encerrar por falta de espaço, durante o processamento.
    var manifest = try bench.manifest()
    manifest.state = "processing"
    manifest.step = "transcribing"
    manifest.endReason = StopReason.diskFull.rawValue
    manifest.endedAt = bench.clock.now()
    manifest.duration = 30
    try manifest.write(
      to: bench.sessionFolder.appending(path: "manifesto.json"))
    let fresh = try Bench.reopening(bench)
    defer { fresh.cleanUp() }
    let session = fresh.makeSession()
    session.resumePendingSessions()

    await session.recover(fixedID)

    #expect(session.stopReason == .diskFull)
    #expect(
      try fresh.exportedText().contains(
        "> Gravação encerrada em 00:00:30: pouco espaço livre no disco."))
    await crashed.stop()
  }

  @Test("a queda no meio do processamento reaproveita o documento que já estava pronto")
  func processingCrashKeepsTheDocument() async throws {
    let bench = try Bench()
    defer { bench.cleanUp() }
    bench.keepAudio = true
    let first = bench.makeSession()
    await first.start()
    bench.clock.advance(65)
    await first.stop()
    #expect(first.state.kind == "saved")
    // O app caiu depois de escrever documento.json e antes de terminar de exportar.
    var manifest = try bench.manifest()
    manifest.state = "processing"
    manifest.step = "writingMarkdown"
    manifest.exportedFile = nil
    try manifest.write(to: bench.sessionFolder.appending(path: "manifesto.json"))
    let fresh = try Bench.reopening(
      bench, transcriber: ScriptedTranscriber([.failure(.failed("não devia ser chamado"))]))
    defer { fresh.cleanUp() }
    let session = fresh.makeSession()
    session.resumePendingSessions()

    await session.recover(fixedID)

    #expect(session.state.kind == "saved")
    #expect(fresh.transcriber.receivedTracks.isEmpty)
    #expect(try fresh.exportedText() == (try golden("microfone-simples")))
  }

  @Test("se o motor falha ao processar, a sessão fica guardada para Tentar novamente")
  func engineFailureWhileRecoveringIsRecoverable() async throws {
    let bench = try Bench()
    defer { bench.cleanUp() }
    let crashed = await recording(bench, seconds: 10)
    let fresh = try Bench.reopening(
      bench, transcriber: ScriptedTranscriber([.failure(.failed("quebrou"))]))
    defer { fresh.cleanUp() }
    let session = fresh.makeSession()
    session.resumePendingSessions()

    await session.recover(fixedID)

    guard case .failed(.transcription, let recoverable) = session.state else {
      Issue.record("esperava failed(transcription), veio \(session.state)")
      return
    }
    #expect(recoverable)
    #expect(fresh.sessionFolders().count == 1)
    await crashed.stop()
  }

  @Test("recuperar com outro identificador, ou fora do estado, é ignorado")
  func recoverIgnoresTheWrongRequest() async throws {
    let bench = try Bench()
    defer { bench.cleanUp() }
    let crashed = await recording(bench, seconds: 10)
    let fresh = try Bench.reopening(bench)
    defer { fresh.cleanUp() }
    let session = fresh.makeSession()

    await session.recover(fixedID)  // ainda em ready
    #expect(session.state == .ready)

    session.resumePendingSessions()
    await session.recover(UUID())  // outra sessão
    #expect(session.state == .interrupted(sessionID: fixedID))
    await crashed.stop()
  }

  // MARK: Descartar

  @Test("Descartar apaga a pasta da gravação interrompida e volta a ready")
  func discardRemovesTheFolder() async throws {
    let bench = try Bench()
    defer { bench.cleanUp() }
    let crashed = await recording(bench, seconds: 10)
    let fresh = try Bench.reopening(bench)
    defer { fresh.cleanUp() }
    let session = fresh.makeSession()
    session.resumePendingSessions()
    #expect(fresh.sessionFolders().count == 1)

    session.discard()

    #expect(session.state == .ready)
    #expect(fresh.sessionFolders().isEmpty)
    #expect(session.recovery == nil)
    #expect(fresh.exportedNames().isEmpty)
    await crashed.stop()
  }

  @Test("com duas gravações interrompidas, a mais recente vem primeiro e a outra, depois")
  func severalInterruptedSessionsOneAtATime() async throws {
    let bench = try Bench()
    defer { bench.cleanUp() }
    let older = UUID()
    let newer = UUID()
    bench.idGenerator = { older }
    let first = bench.makeSession()
    await first.start()
    bench.clock.advance(30)
    await first.stop()  // sessão antiga, terminada: vira "saved"
    var manifest = try bench.manifest(of: older)
    manifest.state = "recording"  // ... e finge que parou no meio
    try manifest.write(
      to: bench.sessionsFolder.appending(path: older.uuidString.lowercased())
        .appending(path: "manifesto.json"))
    bench.clock.advance(3_600)
    bench.idGenerator = { newer }
    let crashed = bench.makeSession()
    await crashed.start()
    bench.clock.advance(20)
    let fresh = try Bench.reopening(bench)
    defer { fresh.cleanUp() }
    let session = fresh.makeSession()
    let log = StateLog(session)

    session.resumePendingSessions()
    #expect(session.state == .interrupted(sessionID: newer))

    session.discard()
    #expect(session.state == .interrupted(sessionID: older))

    session.discard()
    #expect(session.state == .ready)
    #expect(log.kinds == ["interrupted", "ready"])
    #expect(fresh.sessionFolders().isEmpty)
    await crashed.stop()
  }
}
