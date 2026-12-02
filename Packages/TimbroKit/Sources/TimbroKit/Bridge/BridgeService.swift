import Foundation

/// Liga o servidor do socket ao `Link`: o que chega vira `receive`, e o que o `Link` envia sai
/// pelo socket. Vive na thread principal, como a `Session`.
@MainActor
public final class BridgeService {
  private let server: BridgeServer
  private let link: Link
  private var consumer: Task<Void, Never>?

  public init(server: BridgeServer, link: Link) {
    self.server = server
    self.link = link
  }

  public var socketFilePath: String { server.socketFilePath }

  public func start() throws {
    guard consumer == nil else { return }
    link.send = { [server] outgoing in
      for item in outgoing {
        if let connection = item.to {
          server.send(item.message, to: connection)
        } else {
          server.broadcast(item.message)
        }
      }
    }
    do {
      try server.start()
    } catch {
      link.send = nil
      throw error
    }
    let events = server.events
    consumer = Task { @MainActor [link] in
      for await event in events {
        switch event {
        case .opened:
          break
        case .frame(let connection, let frame):
          link.receive(frame, from: connection)
        case .closed(let connection):
          link.connectionClosed(connection)
        }
      }
    }
  }

  public func stop() {
    server.stop()
    consumer = nil
    link.send = nil
  }
}
