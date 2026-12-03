import Foundation
import Synchronization
import Testing

@testable import TimbroKit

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
  guidance: "Destaque os prazos.", extraSections: ["Riscos", "Perguntas em aberto"])
private let morning = LocalInstructions(
  guidance: "Fale só de custos.", extraSections: ["Custos"])

/// A costura Configurações → Sessão → Claude: as orientações valem as de quando a gravação começou
/// (especificação, seções 7 e 11.1, ticket 29).
@MainActor
@Suite("Sessão: orientações para o Claude")
struct SessionGuidanceTests {
  private let bench: Bench

  init() throws {
    bench = try Bench()
  }

  private func makeSession(_ claude: any ClaudeRunning, _ live: LiveInstructions) -> Session {
    let source = bench.source
    let folder = bench.destination
    return Session(
      configuration: SessionConfiguration(
        clock: bench.clock, permissions: bench.permissions,
        makeMicrophone: { _ in source },
        stallCheck: bench.stallCheck, diskCheck: bench.disk.check, powerEvents: bench.power,
        transcriber: bench.transcriber, storageRoot: bench.sessionsFolder,
        destination: { folder }, timeZone: sessionTimeZone, instructions: { live.value },
        makeID: { fixedID }, organizer: MeetingOrganizer(claude: claude)))
  }

  private func finished(_ session: Session) async {
    await waitUntil { session.organization != .organizing }
  }

  private func expectEvening(_ instructions: String) {
    #expect(instructions.contains("Destaque os prazos."))
    #expect(instructions.contains("\n## Riscos\n## Perguntas em aberto\n"))
    #expect(!instructions.contains("Fale só de custos."))
    #expect(!instructions.contains("## Custos"))
  }

  @Test("mudar as orientações durante a gravação não muda a organização dela")
  func frozenForTheOrganization() async throws {
    defer { bench.cleanUp() }
    let live = LiveInstructions(evening)
    let claude = ScriptedClaude { request, _ in EchoClaude.answer(request) }
    let session = makeSession(claude, live)

    await session.start()
    live.value = morning
    bench.clock.advance(65)
    await session.stop()
    await finished(session)

    #expect(session.organization == .organized)
    expectEvening(try #require(await claude.requests.first).instructions)
    let text = try bench.exportedText()
    #expect(
      text.contains(
        "## Riscos\n\nNenhum item registrado.\n\n## Perguntas em aberto\n\nNenhum item registrado."
          + "\n\n## Transcrição"))
    #expect(!text.contains("## Custos"))
  }

  @Test("tentar de novo usa as orientações da gravação, não as de agora")
  func retryKeepsTheFrozenGuidance() async throws {
    defer { bench.cleanUp() }
    let live = LiveInstructions(evening)
    let claude = ScriptedClaude { request, count in
      if count == 1 { throw OrganizationFailure.notLoggedIn }
      return EchoClaude.answer(request)
    }
    let session = makeSession(claude, live)

    await session.start()
    bench.clock.advance(65)
    await session.stop()
    await finished(session)
    #expect(session.organization == .failed(.notLoggedIn))
    live.value = morning
    session.retryOrganization()
    await finished(session)

    #expect(session.organization == .organized)
    let requests = await claude.requests
    #expect(requests.count == 2)
    expectEvening(try #require(requests.last).instructions)
  }
}
