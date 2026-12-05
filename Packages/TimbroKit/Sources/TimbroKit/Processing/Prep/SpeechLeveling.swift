import Foundation

/// O nível de uma faixa, em dBFS, medido em quadros de 20 ms.
public struct LevelStatistics: Equatable, Sendable {
  /// O percentil 10 dos quadros, sem os de silêncio digital: o ruído de fundo do microfone.
  public var noiseFloor: Double?
  /// A média de potência dos quadros de fala: pelo menos 6 dB acima do piso e de −60 dBFS.
  public var speechLevel: Double?
}

/// Mede a faixa em blocos, na ordem, guardando só a potência de cada quadro (uma hora são 180 mil
/// números).
public struct LevelMeter: Sendable {
  public static let frameLength = Int(TrackFormat.sampleRate / 50)
  /// Abaixo disto o quadro é silêncio digital (pausa, fonte caída), não ruído de microfone.
  static let digitalSilence = -96.0

  private var powers: [Double] = []
  private var sum = 0.0
  private var count = 0

  public init() {}

  public mutating func append(_ samples: some Sequence<Float>) {
    for sample in samples {
      sum += Double(sample) * Double(sample)
      count += 1
      if count == Self.frameLength {
        powers.append(sum / Double(count))
        sum = 0
        count = 0
      }
    }
  }

  static func decibels(_ power: Double) -> Double { power > 0 ? 10 * log10(power) : -200 }

  public var statistics: LevelStatistics {
    let audible = powers.filter { Self.decibels($0) > Self.digitalSilence }
    guard !audible.isEmpty else { return LevelStatistics() }
    let floor = Self.decibels(audible.sorted()[audible.count / 10])
    let threshold = max(floor + 6, -60)
    let speech = audible.filter { Self.decibels($0) >= threshold }
    guard !speech.isEmpty else { return LevelStatistics(noiseFloor: floor) }
    return LevelStatistics(
      noiseFloor: floor,
      speechLevel: Self.decibels(speech.reduce(0, +) / Double(speech.count)))
  }
}

/// A regra do ganho (ticket 40): um ganho só por faixa.
public enum SpeechLeveling {
  /// Fala abaixo disto sobe até aqui.
  static let target = -23.0
  static let maximumBoost = 12.0
  /// O ruído de fundo não sobe além disto.
  static let loudestNoise = -50.0
  /// Fala acima disto desce em direção a isto.
  static let loudSpeech = -12.0
  static let maximumCut = 6.0
  /// Um ganho menor que este não vale a cópia.
  static let smallestGain = 0.5

  /// O ganho em dB para a faixa. Zero quando não há fala ou não há o que fazer.
  public static func gain(for statistics: LevelStatistics) -> Double {
    guard let speech = statistics.speechLevel, let floor = statistics.noiseFloor else { return 0 }
    var gain = 0.0
    if speech < target {
      gain = min(target - speech, maximumBoost, max(0, loudestNoise - floor))
    } else if speech > loudSpeech {
      gain = max(loudSpeech - speech, -maximumCut)
    }
    return abs(gain) < smallestGain ? 0 : gain
  }
}
