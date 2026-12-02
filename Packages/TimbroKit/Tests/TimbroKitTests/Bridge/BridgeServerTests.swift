import Foundation
import Testing

@testable import TimbroKit

/// O socket do app (especificação, 8.1): permissão `0600`, uid conferido por `getpeereid`,
/// quadros em ordem e envio por conexão ou para todas.
@Suite("Servidor da ponte")
struct BridgeServerTests {
  private func pong() -> AppMessage { .pong }

  @Test("o arquivo do socket tem permissão 0600 e some quando o servidor para")
  func socketPermissions() throws {
    let sandbox = try SocketSandbox()
    defer { sandbox.cleanUp() }
    let server = BridgeServer(socketURL: sandbox.socketURL)
    try server.start()

    let attributes = try FileManager.default.attributesOfItem(atPath: sandbox.socketPath)
    #expect((attributes[.posixPermissions] as? Int) == 0o600)

    server.stop()
    #expect(!FileManager.default.fileExists(atPath: sandbox.socketPath))
  }

  @Test("a pasta do socket é criada sem acesso para os outros")
  func directoryIsPrivate() throws {
    let sandbox = try SocketSandbox()
    defer { sandbox.cleanUp() }
    let nested = sandbox.directory.appending(path: "Timbro", directoryHint: .isDirectory)
    let server = BridgeServer(socketURL: nested.appending(path: "ponte.sock"))
    try server.start()
    defer { server.stop() }

    let attributes = try FileManager.default.attributesOfItem(atPath: nested.path)
    #expect((attributes[.posixPermissions] as? Int) == 0o700)
  }

  @Test("conexão de outro uid é recusada na hora e nunca vira evento")
  func foreignUIDIsRefused() async throws {
    let sandbox = try SocketSandbox()
    defer { sandbox.cleanUp() }
    // O cliente do teste tem o nosso uid; o servidor espera outro, como se o cliente fosse alheio.
    let server = BridgeServer(socketURL: sandbox.socketURL, expectedUID: getuid() &+ 1)
    try server.start()
    let events = EventCollector(server)

    let descriptor = try #require(UnixSocket.connect(path: sandbox.socketPath))
    defer { close(descriptor) }
    // Mesmo que o cliente insista, ninguém lê: a conexão foi fechada pelo servidor.
    _ = UnixSocket.writeAll(descriptor, Framing.encode(Data(#"{"v":1,"type":"ping"}"#.utf8)))
    #expect(FrameReaderFD(descriptor).waitForEnd())

    server.stop()
    try? await Task.sleep(for: .milliseconds(50))
    #expect(events.all.isEmpty)
  }

  @Test("o uid do próprio usuário é aceito")
  func ownUIDIsAccepted() async throws {
    let sandbox = try SocketSandbox()
    defer { sandbox.cleanUp() }
    let server = BridgeServer(socketURL: sandbox.socketURL)
    try server.start()
    defer { server.stop() }
    let events = EventCollector(server)

    let descriptor = try #require(UnixSocket.connect(path: sandbox.socketPath))
    defer { close(descriptor) }
    #expect(await events.waitFor { $0.contains(.opened(1)) })
  }

  @Test("os quadros chegam em ordem, e a resposta vai só para quem perguntou")
  func framesInOrderAndReplies() async throws {
    let sandbox = try SocketSandbox()
    defer { sandbox.cleanUp() }
    let server = BridgeServer(socketURL: sandbox.socketURL)
    try server.start()
    defer { server.stop() }
    let events = EventCollector(server)

    let first = try #require(UnixSocket.connect(path: sandbox.socketPath))
    let second = try #require(UnixSocket.connect(path: sandbox.socketPath))
    defer {
      close(first)
      close(second)
    }
    #expect(
      await events.waitFor { $0.count >= 2 }
    )

    for index in 1...5 {
      _ = UnixSocket.writeAll(
        first, Framing.encode(Data(#"{"v":1,"type":"ping","n":\#(index)}"#.utf8)))
    }
    #expect(await events.waitFor { $0.contains { if case .frame = $0 { true } else { false } } })
    #expect(await events.waitFor { $0.count >= 7 })
    #expect(
      events.frames == (1...5).map { #"{"v":1,"type":"ping","n":\#($0)}"# })

    server.send(.pong, to: 1)
    let reader = FrameReaderFD(first)
    #expect(reader.nextMessage() == .pong)
    #expect(FrameReaderFD(second).nextFrame(timeout: 0.3) == nil, "a outra conexão não recebe")
  }

  @Test("o broadcast chega a todas as conexões")
  func broadcastReachesEveryone() async throws {
    let sandbox = try SocketSandbox()
    defer { sandbox.cleanUp() }
    let server = BridgeServer(socketURL: sandbox.socketURL)
    try server.start()
    defer { server.stop() }
    let events = EventCollector(server)

    let first = try #require(UnixSocket.connect(path: sandbox.socketPath))
    let second = try #require(UnixSocket.connect(path: sandbox.socketPath))
    defer {
      close(first)
      close(second)
    }
    #expect(await events.waitFor { $0.count >= 2 })
    server.broadcast(.status(app: .idle, sessionID: nil, linkID: nil))
    #expect(FrameReaderFD(first).nextMessage() == .status(app: .idle, sessionID: nil, linkID: nil))
    #expect(FrameReaderFD(second).nextMessage() == .status(app: .idle, sessionID: nil, linkID: nil))
  }

  @Test("um quadro acima de 64 KB fecha a conexão depois de entregar os bons")
  func oversizedFrameClosesTheConnection() async throws {
    let sandbox = try SocketSandbox()
    defer { sandbox.cleanUp() }
    let server = BridgeServer(socketURL: sandbox.socketURL)
    try server.start()
    defer { server.stop() }
    let events = EventCollector(server)

    let descriptor = try #require(UnixSocket.connect(path: sandbox.socketPath))
    defer { close(descriptor) }
    var bytes = Framing.encode(Data(#"{"v":1,"type":"ping"}"#.utf8))
    var declared = UInt32(Framing.contractMaxPayload + 1)
    bytes.append(Data(bytes: &declared, count: 4))
    _ = UnixSocket.writeAll(descriptor, bytes)

    #expect(FrameReaderFD(descriptor).waitForEnd())
    #expect(await events.waitFor { $0.contains(.closed(1)) })
    #expect(events.frames == [#"{"v":1,"type":"ping"}"#])
  }

  @Test("o fechamento do cliente vira evento")
  func clientCloseIsReported() async throws {
    let sandbox = try SocketSandbox()
    defer { sandbox.cleanUp() }
    let server = BridgeServer(socketURL: sandbox.socketURL)
    try server.start()
    defer { server.stop() }
    let events = EventCollector(server)

    let descriptor = try #require(UnixSocket.connect(path: sandbox.socketPath))
    #expect(await events.waitFor { $0.contains(.opened(1)) })
    close(descriptor)
    #expect(await events.waitFor { $0.contains(.closed(1)) })
  }

  @Test("com outro Timbro atendendo, o segundo servidor não sobe")
  func secondServerIsRefused() throws {
    let sandbox = try SocketSandbox()
    defer { sandbox.cleanUp() }
    let first = BridgeServer(socketURL: sandbox.socketURL)
    try first.start()
    defer { first.stop() }

    let second = BridgeServer(socketURL: sandbox.socketURL)
    #expect(throws: BridgeServer.StartFailure.alreadyRunning) { try second.start() }
    // O socket do primeiro continua inteiro.
    #expect(FileManager.default.fileExists(atPath: sandbox.socketPath))
  }

  @Test("um arquivo de socket sem ninguém atrás (app que caiu) é substituído")
  func staleSocketIsReplaced() throws {
    let sandbox = try SocketSandbox()
    defer { sandbox.cleanUp() }
    // Cria o arquivo de socket e abandona o ouvinte sem apagá-lo, como num crash.
    let abandoned = try UnixSocket.listen(path: sandbox.socketPath)
    close(abandoned)
    #expect(FileManager.default.fileExists(atPath: sandbox.socketPath))

    let server = BridgeServer(socketURL: sandbox.socketURL)
    try server.start()
    defer { server.stop() }
    let client = try #require(UnixSocket.connect(path: sandbox.socketPath))
    close(client)
  }

  @Test("um caminho longo demais é recusado com um erro claro")
  func pathTooLong() {
    let url = URL(filePath: "/tmp/" + String(repeating: "a", count: 120) + "/ponte.sock")
    let server = BridgeServer(socketURL: url)
    #expect(throws: BridgeServer.StartFailure.pathTooLong) { try server.start() }
  }
}
