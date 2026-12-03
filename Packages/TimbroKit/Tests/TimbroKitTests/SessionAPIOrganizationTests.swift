import Foundation
import Synchronization
import Testing

@testable import TimbroKit

private let key = "sk-ant-api03-TESTE-da-sessao-5f0c2b"

/// A esteira do ticket 24 com a Messages API no lugar do Claude Code (ticket 21).
@MainActor
@Suite("Sessão: organização pela API")
struct SessionAPIOrganizationTests {
  private let store = TestDefaults()
  private var preferences: Preferences { Preferences(defaults: store.defaults) }

  private func bench() throws -> Bench {
    let bench = try Bench(
      transcriber: ScriptedTranscriber(microphone: briefing, remote: meetingSpeech))
    bench.diarizer = ScriptedDiarizer(meetingTurns)
    return bench
  }

  private func organizer(_ server: FakeMessagesAPI, _ vault: any APIKeyVault) -> MeetingOrganizer {
    preferences.organizationProvider = .api
    preferences.apiBaseURL = server.baseURL.absoluteString
    return .chosen(
      preferences: preferences, vault: vault,
      claudeCode: { throw OrganizationFailure.claudeFailed },
      api: { connection in
        AnthropicAPI(
          connection, backoff: .milliseconds(1), configuration: FakeMessagesAPI.configuration)
      })
  }

  private func record(_ session: Session, _ bench: Bench) async {
    await session.start(sourceApp: firefox)
    bench.clock.advance(65)
    await session.stop()
    await waitUntil { session.organization != .organizing }
  }

  /// Tudo o que ficou no disco da sessão e na pasta de destino.
  private func everythingWritten(_ bench: Bench) -> String {
    let files = FileManager.default.enumerator(at: bench.root, includingPropertiesForKeys: nil)
    var result = ""
    while let file = files?.nextObject() as? URL {
      result += (try? String(contentsOf: file, encoding: .isoLatin1)) ?? ""
    }
    return result
  }

  @Test("a reunião salva é organizada pela API, e o .md vira a versão organizada")
  func organizesThroughTheAPI() async throws {
    defer { store.cleanUp() }
    let server = FakeMessagesAPI { received, _ in
      .stream(EchoClaude.answer(received.claudeRequest))
    }
    let bench = try bench()
    defer { bench.cleanUp() }
    bench.organizer = organizer(server, MemoryAPIKeyVault(key))
    let session = bench.makeSession()

    await record(session, bench)

    #expect(session.organization == .organized)
    #expect(try bench.exportedText().contains("\nversao: 2\norganizado: true\n"))
    #expect(server.requests.count == 1)
    #expect(server.requests.first?.headers["x-api-key"] == key)
    #expect(server.requests.first?.input.contains("Bom dia") == true)
    #expect(!everythingWritten(bench).contains(key))
  }

  @Test(
    "com a chave recusada a transcrição fica, o painel diz o motivo e Tentar de novo usa a chave nova"
  )
  func wrongKeyThenRetry() async throws {
    defer { store.cleanUp() }
    let server = FakeMessagesAPI { received, _ in
      received.headers["x-api-key"] == key
        ? .stream(EchoClaude.answer(received.claudeRequest))
        : .error(401, type: "authentication_error", message: "invalid x-api-key")
    }
    let vault = MemoryAPIKeyVault("sk-ant-api03-velha")
    let bench = try bench()
    defer { bench.cleanUp() }
    bench.organizer = organizer(server, vault)
    let session = bench.makeSession()

    await record(session, bench)

    #expect(session.organization == .failed(.api(.unauthorized)))
    #expect(
      session.savedNote == "Não organizei: a chave da API foi recusada. A transcrição está salva.")
    #expect(!(try bench.exportedText()).contains("organizado"))
    #expect(OrganizationRecord.read(in: bench.sessionFolder)?.failure == .api(.unauthorized))
    #expect(!everythingWritten(bench).contains("sk-ant"))

    try vault.save(key)
    session.retryOrganization()
    await waitUntil { session.organization != .organizing }

    #expect(session.organization == .organized)
    #expect(try bench.exportedText().contains("organizado: true"))
    #expect(!everythingWritten(bench).contains("sk-ant"))
  }

  @Test("sem chave nada sai, e o app que reabre ainda diz o motivo")
  func missingKeyAcrossLaunches() async throws {
    defer { store.cleanUp() }
    let server = FakeMessagesAPI(.stream("não deveria ser chamada"))
    let old = try bench()
    defer { old.cleanUp() }
    old.organizer = organizer(server, MemoryAPIKeyVault())
    await record(old.makeSession(), old)
    let fresh = try Bench.reopening(old)
    fresh.organizer = organizer(server, MemoryAPIKeyVault())
    defer { fresh.cleanUp() }

    let session = fresh.makeSession()
    session.resumePendingSessions()

    #expect(session.organizationProblem?.failure == .api(.missingKey))
    #expect(
      session.organizationProblem?.message.contains("falta a chave da API nas Configurações")
        == true)
    session.dismissOrganizationProblem()
    #expect(server.requests.isEmpty)
    #expect(!(try old.exportedText()).contains("organizado"))
  }
}
