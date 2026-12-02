import Foundation
import Testing

@testable import TimbroKit

private let sessionID = UUID(uuidString: "7F9C2E1A-3B4D-4C5E-9F60-1A2B3C4D5E6F")!
private let sessionIDText = "7f9c2e1a-3b4d-4c5e-9f60-1a2b3c4d5e6f"
private let linkID = "6f1d2c3a-8b4e-4f5a-9c7d-0e1f2a3b4c5d"

/// Um cliente que fala Native Messaging, a própria ponte com pipes no lugar do stdio, contra o
/// servidor e o Vínculo do app: vincula, e o painel muda.
@Suite("Ponte · cliente de Native Messaging contra o app")
@MainActor
struct BridgeServiceTests {
  @Test("o cliente vincula, o painel muda, a pausa e o fim chegam à extensão")
  func clientLinksAndPanelChanges() async throws {
    let sandbox = try SocketSandbox()
    defer { sandbox.cleanUp() }
    let clock = ManualClock()
    let link = Link(clock: clock)
    let service = BridgeService(server: BridgeServer(socketURL: sandbox.socketURL), link: link)
    try service.start()
    defer { service.stop() }

    let pipes = StdioPipes()
    defer { pipes.cleanUp() }
    let running = RunningRelay(
      BridgeRelay(
        socketPath: sandbox.socketPath, input: pipes.relayInput, output: pipes.relayOutput))
    let browser = pipes.reader

    // Sem gravação: o hello recebe idle e o pedido de vínculo é recusado.
    pipes.send(
      #"{"v":1,"type":"hello","browser":"firefox","extensionVersion":"0.1.0"}"#)
    #expect(await browser.nextMessageAsync() == .status(app: .idle, sessionID: nil, linkID: nil))
    pipes.send(
      #"{"v":1,"type":"link.request","linkId":"\#(linkID)","tabId":1,"meetingCode":"abc-defg-hij","observedAt":1}"#
    )
    #expect(await browser.nextMessageAsync() == .linkReject(linkID: linkID, reason: .noSession))
    #expect(link.presence == .none)

    // A gravação começa: o app avisa sem ninguém perguntar.
    link.sessionDidChange(to: .recording(startedAt: clock.now()), sessionID: sessionID)
    #expect(
      await browser.nextMessageAsync()
        == .status(app: .recording, sessionID: sessionIDText, linkID: nil))

    pipes.send(
      #"{"v":1,"type":"link.request","linkId":"\#(linkID)","tabId":1,"meetingCode":"abc-defg-hij","observedAt":1}"#
    )
    #expect(
      await browser.nextMessageAsync()
        == .linkAck(linkID: linkID, sessionID: sessionIDText, collect: true, captionText: true))
    #expect(await eventually { link.presence == .linked(.firefox) })

    link.pause()
    #expect(await browser.nextMessageAsync() == .collect(linkID: linkID, enabled: false))
    #expect(
      await browser.nextMessageAsync()
        == .status(app: .paused, sessionID: sessionIDText, linkID: linkID))
    link.resume()
    #expect(await browser.nextMessageAsync() == .collect(linkID: linkID, enabled: true))
    #expect(
      await browser.nextMessageAsync()
        == .status(app: .recording, sessionID: sessionIDText, linkID: linkID))

    link.sessionDidChange(to: .processing(step: .transcribing, progress: 0), sessionID: sessionID)
    #expect(await browser.nextMessageAsync() == .linkRevoked(linkID: linkID, reason: .sessionEnded))
    #expect(
      await browser.nextMessageAsync()
        == .status(app: .processing, sessionID: sessionIDText, linkID: nil))
    #expect(link.presence == .none)

    pipes.closeBrowserSide()
    #expect(running.waitForExit() == 0)
  }

  @Test("a extensão some e volta: o vínculo é retomado com o mesmo linkId")
  func extensionReconnects() async throws {
    let sandbox = try SocketSandbox()
    defer { sandbox.cleanUp() }
    let clock = ManualClock()
    let link = Link(clock: clock)
    let service = BridgeService(server: BridgeServer(socketURL: sandbox.socketURL), link: link)
    try service.start()
    defer { service.stop() }
    link.sessionDidChange(to: .recording(startedAt: clock.now()), sessionID: sessionID)

    func connect() -> (StdioPipes, RunningRelay) {
      let pipes = StdioPipes()
      let relay = RunningRelay(
        BridgeRelay(
          socketPath: sandbox.socketPath, input: pipes.relayInput, output: pipes.relayOutput))
      return (pipes, relay)
    }

    let (first, firstRelay) = connect()
    first.send(#"{"v":1,"type":"hello","browser":"firefox","extensionVersion":"0.1.0"}"#)
    #expect(await first.reader.nextMessageAsync() != nil)
    first.send(
      #"{"v":1,"type":"link.request","linkId":"\#(linkID)","tabId":1,"meetingCode":"abc-defg-hij","observedAt":1}"#
    )
    #expect(await first.reader.nextMessageAsync() != nil)
    #expect(await eventually { link.presence == .linked(.firefox) })

    // O Firefox mata o host: o painel perde o vínculo.
    first.closeBrowserSide()
    #expect(firstRelay.waitForExit() == 0)
    #expect(await eventually { link.presence == .none })
    first.cleanUp()

    // A extensão abre outro host e repete o pedido com o mesmo linkId.
    let (second, secondRelay) = connect()
    defer { second.cleanUp() }
    second.send(#"{"v":1,"type":"hello","browser":"firefox","extensionVersion":"0.1.0"}"#)
    #expect(
      await second.reader.nextMessageAsync()
        == .status(app: .recording, sessionID: sessionIDText, linkID: linkID))
    second.send(
      #"{"v":1,"type":"link.request","linkId":"\#(linkID)","tabId":1,"meetingCode":"abc-defg-hij","observedAt":2}"#
    )
    #expect(
      await second.reader.nextMessageAsync()
        == .linkAck(linkID: linkID, sessionID: sessionIDText, collect: true, captionText: true))
    #expect(await eventually { link.presence == .linked(.firefox) })
    second.closeBrowserSide()
    _ = secondRelay.waitForExit()
  }

  @Test("parar o serviço fecha o socket e solta o Vínculo")
  func stopReleasesEverything() throws {
    let sandbox = try SocketSandbox()
    defer { sandbox.cleanUp() }
    let link = Link()
    let service = BridgeService(server: BridgeServer(socketURL: sandbox.socketURL), link: link)
    try service.start()
    #expect(FileManager.default.fileExists(atPath: sandbox.socketPath))
    service.stop()
    #expect(!FileManager.default.fileExists(atPath: sandbox.socketPath))
    #expect(link.send == nil)
  }

  @Test("um segundo Timbro não sobe e deixa o Vínculo sem destino")
  func secondInstanceFailsCleanly() throws {
    let sandbox = try SocketSandbox()
    defer { sandbox.cleanUp() }
    let first = BridgeService(server: BridgeServer(socketURL: sandbox.socketURL), link: Link())
    try first.start()
    defer { first.stop() }

    let secondLink = Link()
    let second = BridgeService(server: BridgeServer(socketURL: sandbox.socketURL), link: secondLink)
    #expect(throws: BridgeServer.StartFailure.alreadyRunning) { try second.start() }
    #expect(secondLink.send == nil)
  }
}
