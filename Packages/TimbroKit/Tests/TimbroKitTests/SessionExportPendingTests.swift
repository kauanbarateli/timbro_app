import Foundation
import Testing

@testable import TimbroKit

private let day: TimeInterval = 24 * 60 * 60

@MainActor
@Suite("Sessão: pasta indisponível e retenção")
struct SessionExportPendingTests {
  /// Grava 65 s e encerra com a pasta de destino como a bancada a tem agora.
  private func finishedSession(_ bench: Bench) async -> Session {
    let session = bench.makeSession()
    await session.start()
    bench.clock.advance(65)
    await session.stop()
    return session
  }

  /// Um volume que não está montado: nem a pasta nem a pasta de cima existem.
  private func unplugged(_ bench: Bench) -> URL {
    bench.root.appending(path: "Volumes/Externo/Reuniões", directoryHint: .isDirectory)
  }

  // MARK: Pasta indisponível

  @Test("volume removido: exportPending com a pasta, o texto guardado e nada reprocessado")
  func removedVolumeLeavesTheSessionPending() async throws {
    let bench = try Bench()
    defer { bench.cleanUp() }
    bench.destinationOverride = unplugged(bench)
    let session = bench.makeSession()
    let log = StateLog(session, watching: bench)

    await session.start()
    bench.clock.advance(65)
    await session.stop()

    #expect(
      session.state
        == .exportPending(reason: .folderUnavailable(path: unplugged(bench).path)))
    #expect(log.kinds == ["recording", "processing", "exportPending"])
    #expect(try bench.manifest().state == "exportPending")
    // O texto processado e as faixas continuam na pasta da sessão.
    for name in ["documento.json", "microfone.caf", "transcricao-bruta.json"] {
      #expect(
        FileManager.default.fileExists(atPath: bench.sessionFolder.appending(path: name).path))
    }
    #expect(!FileManager.default.fileExists(atPath: unplugged(bench).path))
  }

  @Test("um arquivo no lugar da pasta também é pasta indisponível")
  func fileInPlaceOfTheFolder() async throws {
    let bench = try Bench()
    defer { bench.cleanUp() }
    try Data().write(to: bench.destination)
    let session = await finishedSession(bench)

    guard case .exportPending(.folderUnavailable(let path)) = session.state else {
      Issue.record("esperava exportPending, veio \(session.state)")
      return
    }
    #expect(path == bench.destination.path)
  }

  @Test("Escolher outro local exporta o documento já processado, sem transcrever de novo")
  func choosingAnotherFolderExportsWithoutReprocessing() async throws {
    let bench = try Bench()
    defer { bench.cleanUp() }
    bench.destinationOverride = unplugged(bench)
    let session = await finishedSession(bench)
    let other = bench.root.appending(path: "Outra pasta", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: other, withIntermediateDirectories: true)
    let log = StateLog(session)

    session.export(to: other)

    guard case .saved(let file, let version, _) = session.state else {
      Issue.record("esperava saved, veio \(session.state)")
      return
    }
    #expect(file.deletingLastPathComponent().path == other.path)
    #expect(version == 1)
    #expect(log.kinds == ["saved"])
    #expect(
      try String(contentsOf: file, encoding: .utf8) == (try golden("microfone-simples")))
    // Uma transcrição só, de uma faixa só.
    #expect(bench.transcriber.receivedTracks.count == 1)
    let manifest = try bench.manifest()
    #expect(manifest.state == "saved")
    #expect(manifest.exportedFile == "Reunião de 01-12-2026 14h03.md")
    // O registro de exportações aponta para a pasta nova, de onde as revisões vão partir.
    #expect(ExportLedger.read(in: bench.sessionFolder).last?.folder == other.path)
  }

  @Test("a outra pasta também falha: segue em exportPending, e dá para escolher uma terceira")
  func chosenFolderCanFailToo() async throws {
    let bench = try Bench()
    defer { bench.cleanUp() }
    bench.destinationOverride = unplugged(bench)
    let session = await finishedSession(bench)
    let alsoGone = bench.root.appending(path: "Volumes/Outro/Reuniões", directoryHint: .isDirectory)

    session.export(to: alsoGone)

    #expect(session.state == .exportPending(reason: .folderUnavailable(path: alsoGone.path)))
    let working = bench.root.appending(path: "Documentos/Reuniões", directoryHint: .isDirectory)
    session.export(to: working)
    #expect(session.state.kind == "saved")
  }

  @Test("Tentar novamente, com a pasta de volta, salva sem reprocessar")
  func retryAfterTheFolderComesBack() async throws {
    let bench = try Bench()
    defer { bench.cleanUp() }
    try Data().write(to: bench.destination)
    let session = await finishedSession(bench)
    #expect(session.state.kind == "exportPending")

    try FileManager.default.removeItem(at: bench.destination)
    await session.retry()

    #expect(session.state.kind == "saved")
    #expect(bench.transcriber.receivedTracks.count == 1)
    #expect(bench.exportedNames() == ["Reunião de 01-12-2026 14h03.md"])
  }

  @Test("fechar a exportação pendente guarda a sessão para a próxima vez")
  func dismissingKeepsThePendingSession() async throws {
    let bench = try Bench()
    defer { bench.cleanUp() }
    bench.destinationOverride = unplugged(bench)
    let session = await finishedSession(bench)

    session.dismiss()

    #expect(session.state == .ready)
    #expect(bench.sessionFolders().count == 1)
    #expect(try bench.manifest().state == "exportPending")
  }

  @Test("Escolher outro local fora de exportPending é ignorado")
  func exportToIsIgnoredOutsideExportPending() async throws {
    let bench = try Bench()
    defer { bench.cleanUp() }
    let session = bench.makeSession()

    session.export(to: bench.destination)

    #expect(session.state == .ready)
    #expect(bench.exportedNames().isEmpty)
  }

  // MARK: Ao reabrir o app

  @Test("ao reabrir com a pasta de volta, a exportação pendente é feita sozinha, sem transcrever")
  func pendingExportIsRetriedOnLaunch() async throws {
    let bench = try Bench()
    defer { bench.cleanUp() }
    bench.destinationOverride = unplugged(bench)
    _ = await finishedSession(bench)
    let fresh = try Bench.reopening(
      bench, transcriber: ScriptedTranscriber([.failure(.failed("não devia ser chamado"))]))
    defer { fresh.cleanUp() }
    let session = fresh.makeSession()
    let log = StateLog(session)

    session.resumePendingSessions()

    guard case .saved(let file, _, _) = session.state else {
      Issue.record("esperava saved, veio \(session.state)")
      return
    }
    #expect(file.lastPathComponent == "Reunião de 01-12-2026 14h03.md")
    #expect(log.kinds == ["saved"])
    #expect(fresh.transcriber.receivedTracks.isEmpty)
    #expect(try fresh.exportedText() == (try golden("microfone-simples")))
  }

  @Test("ao reabrir com a pasta ainda ausente, volta a exportPending sem renovar o prazo de 7 dias")
  func pendingExportStaysPendingWithoutRenewingTheClock() async throws {
    let bench = try Bench()
    defer { bench.cleanUp() }
    bench.destinationOverride = unplugged(bench)
    _ = await finishedSession(bench)
    let fresh = try Bench.reopening(bench)
    fresh.destinationOverride = unplugged(fresh)
    defer { fresh.cleanUp() }
    let before = try fresh.sessionManifestBytes()
    let session = fresh.makeSession()
    fresh.clock.advance(3 * day)

    session.resumePendingSessions()

    #expect(session.state.kind == "exportPending")
    #expect(try fresh.sessionManifestBytes() == before)
    // Passados mais 5 dias (8 desde o primeiro erro), a sessão vence, mesmo reaberta no meio.
    fresh.clock.advance(5 * day)
    let later = fresh.makeSession()
    later.resumePendingSessions()
    #expect(later.state == .ready)
    #expect(fresh.sessionFolders().isEmpty)
  }

  // MARK: Retenção

  @Test("com Manter áudio, fechar a sessão salva guarda a pasta, e ela nunca vence")
  func keepAudioSessionNeverExpires() async throws {
    let bench = try Bench()
    defer { bench.cleanUp() }
    bench.keepAudio = true
    let session = await finishedSession(bench)

    session.dismiss()

    #expect(session.state == .ready)
    #expect(bench.sessionFolders().count == 1)
    #expect(try bench.manifest().state == "kept")
    bench.clock.advance(90 * day)
    let later = bench.makeSession()
    later.resumePendingSessions()
    #expect(later.state == .ready)
    #expect(later.retentionNotice == nil)
    #expect(bench.sessionFolders().count == 1)
  }

  @Test("sem Manter áudio, fechar a sessão salva apaga a pasta")
  func dismissCleansTheFolderByDefault() async throws {
    let bench = try Bench()
    defer { bench.cleanUp() }
    let session = await finishedSession(bench)

    session.dismiss()

    #expect(bench.sessionFolders().isEmpty)
  }

  @Test("ao abrir o app, a sessão pendente com mais de 7 dias é apagada, com aviso")
  func oldPendingSessionsAreCleanedWithANotice() async throws {
    let bench = try Bench(transcriber: ScriptedTranscriber([.failure(.failed("quebrou"))]))
    defer { bench.cleanUp() }
    let first = bench.makeSession()
    await first.start()
    await first.stop()
    first.dismiss()  // falha de transcrição: a pasta fica para depois
    #expect(bench.sessionFolders().count == 1)
    bench.clock.advance(7 * day + 60)
    let session = bench.makeSession()
    let log = StateLog(session)

    session.resumePendingSessions()

    #expect(session.state == .ready)
    #expect(log.states.isEmpty)
    #expect(bench.sessionFolders().isEmpty)
    #expect(
      session.retentionNotice == "Apaguei 1 gravação que estava guardada havia mais de 7 dias.")

    session.acknowledgeRetentionNotice()
    #expect(session.retentionNotice == nil)
  }

  @Test("até 7 dias, a sessão pendente fica, e a gravação interrompida é oferecida")
  func recentPendingSessionsAreKept() async throws {
    let bench = try Bench(transcriber: ScriptedTranscriber([.failure(.failed("quebrou"))]))
    defer { bench.cleanUp() }
    let first = bench.makeSession()
    await first.start()
    await first.stop()
    first.dismiss()
    bench.clock.advance(6 * day)
    let session = bench.makeSession()

    session.resumePendingSessions()

    #expect(session.state == .interrupted(sessionID: fixedID))
    #expect(session.retentionNotice == nil)
    #expect(bench.sessionFolders().count == 1)
  }

  @Test("o aviso conta quantas gravações foram apagadas, e as recentes seguem à espera")
  func noticeCountsAndSparesTheRecent() async throws {
    let bench = try Bench(transcriber: ScriptedTranscriber([.failure(.failed("quebrou"))]))
    defer { bench.cleanUp() }
    for _ in 0..<2 {
      let id = UUID()
      bench.idGenerator = { id }
      let session = bench.makeSession()
      await session.start()
      await session.stop()
      session.dismiss()
    }
    bench.clock.advance(8 * day)
    let recent = UUID()
    bench.idGenerator = { recent }
    let latest = bench.makeSession()
    await latest.start()
    await latest.stop()
    latest.dismiss()
    let session = bench.makeSession()

    session.resumePendingSessions()

    #expect(
      session.retentionNotice == "Apaguei 2 gravações que estavam guardadas havia mais de 7 dias.")
    #expect(session.state == .interrupted(sessionID: recent))
    #expect(bench.sessionFolders() == [recent.uuidString.lowercased()])
  }
}
