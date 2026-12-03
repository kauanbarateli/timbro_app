import Foundation
import Testing

@testable import TimbroKit

/// O que já passou de uma reunião longa fica guardado, e a organização continua de onde parou
/// (ticket 26). Com partes pequenas, a reunião dos testes vai em várias.
@MainActor
@Suite("Sessão: retomar a organização de uma reunião longa")
struct SessionOrganizationResumeTests {
  private static let partCharacters = 150
  /// Uma parte sem nenhuma das falas que pede.
  nonisolated private static let emptyPart = "## Transcrição\n<<<FIM>>>"

  private func bench(claude: any ClaudeRunning) throws -> Bench {
    let bench = try Bench(
      transcriber: ScriptedTranscriber(microphone: briefing, remote: meetingSpeech))
    bench.diarizer = ScriptedDiarizer(meetingTurns)
    bench.organizer = MeetingOrganizer(claude: claude, partCharacters: Self.partCharacters)
    return bench
  }

  /// O app aberto de novo, com outro Claude.
  private func reopened(_ old: Bench, claude: any ClaudeRunning) throws -> Bench {
    let fresh = try Bench.reopening(old)
    fresh.organizer = MeetingOrganizer(claude: claude, partCharacters: Self.partCharacters)
    return fresh
  }

  private func record(_ bench: Bench) async -> Session {
    let session = bench.makeSession()
    await session.start(sourceApp: firefox)
    bench.clock.advance(65)
    await session.stop()
    return session
  }

  private func finished(_ session: Session) async {
    await waitUntil { session.organization != .organizing }
  }

  /// A parte 2 recusada nas três tentativas da primeira vez; o resto ecoa.
  private func failingSecondPart() -> ScriptedClaude {
    ScriptedClaude { request, call in
      (3...5).contains(call) ? Self.emptyPart : EchoClaude.answer(request)
    }
  }

  /// Uma reunião que falhou na parte 2.
  private func failedMeeting() async throws -> Bench {
    let claude = failingSecondPart()
    let bench = try bench(claude: claude)
    await finished(await record(bench))
    #expect(calls(await claude.requests) == Self.failedRun)
    return bench
  }

  private static let failedRun = ["visão geral", "parte 1", "parte 2", "parte 2", "parte 2"]

  private func calls(_ requests: [ClaudeRequest]) -> [String] {
    requests.map { request in
      if request.instructions.contains("## Resumo") { return "visão geral" }
      return "parte \(request.input.firstMatch(of: /Parte (\d+) de/).map { String($0.1) } ?? "?")"
    }
  }

  @Test("Tentar de novo continua da parte que falhou, sem refazer o que passou")
  func retryResumesAtTheFailedPart() async throws {
    let claude = failingSecondPart()
    let bench = try bench(claude: claude)
    defer { bench.cleanUp() }
    let session = await record(bench)
    await finished(session)
    #expect(session.organization == .failed(.rejected(.missingUtterances)))
    #expect(calls(await claude.requests) == Self.failedRun)

    session.retryOrganization()
    await finished(session)

    #expect(session.organization == .organized)
    let retried = calls(await claude.requests).dropFirst(Self.failedRun.count)
    #expect(retried.first == "parte 2")
    #expect(!retried.contains("visão geral"))
    #expect(!retried.contains("parte 1"))
    // O resumo e as falas da parte 1, guardados, estão no arquivo.
    let text = try bench.exportedText()
    #expect(text.contains("Reunião sintética."))
    #expect(text.contains("Bom dia, vamos começar a reunião."))
    #expect(text.contains("Pronto, é isso. Obrigado!"))
    #expect(OrganizationRecord.read(in: bench.sessionFolder)?.progress == nil)
  }

  @Test("o app fechou no meio: ao reabrir, continua da parte que faltava")
  func resumesAfterCrash() async throws {
    let held = HoldingSecondPart()
    let old = try bench(claude: held)
    defer { old.cleanUp() }
    let crashed = await record(old)
    await waitUntil { OrganizationRecord.read(in: old.sessionFolder)?.progress?.parts.count == 1 }
    let claude = EchoClaude()
    let fresh = try reopened(old, claude: claude)
    defer { fresh.cleanUp() }
    crashed.cancelOrganizations()

    let session = fresh.makeSession()
    session.resumePendingSessions()
    await waitUntil { (try? old.exportedText().contains("organizado: true")) == true }

    #expect(try old.exportedText().contains("organizado: true"))
    let resumed = calls(await claude.requests)
    #expect(resumed.first == "parte 2")
    #expect(!resumed.contains("visão geral"))
    #expect(!resumed.contains("parte 1"))
  }

  @Test("falhou e o app foi fechado: Tentar de novo no aviso continua de onde parou")
  func retryFromTheNoticeResumes() async throws {
    let old = try await failedMeeting()
    defer { old.cleanUp() }
    let claude = EchoClaude()
    let fresh = try reopened(old, claude: claude)
    defer { fresh.cleanUp() }
    let session = fresh.makeSession()
    session.resumePendingSessions()
    #expect(session.organizationProblem?.failure == .rejected(.missingUtterances))
    #expect(await claude.requests.isEmpty)

    session.retryOrganization()
    await waitUntil { (try? old.exportedText().contains("organizado: true")) == true }

    #expect(calls(await claude.requests).first == "parte 2")
  }

  @Test(
    "com o texto mudado, só o que mudou é pedido de novo",
    arguments: [
      // Na parte 1: tudo de novo.
      ("Bom dia, vamos começar a reunião.", ["visão geral", "parte 1", "parte 2"]),
      // Na última parte: a visão geral vê a reunião inteira, mas a parte 1 não mudou.
      ("Pronto, é isso. Obrigado!", ["visão geral", "parte 2", "parte 3"]),
    ])
  func changedInputInvalidates(_ sentence: String, expected: [String]) async throws {
    let old = try await failedMeeting()
    defer { old.cleanUp() }
    let claude = EchoClaude()
    let fresh = try reopened(old, claude: claude)
    defer { fresh.cleanUp() }
    let file = fresh.sessionFolder.appending(path: "documento.json")
    let document = try String(contentsOf: file, encoding: .utf8)
    #expect(document.contains(sentence))
    try document.replacingOccurrences(of: sentence, with: "Outra frase.")
      .write(to: file, atomically: true, encoding: .utf8)

    let session = fresh.makeSession()
    session.resumePendingSessions()
    session.retryOrganization()
    await waitUntil { (try? old.exportedText().contains("organizado: true")) == true }

    #expect(Array(calls(await claude.requests).prefix(3)) == expected)
    #expect(try old.exportedText().contains("Outra frase."))
  }

  @Test("um organizacao.json de antes deste ticket continua sendo lido")
  func readsOldRecords() async throws {
    let old = try await failedMeeting()
    defer { old.cleanUp() }
    let claude = EchoClaude()
    let fresh = try reopened(old, claude: claude)
    defer { fresh.cleanUp() }
    try """
    {
      "failure" : {
        "rejected" : {
          "_0" : "malformed"
        }
      },
      "isClosed" : false,
      "schema" : 1,
      "stage" : "failed"
    }
    """.write(
      to: fresh.sessionFolder.appending(path: OrganizationRecord.fileName), atomically: true,
      encoding: .utf8)

    let session = fresh.makeSession()
    session.resumePendingSessions()
    #expect(session.organizationProblem?.failure == .rejected(.malformed))
    session.retryOrganization()
    await waitUntil { (try? old.exportedText().contains("organizado: true")) == true }

    #expect(calls(await claude.requests).first == "visão geral")
  }
}

/// Ecoa a visão geral e a parte 1, e segura a parte 2 até ser cancelado.
actor HoldingSecondPart: ClaudeRunning {
  func reply(to request: ClaudeRequest) async throws -> String {
    while request.input.contains("Parte 2 de") { try await Task.sleep(for: .milliseconds(5)) }
    return EchoClaude.answer(request)
  }
}
