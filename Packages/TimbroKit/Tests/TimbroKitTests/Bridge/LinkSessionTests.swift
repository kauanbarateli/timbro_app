import Foundation
import Testing

@testable import TimbroKit

private let fixedID = UUID(uuidString: "7F9C2E1A-3B4D-4C5E-9F60-1A2B3C4D5E6F")!
private let fixedIDText = "7f9c2e1a-3b4d-4c5e-9f60-1a2b3c4d5e6f"
private let linkID = "6f1d2c3a-8b4e-4f5a-9c7d-0e1f2a3b4c5d"

/// O gancho pequeno da `Session`: o Vínculo acompanha uma sessão de verdade, do **Iniciar** ao
/// arquivo salvo.
@Suite("Vínculo · gancho da Session")
@MainActor
struct LinkSessionTests {
  @MainActor
  private final class Sink {
    var messages: [AppMessage] = []
  }

  @Test("o vínculo nasce com a gravação, é revogado ao encerrar e o status acompanha cada etapa")
  func linkFollowsTheRealSession() async throws {
    let root = FileManager.default.temporaryDirectory.appending(
      path: "timbro-vinculo-\(UUID().uuidString)", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(
      at: root.appending(path: "Documentos"), withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }

    let clock = ManualClock()
    let session = Session(
      configuration: SessionConfiguration(
        clock: clock, permissions: FakePermissions(status: .granted),
        makeMicrophone: { _ in ScriptedSource() },
        transcriber: ScriptedTranscriber(segments: [Segment(start: 1, end: 2, text: "Bom dia.")]),
        storageRoot: root.appending(path: "Sessoes", directoryHint: .isDirectory),
        destination: { root.appending(path: "Documentos", directoryHint: .isDirectory) },
        timeZone: TimeZone(identifier: "America/Sao_Paulo")!, makeID: { fixedID }))
    let link = Link(clock: clock)
    let sink = Sink()
    link.send = { sink.messages += $0.map(\.message) }
    session.link = link

    await session.start()
    #expect(sink.messages == [.status(app: .recording, sessionID: fixedIDText, linkID: nil)])

    link.receive(
      Data(
        #"{"v":1,"type":"link.request","linkId":"\#(linkID)","tabId":1,"meetingCode":"abc-defg-hij","observedAt":1}"#
          .utf8), from: 1)
    #expect(
      sink.messages.last
        == .linkAck(linkID: linkID, sessionID: fixedIDText, collect: true, captionText: true))
    #expect(link.presence == .linked(nil))

    sink.messages = []
    await session.stop()
    #expect(
      sink.messages == [
        .linkRevoked(linkID: linkID, reason: .sessionEnded),
        .status(app: .processing, sessionID: fixedIDText, linkID: nil),
        .status(app: .idle, sessionID: nil, linkID: nil),
      ])
    #expect(link.presence == .none)

    sink.messages = []
    session.dismiss()
    #expect(sink.messages.isEmpty, "idle continua idle: nada a avisar")
  }

  @Test("sem gancho, a sessão funciona como antes")
  func sessionWithoutLink() async throws {
    let root = FileManager.default.temporaryDirectory.appending(
      path: "timbro-vinculo-\(UUID().uuidString)", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(
      at: root.appending(path: "Documentos"), withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let session = Session(
      configuration: SessionConfiguration(
        clock: ManualClock(), permissions: FakePermissions(status: .granted),
        makeMicrophone: { _ in ScriptedSource() },
        transcriber: ScriptedTranscriber(segments: [Segment(start: 1, end: 2, text: "Oi.")]),
        storageRoot: root.appending(path: "Sessoes", directoryHint: .isDirectory),
        destination: { root.appending(path: "Documentos", directoryHint: .isDirectory) },
        makeID: { fixedID }))
    #expect(session.link == nil)
    await session.start()
    await session.stop()
    guard case .saved = session.state else {
      Issue.record("esperava saved, veio \(session.state)")
      return
    }
  }
}
