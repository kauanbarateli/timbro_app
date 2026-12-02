import AppKit
import Foundation

/// Os avisos de energia do Mac. O repouso pausa a gravação (especificação, seção 5).
public protocol PowerEvents: Sendable {
  /// Um valor a cada vez que o Mac vai entrar em repouso. A sequência acaba quando quem a lê
  /// desiste.
  func willSleep() -> AsyncStream<Void>
}

/// O repouso do Mac de verdade, pela central de notificações do `NSWorkspace`.
public struct SystemPowerEvents: PowerEvents {
  public init() {}

  public func willSleep() -> AsyncStream<Void> {
    AsyncStream { continuation in
      let center = NSWorkspace.shared.notificationCenter
      nonisolated(unsafe) let observer = center.addObserver(
        forName: NSWorkspace.willSleepNotification, object: nil, queue: nil
      ) { _ in continuation.yield() }
      continuation.onTermination = { _ in center.removeObserver(observer) }
    }
  }
}
