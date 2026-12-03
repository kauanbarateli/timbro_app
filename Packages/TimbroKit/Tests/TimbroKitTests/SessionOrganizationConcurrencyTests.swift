import Foundation
import Testing

@testable import TimbroKit

/// A sessão com chamadas ao Claude ao mesmo tempo (ticket 30): o que cada uma traz é guardado assim
/// que chega, e a retomada pede só o que faltava. Com partes pequenas, a reunião dos testes vai em
/// uma visão geral e cinco partes.
@MainActor
@Suite("Sessão: organização com chamadas ao mesmo tempo")
struct SessionOrganizationConcurrencyTests {
  nonisolated private static func organizer(_ claude: any ClaudeRunning) -> MeetingOrganizer {
    MeetingOrganizer(
      claude: claude, partCharacters: 150, tuning: { OrganizationTuning(concurrency: 3) })
  }

  private func bench(claude: any ClaudeRunning) throws -> Bench {
    let bench = try Bench(
      transcriber: ScriptedTranscriber(microphone: briefing, remote: meetingSpeech))
    bench.diarizer = ScriptedDiarizer(meetingTurns)
    bench.organizer = Self.organizer(claude)
    return bench
  }

  private func record(_ bench: Bench) async -> Session {
    let session = bench.makeSession()
    await session.start(sourceApp: firefox)
    bench.clock.advance(65)
    await session.stop()
    return session
  }

  private func saved(_ bench: Bench) -> OrganizationProgress? {
    OrganizationRecord.read(in: bench.sessionFolder)?.progress
  }

  private func pending(_ claude: GatedClaude, _ names: Set<String>) async -> Bool {
    await eventually { await Set(claude.pending) == names }
  }

  /// A primeira leva é a visão geral e as partes 1 e 2. Respondidas a visão geral e a parte 1, o
  /// que elas trouxeram já está no disco, e as partes 3 e 4 saem.
  private func answerTwoOfTheFirstThree(_ claude: GatedClaude, _ bench: Bench) async {
    #expect(await pending(claude, ["visão geral", "parte 1", "parte 2"]))
    await claude.release(["visão geral", "parte 1"])
    #expect(await pending(claude, ["parte 2", "parte 3", "parte 4"]))
    await waitUntil { saved(bench)?.parts.count == 1 && saved(bench)?.overviews?.count == 1 }
    #expect(saved(bench)?.parts.count == 1)
    #expect(saved(bench)?.overviews?.count == 1)
  }

  @Test("o limite do plano no meio cancela as outras, e Tentar de novo continua de onde parou")
  func planLimitAndRetry() async throws {
    let claude = GatedClaude()
    let bench = try bench(claude: claude)
    defer { bench.cleanUp() }
    let session = await record(bench)
    await answerTwoOfTheFirstThree(claude, bench)

    await claude.release(["parte 2"], failing: .planLimit)
    await waitUntil { session.organization != .organizing }

    #expect(session.organization == .failed(.planLimit))
    #expect(await claude.cancelled.map(GatedClaude.name).sorted() == ["parte 3", "parte 4"])
    let record = try #require(OrganizationRecord.read(in: bench.sessionFolder))
    #expect(record.stage == .failed)
    #expect(record.diagnosis?.call == .part(2, of: 5))
    #expect(record.progress?.parts.count == 1)

    session.retryOrganization()
    #expect(await pending(claude, ["parte 2", "parte 3", "parte 4"]))
    await claude.release()
    #expect(await pending(claude, ["parte 5"]))
    await claude.release()
    await waitUntil { session.organization != .organizing }

    #expect(session.organization == .organized)
    #expect(await claude.requests.count == 9)
    let text = try bench.exportedText()
    #expect(text.contains("Reunião sintética."))
    #expect(text.contains("Bom dia, vamos começar a reunião."))
    #expect(text.contains("Pronto, é isso. Obrigado!"))
  }

  @Test("o app morto com chamadas em andamento: ao reabrir, só o que faltava é pedido")
  func resumesAfterCrash() async throws {
    let claude = GatedClaude()
    let old = try bench(claude: claude)
    defer { old.cleanUp() }
    let crashed = await record(old)
    await answerTwoOfTheFirstThree(claude, old)
    // A queda: as pastas como estão no disco, com as partes 2, 3 e 4 em andamento.
    let again = EchoClaude()
    let fresh = try Bench.reopening(old)
    fresh.organizer = Self.organizer(again)
    defer { fresh.cleanUp() }
    crashed.cancelOrganizations()

    let session = fresh.makeSession()
    session.resumePendingSessions()
    await waitUntil { (try? old.exportedText().contains("organizado: true")) == true }

    #expect(try old.exportedText().contains("organizado: true"))
    #expect(
      await again.requests.map(GatedClaude.name).sorted()
        == ["parte 2", "parte 3", "parte 4", "parte 5"])
  }

  @Test("a falha que encerra guarda a resposta recusada da chamada que parou")
  func keepsTheRefusedReply() async throws {
    let claude = BusyClaude { request, _ in
      GatedClaude.name(request) == "parte 2"
        ? "## Transcrição\n### Recusada\n<<<FIM>>>" : EchoClaude.answer(request)
    }
    let bench = try bench(claude: claude)
    defer { bench.cleanUp() }

    let session = await record(bench)
    await waitUntil { session.organization != .organizing }

    #expect(session.organization == .failed(.rejected(.missingUtterances)))
    let refused = try String(
      contentsOf: bench.sessionFolder.appending(path: OrganizationRecord.refusedReplyFileName),
      encoding: .utf8)
    #expect(refused.contains("Recusada"))
  }
}
