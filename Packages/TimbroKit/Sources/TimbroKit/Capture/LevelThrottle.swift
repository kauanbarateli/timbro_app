import Foundation

/// Limita a amplitude publicada a `maxRate` valores por segundo (especificação, seção 6: no máximo
/// 30 Hz). O que chega entre uma publicação e outra não se perde: entra na média quadrática do
/// próximo valor, que sai com o RMS de todos os pedaços do intervalo.
struct LevelThrottle: Sendable {
  let minInterval: TimeInterval
  private var lastPublished: TimeInterval?
  private var energy: Double = 0
  private var count = 0

  init(maxRate: Double = 30) {
    minInterval = 1 / maxRate
  }

  /// Soma o nível de um pedaço, no tempo `time` (segundos, qualquer base monotônica). Devolve o
  /// valor a publicar, ou `nil` se ainda não passou o intervalo.
  mutating func add(level: Float, at time: TimeInterval) -> Float? {
    energy += Double(level) * Double(level)
    count += 1
    if let lastPublished, time - lastPublished < minInterval - 1e-9 { return nil }
    let value = Float((energy / Double(count)).squareRoot())
    energy = 0
    count = 0
    lastPublished = time
    return value
  }
}
