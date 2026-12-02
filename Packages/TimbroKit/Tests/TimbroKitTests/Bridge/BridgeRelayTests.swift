import Foundation
import Testing

@testable import TimbroKit

private let hello = #"{"v":1,"type":"hello","browser":"firefox","extensionVersion":"0.1.0"}"#
private let ping = #"{"v":1,"type":"ping"}"#

/// O `timbro-bridge`: repassa entre stdio e socket, e responde `app_closed`, `frame_too_large` e
/// `bad_frame` quando é a ponte que tem de falar.
@Suite("Ponte timbro-bridge")
struct BridgeRelayTests {
  /// O que cada teste precisa: pipes no lugar do stdio, uma pasta de socket e a ponte rodando.
  private final class Harness {
    let sandbox: SocketSandbox
    let pipes = StdioPipes()
    let running: RunningRelay
    /// O app, quando o teste o quer aberto antes de a ponte nascer (então não há `app_closed`).
    let server: BridgeServer
    let events: EventCollector?

    init(appOpen: Bool = false, maxFrame: Int = Framing.contractMaxPayload) throws {
      sandbox = try SocketSandbox()
      server = BridgeServer(socketURL: sandbox.socketURL)
      if appOpen {
        try server.start()
        events = EventCollector(server)
      } else {
        events = nil
      }
      running = RunningRelay(
        BridgeRelay(
          socketPath: sandbox.socketPath, input: pipes.relayInput, output: pipes.relayOutput,
          maxFrame: maxFrame))
    }

    var browser: FrameReaderFD { pipes.reader }

    func finish() {
      pipes.closeBrowserSide()
      _ = running.waitForExit()
      server.stop()
      pipes.cleanUp()
      sandbox.cleanUp()
    }
  }

  @Test("com o app fechado, a ponte avisa app_closed ao abrir e a cada mensagem")
  func appClosed() throws {
    let harness = try Harness()
    defer { harness.finish() }

    #expect(harness.browser.nextMessage() == .bridgeError(.appClosed))
    harness.pipes.send(hello)
    #expect(harness.browser.nextMessage() == .bridgeError(.appClosed))
    harness.pipes.send(ping)
    #expect(harness.browser.nextMessage() == .bridgeError(.appClosed))
  }

  @Test("com o app aberto, repassa nos dois sentidos")
  func relaysBothWays() async throws {
    let harness = try Harness(appOpen: true)
    defer { harness.finish() }
    let events = try #require(harness.events)

    harness.pipes.send(hello)
    #expect(await events.waitFor { $0.frameCount >= 1 })
    #expect(events.frames == [hello])

    harness.server.send(.status(app: .recording, sessionID: nil, linkID: nil), to: 1)
    #expect(
      harness.browser.nextMessage() == .status(app: .recording, sessionID: nil, linkID: nil))
    harness.server.broadcast(.pong)
    #expect(harness.browser.nextMessage() == .pong)
  }

  @Test("com o app já aberto, não há aviso de app_closed")
  func noWarningWhenAppIsOpen() async throws {
    let sandbox = try SocketSandbox()
    defer { sandbox.cleanUp() }
    let server = BridgeServer(socketURL: sandbox.socketURL)
    try server.start()
    defer { server.stop() }
    let events = EventCollector(server)
    let pipes = StdioPipes()
    defer { pipes.cleanUp() }
    let running = RunningRelay(
      BridgeRelay(
        socketPath: sandbox.socketPath, input: pipes.relayInput, output: pipes.relayOutput))

    #expect(await events.waitFor { $0.contains(.opened(1)) })
    #expect(pipes.reader.nextFrame(timeout: 0.3) == nil)
    pipes.closeBrowserSide()
    #expect(running.waitForExit() == 0)
  }

  @Test("o app fecha com a ponte ligada: app_closed; quando volta, a próxima mensagem passa")
  func appRestarts() async throws {
    let harness = try Harness()
    defer { harness.finish() }
    #expect(harness.browser.nextMessage() == .bridgeError(.appClosed))

    let first = BridgeServer(socketURL: harness.sandbox.socketURL)
    try first.start()
    let firstEvents = EventCollector(first)
    harness.pipes.send(hello)
    #expect(await firstEvents.waitFor { $0.count >= 2 })

    first.stop()
    #expect(harness.browser.nextMessage() == .bridgeError(.appClosed))

    let second = BridgeServer(socketURL: harness.sandbox.socketURL)
    try second.start()
    defer { second.stop() }
    let secondEvents = EventCollector(second)
    harness.pipes.send(hello)
    #expect(
      await secondEvents.waitFor {
        $0.frameCount >= 1
      })
    #expect(secondEvents.frames == [hello])
    #expect(harness.browser.nextFrame(timeout: 0.3) == nil, "sem app_closed depois de voltar")
  }

  @Test("mensagem acima de 64 KB: frame_too_large e a ponte encerra")
  func frameTooLargeFromBrowser() throws {
    let harness = try Harness()
    defer { harness.finish() }
    #expect(harness.browser.nextMessage() == .bridgeError(.appClosed))

    var declared = UInt32(Framing.contractMaxPayload + 1)
    harness.pipes.sendRaw(Data(bytes: &declared, count: 4))
    #expect(harness.browser.nextMessage() == .bridgeError(.frameTooLarge))
    #expect(harness.running.waitForExit() == 1)
  }

  @Test("o quadro bom que veio antes do grande ainda segue para o app")
  func goodFrameBeforeTheLargeOne() async throws {
    let harness = try Harness(appOpen: true)
    defer { harness.finish() }
    let events = try #require(harness.events)

    var bytes = Framing.encode(Data(ping.utf8))
    var declared = UInt32(Framing.contractMaxPayload + 1)
    bytes.append(Data(bytes: &declared, count: 4))
    harness.pipes.sendRaw(bytes)
    #expect(harness.browser.nextMessage() == .bridgeError(.frameTooLarge))
    #expect(await events.waitFor { $0.frameCount == 1 })
    #expect(events.frames == [ping])
  }

  @Test("o limite de 64 KB é do corpo: exatamente 64 KB passa")
  func exactlyTheLimitPasses() async throws {
    let harness = try Harness(appOpen: true)
    defer { harness.finish() }
    let events = try #require(harness.events)

    let skeleton = #"{"v":1,"type":"ping","pad":""}"#
    let filler = String(repeating: "x", count: Framing.contractMaxPayload - skeleton.utf8.count)
    harness.pipes.send(#"{"v":1,"type":"ping","pad":"\#(filler)"}"#)
    #expect(await events.waitFor { $0.frameCount >= 1 })
    #expect(events.frames.first?.utf8.count == Framing.contractMaxPayload)
  }

  @Test("corpo que não é um objeto JSON: bad_frame, e a ponte continua")
  func badFrame() async throws {
    let harness = try Harness(appOpen: true)
    defer { harness.finish() }
    let events = try #require(harness.events)

    for body in ["isto não é json", "[1,2,3]", "42", "", #"{"v":1,"type":"ping""#] {
      harness.pipes.send(body)
      #expect(harness.browser.nextMessage() == .bridgeError(.badFrame), "\(body)")
    }
    // O quadro seguinte, válido, passa normalmente, e nenhum dos ruins chegou ao app.
    harness.pipes.send(ping)
    #expect(await events.waitFor { $0.frameCount >= 1 })
    #expect(events.frames == [ping])
  }

  @Test("o app manda um quadro acima de 64 KB: a ponte avisa frame_too_large")
  func oversizedFromApp() throws {
    let sandbox = try SocketSandbox()
    defer { sandbox.cleanUp() }
    let listener = try UnixSocket.listen(path: sandbox.socketPath)
    defer { close(listener) }
    let pipes = StdioPipes()
    defer { pipes.cleanUp() }
    let running = RunningRelay(
      BridgeRelay(
        socketPath: sandbox.socketPath, input: pipes.relayInput, output: pipes.relayOutput))

    let accepted = accept(listener, nil, nil)
    #expect(accepted >= 0)
    defer { close(accepted) }
    var declared = UInt32(Framing.contractMaxPayload + 1)
    _ = UnixSocket.writeAll(accepted, Data(bytes: &declared, count: 4))

    #expect(pipes.reader.nextMessage() == .bridgeError(.frameTooLarge))
    pipes.closeBrowserSide()
    _ = running.waitForExit()
  }

  @Test("o navegador fecha a entrada: a ponte encerra com 0 e solta o socket")
  func exitsWhenBrowserCloses() async throws {
    let harness = try Harness(appOpen: true)
    defer {
      harness.server.stop()
      harness.pipes.cleanUp()
      harness.sandbox.cleanUp()
    }
    let events = try #require(harness.events)
    harness.pipes.send(hello)
    #expect(await events.waitFor { $0.frameCount >= 1 })

    harness.pipes.closeBrowserSide()
    #expect(harness.running.waitForExit() == 0)
    #expect(await events.waitFor { $0.contains(.closed(1)) })
  }
}
