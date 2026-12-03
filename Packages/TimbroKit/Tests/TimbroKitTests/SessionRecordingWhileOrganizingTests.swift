import Foundation
import Synchronization
import Testing

@testable import TimbroKit

private let firstName = "Reunião de 01-12-2026 14h03.md"
private let laterIDs = (1...3).map {
  UUID(uuidString: "11111111-2222-4333-8444-00000000000\($0)")!
}

/// Dá para gravar outra reunião enquanto a anterior é organizada, e o que acontece com a anterior
/// não atrapalha a nova nem se perde (ticket 26).
@MainActor
@Suite("Sessão: gravar enquanto a anterior é organizada")
struct SessionRecordingWhileOrganizingTests {
  private func bench(claude: any ClaudeRunning, keepAudio: Bool = false) throws -> Bench {
    let bench = try Bench(
      transcriber: ScriptedTranscriber(microphone: briefing, remote: meetingSpeech))
    bench.diarizer = ScriptedDiarizer(meetingTurns)
    bench.claude = claude
    bench.keepAudio = keepAudio
    let ids = Mutex([fixedID] + laterIDs)
    bench.idGenerator = { ids.withLock { $0.removeFirst() } }
    return bench
  }

  private func record(_ session: Session, _ bench: Bench) async {
    await session.start(sourceApp: firefox)
    bench.clock.advance(65)
    await session.stop()
  }

  private func finished(_ session: Session) async {
    await waitUntil { session.organization != .organizing }
  }

  private func isRecording(_ session: Session) -> Bool {
    if case .recording = session.state { true } else { false }
  }

  private func exists(_ bench: Bench, _ id: UUID) -> Bool {
    FileManager.default.fileExists(atPath: folder(bench, id).path)
  }

  private func folder(_ bench: Bench, _ id: UUID) -> URL {
    bench.sessionFolder.deletingLastPathComponent().appending(path: id.uuidString.lowercased())
  }

  /// Falha no limite do plano nas `failures` primeiras chamadas e ecoa o resto.
  private static func failing(_ failures: Int = 1) -> ScriptedClaude {
    ScriptedClaude { request, call in
      if call <= failures { throw OrganizationFailure.planLimit }
      return EchoClaude.answer(request)
    }
  }

  // MARK: A anterior ainda no Claude

  @Test("a gravação nova começa com a anterior no Claude, que sai organizada sem tocar nela")
  func recordsWhileOrganizing() async throws {
    let claude = HeldClaude()
    let bench = try bench(claude: claude)
    defer { bench.cleanUp() }
    let session = bench.makeSession()
    await record(session, bench)
    #expect(session.organization == .organizing)

    await session.start(sourceApp: firefox)

    #expect(isRecording(session))
    #expect(session.organization == .off)
    #expect(OrganizationRecord.read(in: folder(bench, fixedID))?.isClosed == true)

    await claude.release()
    await waitUntil { !exists(bench, fixedID) }

    #expect(try bench.exportedText(firstName).contains("organizado: true"))
    #expect(!exists(bench, fixedID))
    #expect(isRecording(session))
    #expect(session.organizationProblem == nil)

    bench.clock.advance(65)
    await session.stop()
    await finished(session)

    #expect(session.savedNote == "Organizada pelo Claude.\nA reunião anterior foi organizada.")
  }

  @Test("a anterior falha durante a gravação nova: nada muda nela, e o aviso espera o fim")
  func previousFailureWaits() async throws {
    let claude = FailingOnceWhenReleased()
    let bench = try bench(claude: claude)
    defer { bench.cleanUp() }
    let session = bench.makeSession()
    await record(session, bench)
    await session.start(sourceApp: firefox)

    await claude.release()
    await waitUntil { session.organizationProblem != nil }

    #expect(isRecording(session))
    #expect(session.organization == .off)

    bench.clock.advance(65)
    await session.stop()
    await finished(session)

    #expect(
      session.savedNote == "Organizada pelo Claude.\nUma reunião anterior não foi organizada.")
    session.dismiss()
    #expect(session.state == .ready)
    #expect(session.organizationProblem?.sessionID == fixedID)

    session.retryOrganization()
    await waitUntil { !exists(bench, fixedID) }

    #expect(try bench.exportedText(firstName).contains("organizado: true"))
  }

  // MARK: A anterior falhou e ainda está na tela

  @Test(
    "gravar com a falha na tela guarda a anterior, com Tentar de novo e Entendi",
    arguments: [false, true])
  func keepsFailureOnScreen(keepAudio: Bool) async throws {
    let bench = try bench(claude: Self.failing(), keepAudio: keepAudio)
    defer { bench.cleanUp() }
    let session = bench.makeSession()
    await record(session, bench)
    await finished(session)
    #expect(session.organization == .failed(.planLimit))

    await session.start(sourceApp: firefox)

    #expect(isRecording(session))
    #expect(session.organizationProblem?.failure == .planLimit)
    #expect(exists(bench, fixedID))
    #expect(OrganizationRecord.read(in: folder(bench, fixedID))?.isClosed == true)
    if keepAudio { #expect(try bench.manifest(of: fixedID).state == "kept") }

    bench.clock.advance(65)
    await session.stop()
    await finished(session)
    session.dismiss()
    session.dismissOrganizationProblem()

    // Entendida a falha, vale a retenção de uma sessão já fechada.
    #expect(exists(bench, fixedID) == keepAudio)
    #expect(OrganizationRecord.read(in: folder(bench, fixedID)) == nil)
  }

  @Test("o aviso da anterior não aparece no meio da troca de uma gravação por outra")
  func noFlashWhileStarting() async throws {
    let bench = try bench(claude: Self.failing())
    defer { bench.cleanUp() }
    let session = bench.makeSession()
    await record(session, bench)
    await finished(session)
    var offered: [Bool] = []
    session.onStateChange = { [unowned session] state in
      if state == .ready { offered.append(session.organizationProblem != nil) }
    }

    await session.start(sourceApp: firefox)

    #expect(offered == [false])
    #expect(session.organizationProblem != nil)
  }

  // MARK: Nova gravação, no painel de arquivo salvo

  @Test("Nova gravação vai do arquivo salvo para os controles sem perder a falha")
  func prepareNewRecordingKeepsFailure() async throws {
    let bench = try bench(claude: Self.failing())
    defer { bench.cleanUp() }
    let session = bench.makeSession()
    await record(session, bench)
    await finished(session)

    session.prepareNewRecording()

    #expect(session.state == .ready)
    #expect(session.organization == .off)
    #expect(session.organizationProblem?.failure == .planLimit)
    #expect(exists(bench, fixedID))

    // Fora do arquivo salvo não faz nada.
    session.prepareNewRecording()
    #expect(session.state == .ready)
    #expect(session.organizationProblem != nil)
  }

  @Test("Nova gravação com a anterior no Claude deixa a organização seguir")
  func prepareNewRecordingWhileOrganizing() async throws {
    let claude = HeldClaude()
    let bench = try bench(claude: claude)
    defer { bench.cleanUp() }
    let session = bench.makeSession()
    await record(session, bench)

    session.prepareNewRecording()

    #expect(session.state == .ready)
    #expect(exists(bench, fixedID))
    await claude.release()
    await waitUntil { !exists(bench, fixedID) }
    #expect(try bench.exportedText(firstName).contains("organizado: true"))
  }

  // MARK: O que o painel conta das anteriores

  @Test("duas anteriores organizadas durante a terceira: o painel conta, só daquela vez")
  func countsEarlierSuccesses() async throws {
    let claude = HeldClaude()
    let bench = try bench(claude: claude)
    defer { bench.cleanUp() }
    let session = bench.makeSession()
    await record(session, bench)
    await record(session, bench)
    await session.start(sourceApp: firefox)
    await claude.release()
    await waitUntil { !exists(bench, fixedID) && !exists(bench, laterIDs[0]) }
    bench.clock.advance(65)
    await session.stop()
    await finished(session)

    #expect(
      session.savedNote
        == "Organizada pelo Claude.\nAs 2 reuniões anteriores foram organizadas.")

    session.dismiss()
    await record(session, bench)
    await finished(session)

    #expect(session.savedNote == "Organizada pelo Claude.")
  }

  @Test("duas anteriores sem organizar: o painel conta, e o aviso mostra a mais antiga")
  func countsEarlierFailures() async throws {
    let bench = try bench(claude: Self.failing(2))
    defer { bench.cleanUp() }
    let session = bench.makeSession()
    await record(session, bench)
    await finished(session)
    await record(session, bench)
    await finished(session)
    await record(session, bench)
    await finished(session)

    #expect(
      session.savedNote == "Organizada pelo Claude.\n2 reuniões anteriores não foram organizadas.")
    session.dismiss()
    #expect(session.organizationProblem?.sessionID == fixedID)
    session.dismissOrganizationProblem()
    #expect(session.organizationProblem?.sessionID == laterIDs[0])
  }
}
