import Foundation

/// A escala que se adapta ao ambiente (ticket 27). Uma escala fixa não serve numa sala barulhenta: o
/// ruído já está no alto dela, e as barras param no máximo. Aqui o piso e o teto saem do que a captura
/// fez nos últimos segundos, o piso na parte quieta (o ruído) e o teto na parte alta (os picos), e o
/// ícone desenha onde o som de agora cai entre os dois. Sem relógio próprio, como o medidor que a usa.
struct IconAmplitudeScale: Equatable, Sendable {
  /// Quanto tempo o ambiente fica na memória. Um ruído novo vira piso em quase este tempo; um mais
  /// baixo, em menos de um segundo.
  static let window = 6.0
  /// Um som guardado a cada tanto, seja qual for o ritmo dos quadros.
  static let interval = 0.1
  /// A parte quieta e a parte alta do que foi guardado: um estalo ou um buraco curtos ficam de fora.
  static let floorRank = 0.1
  static let ceilingRank = 0.95
  /// Quanto acima do piso o som ainda conta como ruído, em dB.
  static let noiseMargin: Float = 1.5
  /// O teto nunca fica mais perto do ruído que isto, em dB: ruído sozinho não enche as barras.
  static let minimumRange: Float = 9

  private struct Sample: Equatable, Sendable {
    var time: Double
    var decibels: Float
  }

  private var samples: [Sample] = []

  /// Ouve o som `rms` (RMS linear) no instante `time`, em segundos, e devolve onde ele cai, de 0 a
  /// 1, entre o ruído e os picos recentes. Abaixo de `IconAmplitude.silenceDecibels`, é 0.
  mutating func level(rms: Float, at time: Double) -> Float {
    samples.removeAll { time - $0.time > Self.window }
    // RMS zero é uma faixa sem dado (a captura parou ou ainda não entregou), não uma sala quieta:
    // não ensina nada à escala.
    guard rms > 0 else { return 0 }
    let silence = IconAmplitude.silenceDecibels
    let decibels = min(max(20 * log10(rms), silence), 0)
    if samples.last.map({ time - $0.time >= Self.interval - 1e-9 }) ?? true {
      samples.append(Sample(time: time, decibels: decibels))
    }
    guard decibels > silence else { return 0 }

    let sorted = samples.map(\.decibels).sorted()
    let last = Double(sorted.count - 1)
    let floor = sorted[Int((last * Self.floorRank).rounded(.down))]
    let ceiling = sorted[Int((last * Self.ceilingRank).rounded(.up))]
    let bottom = floor + Self.noiseMargin
    let top = max(ceiling, bottom + Self.minimumRange)
    return min(max((decibels - bottom) / (top - bottom), 0), 1)
  }
}
