import Foundation
import Synchronization

@testable import TimbroKit

/// Pasta curta para o socket: `sun_path` tem 104 bytes, e o diretório temporário do macOS já
/// ocupa metade.
final class SocketSandbox: Sendable {
  let directory: URL

  init() throws {
    directory = FileManager.default.temporaryDirectory.appending(
      path: "tp-\(UUID().uuidString.prefix(8).lowercased())", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
  }

  var socketURL: URL { directory.appending(path: "ponte.sock", directoryHint: .notDirectory) }
  var socketPath: String { socketURL.path(percentEncoded: false) }

  func cleanUp() { try? FileManager.default.removeItem(at: directory) }
}

/// Lê quadros de um descritor, com prazo. Faz o papel do navegador diante da ponte.
final class FrameReaderFD {
  let descriptor: Int32
  private var decoder = FrameDecoder()
  private var ready: [Data] = []
  private(set) var reachedEnd = false

  init(_ descriptor: Int32) { self.descriptor = descriptor }

  /// O próximo quadro, ou `nil` se o prazo acabar ou a conexão terminar antes.
  func nextFrame(timeout: TimeInterval = 3) -> Data? {
    let deadline = Date().addingTimeInterval(timeout)
    while ready.isEmpty && !reachedEnd {
      let remaining = deadline.timeIntervalSinceNow
      if remaining <= 0 { return nil }
      var poller = pollfd(fd: descriptor, events: Int16(POLLIN), revents: 0)
      let result = poll(&poller, 1, Int32(min(remaining, 0.25) * 1_000))
      if result <= 0 { continue }
      var buffer = [UInt8](repeating: 0, count: 64 * 1024)
      let count = read(descriptor, &buffer, buffer.count)
      if count <= 0 {
        reachedEnd = true
      } else {
        ready += decoder.feed(Data(buffer[0..<count]))
      }
    }
    return ready.isEmpty ? nil : ready.removeFirst()
  }

  func nextMessage(timeout: TimeInterval = 3) -> AppMessage? {
    nextFrame(timeout: timeout).flatMap { try? BridgeCodec.decodeAppMessage($0) }
  }

  /// Como `nextFrame`, sem prender a thread: os testes que rodam na thread principal precisam
  /// deixar o `BridgeService` trabalhar enquanto esperam.
  nonisolated(nonsending) func nextFrameAsync(timeout: TimeInterval = 3) async -> Data? {
    let deadline = Date().addingTimeInterval(timeout)
    while ready.isEmpty && !reachedEnd {
      if deadline.timeIntervalSinceNow <= 0 { return nil }
      var poller = pollfd(fd: descriptor, events: Int16(POLLIN), revents: 0)
      if poll(&poller, 1, 0) > 0 {
        var buffer = [UInt8](repeating: 0, count: 64 * 1024)
        let count = read(descriptor, &buffer, buffer.count)
        if count <= 0 {
          reachedEnd = true
        } else {
          ready += decoder.feed(Data(buffer[0..<count]))
        }
      } else {
        try? await Task.sleep(for: .milliseconds(5))
      }
    }
    return ready.isEmpty ? nil : ready.removeFirst()
  }

  nonisolated(nonsending) func nextMessageAsync(timeout: TimeInterval = 3) async -> AppMessage? {
    await nextFrameAsync(timeout: timeout).flatMap { try? BridgeCodec.decodeAppMessage($0) }
  }

  /// A conexão acabou (e nada sobrou) dentro do prazo?
  func waitForEnd(timeout: TimeInterval = 3) -> Bool {
    while nextFrame(timeout: timeout) != nil {}
    return reachedEnd
  }
}

/// Um par de pipes que faz o papel da entrada e da saída padrão do `timbro-bridge`.
final class StdioPipes {
  private let toRelay: (read: Int32, write: Int32)
  private let fromRelay: (read: Int32, write: Int32)
  let reader: FrameReaderFD

  init() {
    var first: [Int32] = [0, 0]
    var second: [Int32] = [0, 0]
    pipe(&first)
    pipe(&second)
    toRelay = (first[0], first[1])
    fromRelay = (second[0], second[1])
    reader = FrameReaderFD(second[0])
  }

  var relayInput: Int32 { toRelay.read }
  var relayOutput: Int32 { fromRelay.write }

  /// O navegador escreve uma mensagem.
  func send(_ json: String) { sendRaw(Framing.encode(Data(json.utf8))) }
  func sendRaw(_ bytes: Data) { _ = UnixSocket.writeAll(toRelay.write, bytes) }
  func closeBrowserSide() { close(toRelay.write) }

  func cleanUp() {
    close(toRelay.read)
    close(fromRelay.write)
    close(fromRelay.read)
  }
}

/// Roda a ponte numa thread e guarda o código de saída.
final class RunningRelay: Sendable {
  private final class Result: Sendable {
    let status = Mutex<Int32?>(nil)
  }
  private let result = Result()

  init(_ relay: BridgeRelay) {
    Thread.detachNewThread { [result] in
      let status = relay.run()
      result.status.withLock { $0 = status }
    }
  }

  func waitForExit(timeout: TimeInterval = 3) -> Int32? {
    let deadline = Date().addingTimeInterval(timeout)
    while Date() < deadline {
      if let status = result.status.withLock({ $0 }) { return status }
      Thread.sleep(forTimeInterval: 0.01)
    }
    return nil
  }
}

/// Junta os eventos do servidor para o teste olhar com prazo.
final class EventCollector: Sendable {
  private final class Storage: Sendable {
    let events = Mutex<[BridgeServer.Event]>([])
  }
  private let storage = Storage()
  private let task: Task<Void, Never>

  init(_ server: BridgeServer) {
    let stream = server.events
    let storage = storage
    task = Task {
      for await event in stream { storage.events.withLock { $0.append(event) } }
    }
  }

  var all: [BridgeServer.Event] { storage.events.withLock { $0 } }

  func waitFor(timeout: TimeInterval = 3, _ condition: ([BridgeServer.Event]) -> Bool) async -> Bool
  {
    let deadline = Date().addingTimeInterval(timeout)
    while Date() < deadline {
      if condition(all) { return true }
      try? await Task.sleep(for: .milliseconds(10))
    }
    return condition(all)
  }

  /// Os quadros recebidos, em ordem, como texto.
  var frames: [String] {
    all.compactMap {
      if case .frame(_, let data) = $0 { String(decoding: data, as: UTF8.self) } else { nil }
    }
  }

  func cancel() { task.cancel() }
}

/// Espera uma condição na thread principal, com prazo.
@MainActor
func eventually(timeout: TimeInterval = 3, _ condition: () -> Bool) async -> Bool {
  let deadline = Date().addingTimeInterval(timeout)
  while Date() < deadline {
    if condition() { return true }
    try? await Task.sleep(for: .milliseconds(10))
  }
  return condition()
}

extension [BridgeServer.Event] {
  var frameCount: Int {
    filter {
      if case .frame = $0 { true } else { false }
    }.count
  }
}
