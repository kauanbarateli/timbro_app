import Foundation
import Synchronization

/// O nível de cada faixa, de 0 a 1 (RMS). Publicado pela `Session` à parte do estado, a no máximo
/// 30 Hz, para o painel e os ícones animarem sem redesenhar a interface inteira.
public struct TrackLevels: Equatable, Sendable {
  public var microphone: Float
  public var remote: Float

  public init(microphone: Float = 0, remote: Float = 0) {
    self.microphone = microphone
    self.remote = remote
  }
}

/// Um valor de nível de uma faixa, a caminho da `Session`.
struct LevelSample: Sendable {
  var role: TrackRole
  var value: Float
}

/// Leva o nível de cada pedaço gravado à `Session`, limitado a 30 Hz por faixa. Chamado na fila do
/// gravador.
final class LevelPublisher: Sendable {
  private let role: TrackRole
  private let clock: any SessionClock
  private let continuation: AsyncStream<LevelSample>.Continuation
  private let throttle = Mutex(LevelThrottle())

  init(
    role: TrackRole, clock: any SessionClock, continuation: AsyncStream<LevelSample>.Continuation
  ) {
    self.role = role
    self.clock = clock
    self.continuation = continuation
  }

  func publish(_ level: Float) {
    let now = clock.hostTime()
    guard let value = throttle.withLock({ $0.add(level: level, at: now) }) else { return }
    continuation.yield(LevelSample(role: role, value: value))
  }
}
