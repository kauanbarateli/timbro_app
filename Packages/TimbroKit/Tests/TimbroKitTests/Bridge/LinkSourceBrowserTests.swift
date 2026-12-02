import Foundation
import Testing

@testable import TimbroKit

private let sessionID = UUID(uuidString: "7F9C2E1A-3B4D-4C5E-9F60-1A2B3C4D5E6F")!
private let sessionIDText = "7f9c2e1a-3b4d-4c5e-9f60-1a2b3c4d5e6f"

/// `status.sourceBrowser` (P13): de qual navegador a gravação tira o áudio da reunião. É com ele
/// que a extensão decide se vincula a aba sozinha (D8).
@Suite("Vínculo · origem da gravação no status")
@MainActor
struct LinkSourceBrowserTests {
  @MainActor
  private final class Sink {
    var messages: [AppMessage] = []
    /// A origem de cada `status`, na ordem.
    var sources: [BrowserKind?] {
      messages.compactMap {
        if case .status(_, _, _, let source) = $0 { .some(source) } else { nil }
      }
    }
  }

  private let clock = ManualClock()
  private let link: Link
  private let sink = Sink()

  init() {
    link = Link(captionText: true, clock: clock)
    let sink = sink
    link.send = { sink.messages += $0.map(\.message) }
  }

  @Test(
    "o navegador sai da origem escolhida",
    arguments: [
      ("org.mozilla.firefox", BrowserKind.firefox),
      ("org.mozilla.firefoxdeveloperedition", .firefox),
      ("org.mozilla.nightly", .firefox),
      ("com.google.Chrome", .chrome),
      ("com.google.Chrome.canary", .chrome),
      ("org.chromium.Chromium", .chromium),
    ])
  func browserOfSource(bundleID: String, expected: BrowserKind) {
    #expect(SourceApp(bundleID: bundleID, name: "x").bridgeBrowser == expected)
  }

  @Test("outro app, ou um navegador fora do contrato, não é origem de vínculo")
  func otherAppsHaveNoBrowser() {
    #expect(whatsApp.bridgeBrowser == nil)
    #expect(SourceApp(bundleID: "com.apple.Safari", name: "Safari").bridgeBrowser == nil)
  }

  @Test("gravando e pausada o status diz a origem; depois de encerrar, não")
  func sourceFollowsTheRecording() {
    link.sessionDidChange(
      to: .recording(startedAt: clock.now()), sessionID: sessionID, sourceApp: firefox)
    link.sessionDidChange(to: .paused(elapsed: 1), sessionID: sessionID, sourceApp: firefox)
    link.sessionDidChange(
      to: .processing(step: .transcribing, progress: 0), sessionID: sessionID, sourceApp: firefox)
    #expect(sink.sources == [.firefox, .firefox, nil])
  }

  @Test("só com o microfone, o status vai sem origem")
  func microphoneOnly() {
    link.sessionDidChange(to: .recording(startedAt: clock.now()), sessionID: sessionID)
    #expect(
      sink.messages == [
        .status(app: .recording, sessionID: sessionIDText, linkID: nil, sourceBrowser: nil)
      ])
  }

  @Test("a extensão que conecta no meio da gravação recebe a origem na resposta ao hello")
  func helloDuringRecording() {
    link.sessionDidChange(
      to: .recording(startedAt: clock.now()), sessionID: sessionID, sourceApp: firefox)
    sink.messages = []
    link.receive(
      Data(#"{"v":1,"type":"hello","browser":"firefox","extensionVersion":"0.1.0"}"#.utf8), from: 1)
    #expect(sink.sources == [.firefox])
  }

  @Test("uma sessão nova não herda a origem da anterior")
  func nextSessionStartsClean() {
    link.sessionDidChange(
      to: .recording(startedAt: clock.now()), sessionID: sessionID, sourceApp: firefox)
    link.sessionDidChange(to: .ready, sessionID: nil)
    link.sessionDidChange(to: .recording(startedAt: clock.now()), sessionID: sessionID)
    #expect(sink.sources == [.firefox, nil, nil])
  }

  @Test("a Session de verdade conta ao vínculo a origem escolhida")
  func realSessionTellsTheSource() async throws {
    let bench = try Bench(transcriber: ScriptedTranscriber(microphone: briefing, remote: []))
    defer { bench.cleanUp() }
    let session = bench.makeSession()
    session.link = link

    await session.start(sourceApp: firefox)
    #expect(sink.sources == [.firefox])

    bench.clock.advance(65)
    await session.stop()
    #expect(sink.sources.dropFirst().allSatisfy { $0 == nil })
  }
}
