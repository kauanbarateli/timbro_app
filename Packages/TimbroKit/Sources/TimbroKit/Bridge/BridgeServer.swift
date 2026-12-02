import Dispatch
import Foundation
import os

/// O socket do app: aceita as conexões do `timbro-bridge` e entrega os quadros, em ordem, por
/// `events` (especificação, 8.1).
///
/// - O arquivo do socket tem permissão `0600`.
/// - Conexão de outro uid, obtido por `getpeereid`, é fechada na hora e nunca vira evento.
/// - Quadro acima de 64 KB fecha a conexão: o enquadramento se perde e o `timbro-bridge` já
///   recusa mensagens grandes antes de chegar aqui.
public final class BridgeServer: @unchecked Sendable {
  public enum Event: Equatable, Sendable {
    case opened(ConnectionID)
    case frame(ConnectionID, Data)
    case closed(ConnectionID)
  }

  public enum StartFailure: Error, Equatable {
    /// O caminho do socket não cabe em `sun_path` (104 bytes no macOS).
    case pathTooLong
    /// Outro Timbro já atende neste socket.
    case alreadyRunning
    case system(String, Int32)
  }

  /// Os eventos de todas as conexões, na ordem em que aconteceram. Termina em `stop()`.
  public let events: AsyncStream<Event>

  private let continuation: AsyncStream<Event>.Continuation
  private let socketPath: String
  private let expectedUID: uid_t
  private let maxFrame: Int
  private let maxConnections = 16
  private let queue = DispatchQueue(label: "com.kauanbarateli.timbro.bridge-server")

  // Tudo o que segue só é tocado na `queue`.
  private struct Connection {
    var descriptor: Int32
    var decoder: FrameDecoder
    var source: any DispatchSourceRead
  }
  private var listener: (descriptor: Int32, source: any DispatchSourceRead)?
  private var connections: [ConnectionID: Connection] = [:]
  private var nextID = 1

  public init(
    socketURL: URL = BridgePaths.socketURL(), expectedUID: uid_t = getuid(),
    maxFrame: Int = Framing.contractMaxPayload
  ) {
    (events, continuation) = AsyncStream.makeStream(of: Event.self)
    socketPath = socketURL.path(percentEncoded: false)
    self.expectedUID = expectedUID
    self.maxFrame = maxFrame
  }

  public var socketFilePath: String { socketPath }

  public func start() throws(StartFailure) {
    let result: Result<Void, StartFailure> = queue.sync {
      guard listener == nil else { return .success(()) }
      do {
        let descriptor = try UnixSocket.listen(path: socketPath)
        UnixSocket.makeNonBlocking(descriptor)
        let source = DispatchSource.makeReadSource(fileDescriptor: descriptor, queue: queue)
        source.setEventHandler { [weak self] in self?.acceptPending() }
        source.setCancelHandler { close(descriptor) }
        listener = (descriptor, source)
        source.resume()
        return .success(())
      } catch let failure as UnixSocket.Failure {
        switch failure {
        case .pathTooLong: return .failure(.pathTooLong)
        case .alreadyRunning: return .failure(.alreadyRunning)
        case .system(let name, let code): return .failure(.system(name, code))
        }
      } catch {
        return .failure(.system("start", 0))
      }
    }
    if case .failure(let failure) = result { throw failure }
  }

  public func stop() {
    queue.sync {
      for id in Array(connections.keys) { drop(id, notify: false) }
      if let listener {
        listener.source.cancel()
        unlink(socketPath)
      }
      listener = nil
    }
    continuation.finish()
  }

  /// Envia a uma conexão. Sem essa conexão, não faz nada.
  public func send(_ message: AppMessage, to connection: ConnectionID) {
    let frame = Framing.encode(BridgeCodec.encode(message))
    queue.async { [self] in write(frame, to: connection) }
  }

  /// Envia a todas as conexões abertas.
  public func broadcast(_ message: AppMessage) {
    let frame = Framing.encode(BridgeCodec.encode(message))
    queue.async { [self] in
      for id in Array(connections.keys) { write(frame, to: id) }
    }
  }

  // MARK: Na fila

  private func acceptPending() {
    guard let listener else { return }
    while true {
      let descriptor = accept(listener.descriptor, nil, nil)
      if descriptor < 0 { return }
      guard UnixSocket.peerUID(of: descriptor) == expectedUID else {
        BridgeLog.server.notice("Conexão de outro usuário recusada")
        close(descriptor)
        continue
      }
      guard connections.count < maxConnections else {
        BridgeLog.server.notice("Conexões demais: recusada")
        close(descriptor)
        continue
      }
      UnixSocket.configure(descriptor)
      UnixSocket.makeNonBlocking(descriptor)

      let id = ConnectionID(nextID)
      nextID += 1
      let source = DispatchSource.makeReadSource(fileDescriptor: descriptor, queue: queue)
      source.setEventHandler { [weak self] in self?.readable(id) }
      source.setCancelHandler { close(descriptor) }
      connections[id] = Connection(
        descriptor: descriptor, decoder: FrameDecoder(maxPayload: maxFrame), source: source)
      source.resume()
      continuation.yield(.opened(id))
    }
  }

  private func readable(_ id: ConnectionID) {
    guard var connection = connections[id] else { return }
    var buffer = [UInt8](repeating: 0, count: 64 * 1024)
    let count = read(connection.descriptor, &buffer, buffer.count)
    if count < 0 {
      if errno == EAGAIN || errno == EINTR { return }
      drop(id)
      return
    }
    if count == 0 {
      drop(id)
      return
    }
    let frames = connection.decoder.feed(Data(buffer[0..<count]))
    connections[id] = connection
    for frame in frames { continuation.yield(.frame(id, frame)) }
    if connection.decoder.failure != nil {
      BridgeLog.server.notice("Quadro acima do limite: conexão fechada")
      drop(id)
    }
  }

  private func write(_ frame: Data, to id: ConnectionID) {
    guard let connection = connections[id] else { return }
    // O socket é não bloqueante, mas as mensagens do app são pequenas: se o buffer do par
    // estiver cheio, ele não está lendo, e a conexão cai.
    if !UnixSocket.writeAll(connection.descriptor, frame) { drop(id) }
  }

  private func drop(_ id: ConnectionID, notify: Bool = true) {
    guard let connection = connections.removeValue(forKey: id) else { return }
    connection.source.cancel()
    if notify { continuation.yield(.closed(id)) }
  }
}

extension BridgeLog {
  static let server = Logger(subsystem: "com.kauanbarateli.timbro", category: "bridge-server")
}
