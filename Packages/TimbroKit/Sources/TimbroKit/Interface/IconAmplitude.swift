import Foundation

/// Do nível RMS da captura à altura das barras e ao tamanho do orbe.
///
/// `Session.levels` traz o RMS de cada faixa, de 0 a 1. A fala fica entre −35 e −20 dBFS, uma faixa
/// estreita no RMS linear, então o ícone usa uma escala em decibéis: o silêncio some e uma fala
/// baixa já se vê.
public enum IconAmplitude {
  /// Abaixo disto o ícone fica em repouso.
  public static let floorDecibels: Float = -50
  /// Daqui para cima o ícone está no máximo.
  public static let ceilingDecibels: Float = -18

  /// O nível de 0 a 1 que o ícone desenha para um RMS linear.
  public static func normalized(rms: Float) -> Float {
    guard rms > 0 else { return 0 }
    let decibels = 20 * log10(rms)
    return min(max((decibels - floorDecibels) / (ceilingDecibels - floorDecibels), 0), 1)
  }

  /// O que ouvir: a voz de quem fala, de qualquer lado da chamada. Devolve o RMS linear da faixa
  /// mais alta; quem o leva à escala do ícone é o medidor (`IconAmplitudeMeter.advance(to:rms:)`).
  public static func level(of levels: TrackLevels) -> Float {
    max(levels.microphone, levels.remote)
  }
}

/// A amplitude que o ícone mostra: o nível de entrada suavizado, com subida rápida e queda lenta, e
/// uma trilha dos últimos níveis, uma posição por barra, para as barras mostrarem o que acabou de
/// passar em vez de oscilar juntas. Sem relógio próprio: quem desenha diz o tempo, e o mesmo
/// roteiro de tempos dá sempre o mesmo resultado.
public struct IconAmplitudeMeter: Equatable, Sendable {
  /// Segundos para o nível subir 63% do caminho até um som mais alto.
  public var attack: Double
  /// Segundos para o nível cair 63% do caminho até o silêncio.
  public var release: Double
  /// Intervalo entre duas entradas da trilha.
  public var trailInterval: Double

  /// O alvo de 0 a 1 que o último quadro pediu, antes de suavizar.
  public private(set) var target: Float = 0
  /// O nível suavizado, de 0 a 1.
  public private(set) var level: Float = 0
  /// Os últimos níveis, do mais novo (posição 0) ao mais velho.
  public private(set) var trail: [Float]

  private var lastTime: Double?
  private var lastPush: Double?

  public init(
    barCount: Int = 6, attack: Double = 0.05, release: Double = 0.28, trailInterval: Double = 0.07
  ) {
    self.attack = attack
    self.release = release
    self.trailInterval = trailInterval
    trail = Array(repeating: 0, count: max(barCount, 1))
  }

  /// Leva o nível até `target` (de 0 a 1) no instante `time`, em segundos.
  public mutating func advance(to time: Double, target: Float) {
    let target = min(max(target, 0), 1)
    self.target = target
    if let lastTime {
      let dt = max(time - lastTime, 0)
      if dt > 0 {
        let constant = target > level ? attack : release
        level += (target - level) * Float(1 - exp(-dt / max(constant, 0.001)))
        // Perto do silêncio o resto some: 1% da escala não se vê, e o ícone volta ao repouso.
        if target == 0, level < 0.01 { level = 0 }
      }
    } else {
      level = target
    }
    lastTime = max(time, lastTime ?? time)

    // A barra 0 acompanha o nível ao vivo; as outras guardam o que ele foi a cada intervalo.
    trail[0] = level
    guard let pushed = lastPush else {
      lastPush = time
      return
    }
    let steps = Int((time - pushed) / trailInterval)
    guard steps > 0 else { return }
    for _ in 0..<min(steps, trail.count - 1) {
      trail.removeLast()
      trail.insert(level, at: 1)
    }
    // Um quadro que demorou mais que a trilha inteira recomeça a contagem de agora.
    lastPush = steps >= trail.count ? time : pushed + Double(steps) * trailInterval
  }

  /// Leva o nível até o som `rms` (o RMS linear da captura) no instante `time`, em segundos.
  public mutating func advance(to time: Double, rms: Float) {
    advance(to: time, target: IconAmplitude.normalized(rms: rms))
  }

  /// Volta ao repouso, sem esperar a queda: o fim da gravação.
  public mutating func reset() {
    target = 0
    level = 0
    trail = Array(repeating: 0, count: trail.count)
    lastTime = nil
    lastPush = nil
  }

  /// O nível que a barra `index` mostra (a barra 0 é a mais nova).
  public func level(atBar index: Int) -> Float {
    trail.indices.contains(index) ? trail[index] : 0
  }
}

/// A amplitude de mentira da prévia na aba Aparência: sílabas de fala com pausas entre frases, sem
/// ler o microfone. Função só do tempo, então a prévia e os quadros de evidência a repetem.
public enum SimulatedAmplitude {
  /// O nível de 0 a 1 no instante `time`, em segundos.
  public static func level(at time: Double) -> Float {
    // Frases de 2,4 s com 0,7 s de silêncio no fim.
    let phrase = 2.4 + 0.7
    let position = time.truncatingRemainder(dividingBy: phrase)
    guard position < 2.4 else { return 0 }
    // Sílabas a cerca de 4,5 por segundo, cada uma com a sua força.
    let syllable = position * 4.5
    let index = Int(syllable)
    let strength = 0.55 + 0.45 * abs(sin(Double(index) * 2.399 + floor(time / phrase) * 1.7))
    let shape = pow(sin(.pi * (syllable - Double(index))), 0.8)
    return Float(min(max(strength * shape, 0), 1))
  }
}
