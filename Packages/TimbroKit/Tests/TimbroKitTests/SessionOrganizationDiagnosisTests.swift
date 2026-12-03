import Foundation
import Testing

@testable import TimbroKit

private let refusedFile = "resposta-recusada.txt"

/// Quando a organização falha, a pasta da sessão diz onde, sem texto da reunião, e guarda a
/// última resposta recusada (ticket 26).
@MainActor
@Suite("Sessão: diagnóstico da organização")
struct SessionOrganizationDiagnosisTests {
  private func bench(claude: any ClaudeRunning, partCharacters: Int = 150) throws -> Bench {
    let bench = try Bench(
      transcriber: ScriptedTranscriber(microphone: briefing, remote: meetingSpeech))
    bench.diarizer = ScriptedDiarizer(meetingTurns)
    bench.organizer = MeetingOrganizer(claude: claude, partCharacters: partCharacters)
    return bench
  }

  private func record(_ bench: Bench) async -> Session {
    let session = bench.makeSession()
    await session.start(sourceApp: firefox)
    bench.clock.advance(65)
    await session.stop()
    await waitUntil { session.organization != .organizing }
    return session
  }

  private func refusedReply(_ bench: Bench) -> String? {
    try? String(contentsOf: bench.sessionFolder.appending(path: refusedFile), encoding: .utf8)
  }

  /// A linha 3 traz uma fala que não existe.
  nonisolated private static func inventedSpeech(_ attempt: Int) -> String {
    "## Transcrição\n### A\n[99] fala inventada \(attempt)\n<<<FIM>>>"
  }

  @Test("três recusas: a pasta diz a chamada, a recusa, as tentativas e a linha, sem texto")
  func recordsWhereItFailed() async throws {
    let claude = ScriptedClaude { request, call in
      request.input.contains("Parte 2 de") ? Self.inventedSpeech(call) : EchoClaude.answer(request)
    }
    let bench = try bench(claude: claude)
    defer { bench.cleanUp() }

    let session = await record(bench)

    #expect(session.organization == .failed(.rejected(.missingUtterances)))
    #expect(
      session.savedNote
        == "Não organizei: a resposta do Claude veio incompleta. A transcrição está salva.")
    let record = try #require(OrganizationRecord.read(in: bench.sessionFolder))
    #expect(record.stage == .failed)
    #expect(record.failure == .rejected(.missingUtterances))
    let parts = await claude.requests.compactMap {
      $0.input.firstMatch(of: /Parte 2 de (\d+)/).flatMap { Int($0.1) }
    }.first
    #expect(
      record.diagnosis
        == OrganizationDiagnosis(
          call: .part(2, of: try #require(parts)), attempts: 3, rejection: .missingUtterances,
          line: 3))
    let diagnosis = String(
      decoding: try JSONEncoder().encode(record.diagnosis), as: UTF8.self)
    #expect(!diagnosis.contains("inventada"))
    // A última das três respostas recusadas, como veio: as chamadas 3, 4 e 5.
    #expect(refusedReply(bench) == Self.inventedSpeech(5))
  }

  @Test("recusada uma vez e depois aceita: organiza, e a resposta recusada fica para consulta")
  func keepsRecoveredRefusal() async throws {
    let claude = ScriptedClaude { request, call in
      call == 3 ? Self.inventedSpeech(call) : EchoClaude.answer(request)
    }
    let bench = try bench(claude: claude)
    defer { bench.cleanUp() }

    let session = await record(bench)

    #expect(session.organization == .organized)
    #expect(try bench.exportedText().contains("organizado: true"))
    #expect(refusedReply(bench) == Self.inventedSpeech(3))
    let record = try #require(OrganizationRecord.read(in: bench.sessionFolder))
    #expect(record.stage == .done)
    #expect(record.diagnosis == nil)
    // Some com a pasta, sem Manter áudio.
    session.dismiss()
    #expect(bench.sessionFolders().isEmpty)
  }

  @Test("falha que não é recusa também diz em que chamada parou, sem resposta guardada")
  func recordsOtherFailures() async throws {
    let claude = ScriptedClaude { request, call in
      if call == 1 { throw OrganizationFailure.planLimit }
      return EchoClaude.answer(request)
    }
    let bench = try bench(claude: claude)
    defer { bench.cleanUp() }

    _ = await record(bench)

    let record = try #require(OrganizationRecord.read(in: bench.sessionFolder))
    #expect(record.failure == .planLimit)
    #expect(record.diagnosis == OrganizationDiagnosis(call: .overview, attempts: 1))
    #expect(refusedReply(bench) == nil)
  }

  @Test("numa reunião curta, a chamada é a reunião inteira; a nova tentativa limpa o diagnóstico")
  func recordsWholeMeetingCall() async throws {
    let claude = HeldAfterRefusals()
    let bench = try bench(claude: claude, partCharacters: 24_000)
    defer { bench.cleanUp() }
    let session = await record(bench)
    #expect(
      OrganizationRecord.read(in: bench.sessionFolder)?.diagnosis
        == OrganizationDiagnosis(call: .whole, attempts: 3, rejection: .truncated))

    session.retryOrganization()

    let record = try #require(OrganizationRecord.read(in: bench.sessionFolder))
    #expect(record.stage == .pending)
    #expect(record.diagnosis == nil)
    session.cancelOrganizations()
  }

  @Test("recusa recuperada e depois só o arquivo falha: o diagnóstico não aponta uma chamada")
  func exportFailureDoesNotBlameACall() async throws {
    let claude = HeldAfterOneRefusal()
    let bench = try bench(claude: claude, partCharacters: 24_000)
    defer { bench.cleanUp() }
    let session = bench.makeSession()
    await session.start(sourceApp: firefox)
    bench.clock.advance(65)
    await session.stop()
    await claude.waitUntilHeld()
    // A pasta de destino some enquanto o Claude refaz a chamada.
    try FileManager.default.moveItem(
      at: bench.destination, to: bench.root.appending(path: "Guardada"))
    await claude.release()
    await waitUntil { session.organization != .organizing }

    #expect(session.organization == .failed(.exportFailed))
    #expect(OrganizationRecord.read(in: bench.sessionFolder)?.diagnosis == nil)
  }

  @Test("o nome de cada chamada, como vai ao log, não diz nada da reunião")
  func callNames() {
    #expect(OrganizationCall.whole.logName == "reunião inteira")
    #expect(OrganizationCall.overview.logName == "visão geral")
    #expect(OrganizationCall.part(3, of: 4).logName == "parte 3 de 4")
  }
}

/// Três respostas cortadas, e daí em diante segura a resposta até ser cancelado.
actor HeldAfterRefusals: ClaudeRunning {
  private var calls = 0

  func reply(to request: ClaudeRequest) async throws -> String {
    calls += 1
    if calls <= 3 { return "## Resumo\ncortada" }
    while true { try await Task.sleep(for: .milliseconds(5)) }
  }
}

/// Uma resposta cortada, e a repetição fica segura até `release`.
actor HeldAfterOneRefusal: ClaudeRunning {
  private var calls = 0
  private var released = false

  func reply(to request: ClaudeRequest) async throws -> String {
    calls += 1
    if calls == 1 { return "## Resumo\ncortada" }
    while !released { try await Task.sleep(for: .milliseconds(5)) }
    return EchoClaude.answer(request)
  }

  func waitUntilHeld() async {
    while calls < 2 { try? await Task.sleep(for: .milliseconds(5)) }
  }

  func release() { released = true }
}
