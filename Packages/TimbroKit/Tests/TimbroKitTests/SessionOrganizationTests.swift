import Foundation
import Synchronization
import Testing

@testable import TimbroKit

private let fileName = "Reunião de 01-12-2026 14h03.md"
private let copyName = "Reunião de 01-12-2026 14h03 (organizado).md"

@MainActor
@Suite("Sessão: organização pelo Claude")
struct SessionOrganizationTests {
  private func bench(claude: (any ClaudeRunning)?) throws -> Bench {
    let bench = try Bench(
      transcriber: ScriptedTranscriber(microphone: briefing, remote: meetingSpeech))
    bench.diarizer = ScriptedDiarizer(meetingTurns)
    bench.claude = claude
    return bench
  }

  @discardableResult
  private func record(_ session: Session, _ bench: Bench) async -> Session {
    await session.start(sourceApp: firefox)
    bench.clock.advance(65)
    await session.stop()
    return session
  }

  private func record(_ bench: Bench) async -> Session {
    await record(bench.makeSession(), bench)
  }

  private func finished(_ session: Session) async {
    await waitUntil { session.organization != .organizing }
  }

  private func requested(_ claude: HeldClaude, _ count: Int = 1) async {
    let deadline = ContinuousClock.now + .seconds(3)
    while await claude.requests.count < count, ContinuousClock.now < deadline {
      try? await Task.sleep(for: .milliseconds(5))
    }
  }

  // MARK: Depois de salvar

  @Test("a reunião salva é organizada sozinha, e o .md vira a versão organizada")
  func organizesAfterSaving() async throws {
    let claude = HeldClaude()
    let bench = try bench(claude: claude)
    defer { bench.cleanUp() }

    let session = await record(bench)

    #expect(session.organization == .organizing)
    #expect(session.savedNote == "Organizando com o Claude…")
    #expect(!(try bench.exportedText()).contains("organizado"))

    await claude.release()
    await finished(session)

    #expect(session.organization == .organized)
    #expect(session.savedNote == "Organizada pelo Claude.")
    guard case .saved(let file, let version, let needsReview) = session.state else {
      Issue.record("a sessão deveria continuar salva")
      return
    }
    #expect(file.lastPathComponent == fileName)
    #expect(version == 2)
    #expect(needsReview)
    #expect(bench.exportedNames() == [fileName])
    let text = try bench.exportedText()
    #expect(text.contains("\nversao: 2\norganizado: true\n"))
    #expect(text.contains("## Resumo"))
    // A transcrição original segue na pasta da sessão enquanto ela existir.
    let document = try String(
      contentsOf: bench.sessionFolder.appending(path: "documento.json"), encoding: .utf8)
    #expect(document.contains("Bom dia, vamos começar a reunião."))
    #expect(OrganizationRecord.read(in: bench.sessionFolder)?.stage == .done)
  }

  @Test("com Organizar com o Claude desligado, nada vai ao Claude")
  func switchedOff() async throws {
    let claude = EchoClaude()
    let bench = try bench(claude: claude)
    bench.organizesWithClaude = false
    defer { bench.cleanUp() }

    let session = await record(bench)

    #expect(session.organization == .off)
    #expect(await claude.requests.isEmpty)
    #expect(!(try bench.exportedText()).contains("organizado"))
    #expect(OrganizationRecord.read(in: bench.sessionFolder) == nil)
  }

  @Test("com a falha, a transcrição fica, o painel diz o motivo e Tentar de novo organiza")
  func failureAndRetry() async throws {
    let claude = ScriptedClaude { request, call in
      if call == 1 { throw OrganizationFailure.planLimit }
      return EchoClaude.answer(request)
    }
    let bench = try bench(claude: claude)
    defer { bench.cleanUp() }
    let session = await record(bench)
    await finished(session)

    #expect(session.organization == .failed(.planLimit))
    #expect(
      session.savedNote
        == "Não organizei: o limite do seu plano do Claude foi atingido. A transcrição está salva.")
    #expect(!(try bench.exportedText()).contains("organizado"))
    #expect(OrganizationRecord.read(in: bench.sessionFolder)?.failure == .planLimit)

    session.retryOrganization()
    await finished(session)

    #expect(session.organization == .organized)
    #expect(try bench.exportedText().contains("organizado: true"))
  }

  @Test("se só a gravação do arquivo falhar, tentar de novo não chama o Claude outra vez")
  func retryAfterExportFailureReusesTheAnswer() async throws {
    let claude = HeldClaude()
    let bench = try bench(claude: claude)
    defer { bench.cleanUp() }
    let session = await record(bench)
    await requested(claude)
    // A pasta de destino some enquanto o Claude trabalha.
    let moved = bench.root.appending(path: "Guardada")
    try FileManager.default.moveItem(at: bench.destination, to: moved)
    await claude.release()
    await finished(session)

    #expect(session.organization == .failed(.exportFailed))

    try FileManager.default.moveItem(at: moved, to: bench.destination)
    session.retryOrganization()
    await finished(session)

    #expect(session.organization == .organized)
    #expect(await claude.requests.count == 1)
    #expect(try bench.exportedText().contains("organizado: true"))
  }

  @Test("um arquivo editado enquanto o Claude trabalha fica, e a organizada sai ao lado")
  func editedFileIsKept() async throws {
    let claude = HeldClaude()
    let bench = try bench(claude: claude)
    defer { bench.cleanUp() }
    let session = await record(bench)
    let edited = try bench.exportedText() + "\nMinha anotação.\n"
    try edited.write(
      to: bench.destination.appending(path: fileName), atomically: true, encoding: .utf8)

    await claude.release()
    await finished(session)

    #expect(bench.exportedNames().sorted() == [copyName, fileName].sorted())
    #expect(try bench.exportedText() == edited)
    guard case .saved(let file, _, _) = session.state else {
      Issue.record("a sessão deveria continuar salva")
      return
    }
    #expect(file.lastPathComponent == copyName)
    #expect(try bench.manifest().exportedFile == copyName)
  }

  // MARK: Revisão

  @Test("salvar a revisão organiza de novo, com os nomes novos")
  func reviewOrganizesAgain() async throws {
    let claude = EchoClaude()
    let bench = try bench(claude: claude)
    defer { bench.cleanUp() }
    let session = await record(bench)
    await finished(session)

    let context = try #require(session.beginReview())
    var draft = context.document
    let index = try #require(draft.speakers.firstIndex { $0.kind != .you })
    draft.speakers[index].confirmedName = "Ana Teste"
    session.saveReview(draft)

    #expect(session.organization == .organizing)
    #expect(!(try bench.exportedText()).contains("organizado"))
    await finished(session)

    let text = try bench.exportedText()
    #expect(text.contains("organizado: true"))
    #expect(text.contains("revisado: true"))
    #expect(text.contains("Ana Teste"))
    #expect(bench.exportedNames() == [fileName])
    let requests = await claude.requests
    #expect(requests.count == 2)
    #expect(requests[1].input.contains("Ana Teste"))
  }

  @Test("revisão salva com a primeira organização em andamento: só a nova é gravada")
  func reviewDuringOrganization() async throws {
    let claude = HeldClaude()
    let bench = try bench(claude: claude)
    defer { bench.cleanUp() }
    let session = await record(bench)
    await requested(claude)

    let context = try #require(session.beginReview())
    var draft = context.document
    let index = try #require(draft.speakers.firstIndex { $0.kind != .you })
    draft.speakers[index].confirmedName = "Ana Teste"
    session.saveReview(draft)
    await requested(claude, 2)
    await claude.release()
    await finished(session)

    #expect(session.organization == .organized)
    #expect(try bench.exportedText().contains("Ana Teste"))
    // Transcrição, revisão e organização da revisão: a primeira organização não escreveu nada.
    #expect(ExportLedger.read(in: bench.sessionFolder).exports.map(\.version) == [1, 2, 3])
  }

  // MARK: Fechar e retenção

  @Test("fechar o painel com o Claude trabalhando não perde a organização, e a pasta sai no fim")
  func dismissWhileOrganizing() async throws {
    let claude = HeldClaude()
    let bench = try bench(claude: claude)
    defer { bench.cleanUp() }
    let session = await record(bench)

    session.dismiss()

    #expect(session.state == .ready)
    #expect(session.organization == .off)
    #expect(session.savedNote == nil)
    #expect(bench.sessionFolders().count == 1)

    await claude.release()
    await waitUntil { bench.sessionFolders().isEmpty }

    #expect(bench.sessionFolders().isEmpty)
    #expect(try bench.exportedText().contains("organizado: true"))
    #expect(session.organizationProblem == nil)
  }

  @Test("com Manter áudio, a pasta fica depois de organizar")
  func dismissWhileOrganizingKeepingAudio() async throws {
    let claude = HeldClaude()
    let bench = try bench(claude: claude)
    bench.keepAudio = true
    defer { bench.cleanUp() }
    let session = await record(bench)
    session.dismiss()

    await claude.release()
    await waitUntil { OrganizationRecord.read(in: bench.sessionFolder) == nil }

    #expect(bench.sessionFolders().count == 1)
    #expect(try bench.manifest().state == "kept")
    #expect(try bench.exportedText().contains("organizado: true"))
  }

  @Test("fechar o painel depois de uma falha guarda a pasta e o aviso, com Tentar de novo")
  func dismissAfterFailure() async throws {
    let claude = ScriptedClaude { request, call in
      if call == 1 { throw OrganizationFailure.notLoggedIn }
      return EchoClaude.answer(request)
    }
    let bench = try bench(claude: claude)
    defer { bench.cleanUp() }
    let session = await record(bench)
    await finished(session)

    session.dismiss()

    #expect(session.state == .ready)
    #expect(session.organizationProblem?.failure == .notLoggedIn)
    #expect(bench.sessionFolders().count == 1)
    #expect(OrganizationRecord.read(in: bench.sessionFolder)?.isClosed == true)

    session.retryOrganization()
    await waitUntil { bench.sessionFolders().isEmpty }

    #expect(session.organizationProblem == nil)
    #expect(try bench.exportedText().contains("organizado: true"))
  }

  @Test("sair da revisão depois de uma falha guarda a pasta e o aviso")
  func leaveReviewAfterFailure() async throws {
    let claude = ScriptedClaude { _, _ in throw OrganizationFailure.planLimit }
    let bench = try bench(claude: claude)
    defer { bench.cleanUp() }
    let session = await record(bench)
    await finished(session)
    _ = try #require(session.beginReview())

    session.leaveReview()

    #expect(session.state == .ready)
    #expect(session.organizationProblem?.failure == .planLimit)
    #expect(bench.sessionFolders().count == 1)

    session.dismissOrganizationProblem()

    #expect(session.organizationProblem == nil)
    #expect(bench.sessionFolders().isEmpty)
  }

  @Test("falha depois de o painel fechado: o aviso aparece, e tentar de novo organiza")
  func failureAfterDismiss() async throws {
    let claude = FailingOnceWhenReleased()
    let bench = try bench(claude: claude)
    defer { bench.cleanUp() }
    let session = await record(bench)
    session.dismiss()

    await claude.release()
    await waitUntil { session.organizationProblem != nil }

    let problem = try #require(session.organizationProblem)
    #expect(problem.failure == .planLimit)
    #expect(
      problem.message
        == "Não organizei “Reunião de 01-12-2026 14h03”: o limite do seu plano do Claude foi atingido. A transcrição está salva."
    )
    #expect(bench.sessionFolders().count == 1)

    session.retryOrganization()
    #expect(session.organizationProblem == nil)
    await waitUntil { bench.sessionFolders().isEmpty }

    #expect(bench.sessionFolders().isEmpty)
    #expect(try bench.exportedText().contains("organizado: true"))
  }

  @Test("Entendi no aviso da falha apaga a pasta e não avisa de novo")
  func acknowledgeProblem() async throws {
    let claude = FailingOnceWhenReleased()
    let bench = try bench(claude: claude)
    defer { bench.cleanUp() }
    let session = await record(bench)
    session.dismiss()
    await claude.release()
    await waitUntil { session.organizationProblem != nil }

    session.dismissOrganizationProblem()

    #expect(session.organizationProblem == nil)
    #expect(bench.sessionFolders().isEmpty)
    #expect(!(try bench.exportedText()).contains("organizado"))
  }

  @Test("a reunião seguinte espera a vez: uma chamada ao Claude de cada vez, e as duas saem")
  func oneAtATime() async throws {
    let claude = HeldClaude()
    let bench = try bench(claude: claude)
    let ids = Mutex([UUID(), UUID()])
    bench.idGenerator = { ids.withLock { $0.removeFirst() } }
    defer { bench.cleanUp() }
    let session = bench.makeSession()
    await record(session, bench)
    session.dismiss()
    await record(session, bench)
    try await Task.sleep(for: .milliseconds(50))

    #expect(await claude.requests.count == 1)
    await claude.release()
    await finished(session)
    await waitUntil { bench.sessionFolders().count == 1 }

    #expect(await claude.requests.count == 2)
    #expect(bench.exportedNames().count == 2)
    for name in bench.exportedNames() {
      #expect(try bench.exportedText(name).contains("organizado: true"))
    }
  }

  // MARK: Fechar e reabrir o app

  @Test("o app caiu com o Claude trabalhando: ao reabrir, organiza de novo sozinho")
  func resumesAfterCrash() async throws {
    let held = HeldClaude()
    let old = try bench(claude: held)
    defer { old.cleanUp() }
    let crashed = await record(old)
    await requested(held)
    let fresh = try Bench.reopening(old)
    fresh.claude = EchoClaude()
    defer { fresh.cleanUp() }
    crashed.cancelOrganizations()

    let session = fresh.makeSession()
    session.resumePendingSessions()
    await waitUntil { (try? old.exportedText().contains("organizado: true")) == true }

    #expect(try old.exportedText().contains("organizado: true"))
    #expect(session.state == .ready)
    // A sessão não tinha sido fechada: a pasta segue até a retenção de 7 dias.
    #expect(fresh.sessionFolders().count == 1)
  }

  @Test("o app caiu depois de a pessoa fechar o painel: ao reabrir, organiza e apaga a pasta")
  func resumesDismissedSessionAfterCrash() async throws {
    let held = HeldClaude()
    let old = try bench(claude: held)
    defer { old.cleanUp() }
    let crashed = await record(old)
    crashed.dismiss()
    await requested(held)
    let fresh = try Bench.reopening(old)
    fresh.claude = EchoClaude()
    defer { fresh.cleanUp() }
    crashed.cancelOrganizations()

    let session = fresh.makeSession()
    session.resumePendingSessions()
    await waitUntil { fresh.sessionFolders().isEmpty }

    #expect(fresh.sessionFolders().isEmpty)
    #expect(try old.exportedText().contains("organizado: true"))
    #expect(session.organizationProblem == nil)
  }

  @Test("o app fechou com uma falha na tela: ao reabrir, avisa sem gastar o plano sozinho")
  func remembersFailureAcrossLaunches() async throws {
    let old = try bench(claude: ScriptedClaude { _, _ in throw OrganizationFailure.planLimit })
    defer { old.cleanUp() }
    await finished(await record(old))
    let fresh = try Bench.reopening(old)
    let claude = EchoClaude()
    fresh.claude = claude
    defer { fresh.cleanUp() }

    let session = fresh.makeSession()
    session.resumePendingSessions()

    #expect(session.organizationProblem?.failure == .planLimit)
    #expect(await claude.requests.isEmpty)
    session.retryOrganization()
    await waitUntil { (try? old.exportedText().contains("organizado: true")) == true }
    #expect(await claude.requests.count == 1)
  }

  @Test("fechar o app não anota falha: a organização fica pendente")
  func quittingLeavesItPending() async throws {
    let claude = HeldClaude()
    let bench = try bench(claude: claude)
    defer { bench.cleanUp() }
    let session = await record(bench)
    await requested(claude)

    session.cancelOrganizations()
    try await Task.sleep(for: .milliseconds(30))

    #expect(OrganizationRecord.read(in: bench.sessionFolder)?.stage == .pending)
    #expect(!(try bench.exportedText()).contains("organizado"))
  }
}

/// Segura a primeira resposta até o teste mandar e então falha; as seguintes ecoam.
actor FailingOnceWhenReleased: ClaudeRunning {
  private var isReleased = false
  private var calls = 0

  func release() { isReleased = true }

  func reply(to request: ClaudeRequest) async throws -> String {
    calls += 1
    if calls == 1 {
      while !isReleased { try await Task.sleep(for: .milliseconds(5)) }
      // O limite do plano não se resolve repetindo: a organização encerra na primeira.
      throw OrganizationFailure.planLimit
    }
    return EchoClaude.answer(request)
  }
}
