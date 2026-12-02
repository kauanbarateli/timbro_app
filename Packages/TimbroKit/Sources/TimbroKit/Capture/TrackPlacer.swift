import Foundation

/// Decide onde cada buffer cai na faixa, pelo horário de host do primeiro quadro. É o que mantém
/// as duas faixas na mesma linha do tempo: o segundo N de cada arquivo é o segundo N da gravação
/// (especificação, seção 6, e decisão D6).
///
/// - Buffers contínuos são encadeados sem mexer. O jitter do horário de cada buffer, comum no
///   `AVAudioEngine`, não vira correção: só um desvio que se mantém (média dos últimos buffers
///   acima da tolerância de 20 ms) insere ou descarta amostras.
/// - Um salto de 100 ms ou mais é corrigido na hora. Se a fonte parou de entregar, o salto vira
///   silêncio e **lacuna**.
/// - O que vem antes da origem ou depois do fim é cortado.
///
/// Tipo de valor puro: não toca em arquivo nem em relógio. Quem usa informa o que chegou.
struct TrackPlacer: Sendable {
  enum Op: Equatable, Sendable {
    /// Escrever `frames` quadros de silêncio.
    case silence(frames: Int)
    /// Escrever esses quadros do buffer de entrada.
    case samples(Range<Int>)
  }

  enum EventKind: String, Codable, Equatable, Sendable {
    /// A fonte só começou a entregar depois da origem.
    case leadIn
    /// A fonte parou de entregar por 100 ms ou mais.
    case gap
    /// Desvio sustentado do relógio do dispositivo, corrigido por inserção ou descarte.
    case resync
    /// A fonte parou de entregar antes do fim da gravação.
    case tail
  }

  struct Event: Equatable, Sendable {
    var kind: EventKind
    /// Posição, em quadros da faixa, onde o evento aconteceu.
    var atFrame: Int64
    /// Quadros inseridos (positivo) ou descartados (negativo).
    var frames: Int
  }

  struct Result: Equatable, Sendable {
    var ops: [Op] = []
    var events: [Event] = []
  }

  let sampleRate: Double
  /// Desvio máximo entre o horário de host e a posição contínua antes de corrigir.
  let tolerance: Double
  /// Salto a partir do qual a correção é imediata e conta como lacuna.
  let gapThreshold: Double
  let smoothingWindow: Int
  let minSamplesToCorrect: Int

  private(set) var framesWritten: Int64 = 0
  private(set) var hasStarted = false
  private var history: [Int64] = []
  private var pendingDrop: Int64 = 0

  init(
    sampleRate: Double = TrackFormat.sampleRate, tolerance: Double = 0.020,
    gapThreshold: Double = 0.100, smoothingWindow: Int = 10, minSamplesToCorrect: Int = 4
  ) {
    self.sampleRate = sampleRate
    self.tolerance = tolerance
    self.gapThreshold = gapThreshold
    self.smoothingWindow = smoothingWindow
    self.minSamplesToCorrect = minSamplesToCorrect
  }

  private func frames(_ seconds: Double) -> Int64 { Int64((seconds * sampleRate).rounded()) }

  /// `hostStart` é o horário de host do primeiro quadro, `origin` o do início da gravação e `end`
  /// o do fim, quando já se sabe.
  mutating func place(hostStart: Double, frameCount: Int, origin: Double, end: Double?) -> Result {
    var result = Result()
    guard frameCount > 0 else { return result }

    var lo = 0
    var hi = frameCount
    if hostStart < origin {
      lo = min(frameCount, Int(((origin - hostStart) * sampleRate).rounded(.up)))
    }
    if let end {
      hi = max(lo, min(frameCount, Int(((end - hostStart) * sampleRate).rounded())))
    }
    guard hi > lo else { return result }

    // Descarte pendente de uma correção que não coube no buffer anterior.
    if pendingDrop > 0 {
      let dropped = min(pendingDrop, Int64(hi - lo))
      lo += Int(dropped)
      pendingDrop -= dropped
      guard hi > lo else { return result }
    }

    let firstHost = hostStart + Double(lo) / sampleRate
    let delta = frames(firstHost - origin) - framesWritten
    let toleranceFrames = frames(tolerance)
    let gapFrames = frames(gapThreshold)

    if !hasStarted {
      if delta > toleranceFrames {
        insertSilence(delta, kind: .leadIn, into: &result)
      }
    } else if abs(delta) >= gapFrames {
      history.removeAll()
      if delta > 0 {
        insertSilence(delta, kind: .gap, into: &result)
      } else if !drop(-delta, from: &lo, upTo: hi, into: &result) {
        return result
      }
    } else {
      history.append(delta)
      if history.count > smoothingWindow { history.removeFirst() }
      if history.count >= minSamplesToCorrect {
        let mean = Int64(
          (Double(history.reduce(0, +)) / Double(history.count)).rounded())
        if abs(mean) > toleranceFrames {
          history = history.map { $0 - mean }
          if mean > 0 {
            insertSilence(mean, kind: .resync, into: &result)
          } else if !drop(-mean, from: &lo, upTo: hi, into: &result) {
            return result
          }
        }
      }
    }

    result.ops.append(.samples(lo..<hi))
    framesWritten += Int64(hi - lo)
    hasStarted = true
    return result
  }

  /// Completa a faixa com silêncio até `duration` segundos, para as duas terminarem juntas.
  mutating func finish(duration: Double) -> Result {
    var result = Result()
    let missing = frames(duration) - framesWritten
    guard missing > 0 else { return result }
    result.ops.append(.silence(frames: Int(missing)))
    // Abaixo da tolerância é só o arredondamento do último buffer.
    if missing > frames(tolerance) || !hasStarted {
      result.events.append(
        Event(kind: hasStarted ? .tail : .leadIn, atFrame: framesWritten, frames: Int(missing)))
    }
    framesWritten += missing
    return result
  }

  private mutating func insertSilence(_ count: Int64, kind: EventKind, into result: inout Result) {
    result.ops.append(.silence(frames: Int(count)))
    result.events.append(Event(kind: kind, atFrame: framesWritten, frames: Int(count)))
    framesWritten += count
  }

  /// Descarta `count` quadros do começo do buffer. O que não couber fica para o próximo. Devolve
  /// `false` quando o buffer inteiro foi descartado.
  private mutating func drop(
    _ count: Int64, from lo: inout Int, upTo hi: Int, into result: inout Result
  ) -> Bool {
    result.events.append(Event(kind: .resync, atFrame: framesWritten, frames: -Int(count)))
    let dropped = min(count, Int64(hi - lo))
    lo += Int(dropped)
    pendingDrop += count - dropped
    return lo < hi
  }
}
