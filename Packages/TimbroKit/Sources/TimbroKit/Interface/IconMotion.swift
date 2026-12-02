import CoreGraphics
import Foundation

/// O que o ícone flutuante desenha a cada quadro, como função pura de pose, tempo e amplitude.
/// Sem SwiftUI: o app só traduz estes números em formas, e os testes conferem as poses sem desenhar.
///
/// A regra de **Reduzir Movimento** (especificação, seção 13.1) mora aqui: com ela ligada, cada
/// pose devolve sempre os mesmos números, qualquer que seja o tempo ou o nível de áudio.
public struct IconMotionInput: Equatable, Sendable {
  public var pose: IconPose
  /// Segundos de um relógio qualquer que só anda para a frente. Move o que gira ou pulsa.
  public var time: Double
  /// O nível suavizado do áudio, de 0 a 1.
  public var level: Float
  /// O que o nível foi nos últimos instantes, a barra 0 a mais nova (`IconAmplitudeMeter.trail`).
  public var trail: [Float]
  public var reduceMotion: Bool

  public init(
    pose: IconPose, time: Double = 0, level: Float = 0, trail: [Float] = [],
    reduceMotion: Bool = false
  ) {
    self.pose = pose
    self.time = time
    self.level = level
    self.trail = trail
    self.reduceMotion = reduceMotion
  }

  /// O nível que a barra `index` mostra: o da trilha, ou o geral se a trilha é curta.
  fileprivate func bar(_ index: Int) -> CGFloat {
    CGFloat(trail.indices.contains(index) ? trail[index] : level)
  }
}

/// A altura de cada barra e a opacidade com que todas aparecem.
public struct IconBars: Equatable, Sendable {
  public var heights: [CGFloat]
  public var opacity: Double
}

/// O orbe: tamanho, giro e brilho da fita.
public struct IconOrb: Equatable, Sendable {
  /// 1 é o raio de repouso. Gravando, o orbe cresce com o áudio.
  public var radiusScale: Double
  /// O giro da fita, em radianos.
  public var spin: Double
  /// A força da fita clara, de 0 a 1.
  public var ribbon: Double
  /// A opacidade geral do orbe, de 0 a 1.
  public var opacity: Double
}

public enum IconMotion {
  // MARK: Redondo, Pílula e Quadrado

  /// As seis barras da onda, medidas na prancha 04.
  public static let classicRest: [CGFloat] = [5, 12, 18, 8, 13.5, 5]
  /// As barras no máximo da amplitude.
  public static let classicPeak: [CGFloat] = [10, 20, 28, 18, 24, 10]
  /// Gravando em silêncio, as barras ficam um pouco abaixo do repouso: o ícone mostra que escuta.
  private static let classicQuiet: [CGFloat] = classicRest.map { $0 * 0.7 }

  public static func classicBars(_ input: IconMotionInput) -> IconBars {
    switch input.pose {
    case .idle, .done:
      return IconBars(heights: classicRest, opacity: 1)
    case .failed:
      return IconBars(heights: classicRest, opacity: 0.6)
    case .recording:
      let heights = classicRest.indices.map { index in
        let amount = input.reduceMotion ? 0.5 : input.bar(index)
        return classicQuiet[index] + (classicPeak[index] - classicQuiet[index]) * amount
      }
      return IconBars(heights: heights, opacity: 1)
    case .paused:
      return IconBars(heights: Array(repeating: 4, count: classicRest.count), opacity: 0.5)
    case .processing, .writing:
      guard !input.reduceMotion else { return IconBars(heights: classicRest, opacity: 0.6) }
      // Uma onda que anda da esquerda para a direita, sem amplitude: o ícone trabalha.
      let period = input.pose == .writing ? 0.9 : 1.3
      let heights = classicRest.indices.map { index -> CGFloat in
        CGFloat(5 + 7 * (0.5 + 0.5 * sin(2 * .pi * input.time / period - 0.9 * Double(index))))
      }
      return IconBars(heights: heights, opacity: 0.75)
    }
  }

  // MARK: Timbro

  /// As duas barras do balão, esquerda e direita, no desenho de 100 × 100 da marca.
  public static func timbroBars(_ input: IconMotionInput) -> IconBars {
    switch input.pose {
    case .idle, .done:
      return IconBars(heights: [22, 32], opacity: 1)
    case .failed:
      return IconBars(heights: [22, 32], opacity: 0.6)
    case .recording:
      if input.reduceMotion { return IconBars(heights: [28, 36], opacity: 1) }
      let left = 14 + (42 - 14) * input.bar(1)
      let right = 16 + (52 - 16) * input.bar(0)
      return IconBars(heights: [left, right], opacity: 1)
    case .paused:
      // Dois pontos, como na prancha 10.
      return IconBars(heights: [10, 10], opacity: 0.5)
    case .processing, .writing:
      guard !input.reduceMotion else { return IconBars(heights: [16, 24], opacity: 0.55) }
      let period = input.pose == .writing ? 1.0 : 1.4
      let pulse = 0.5 + 0.5 * sin(2 * .pi * input.time / period)
      return IconBars(heights: [16, 24], opacity: 0.4 + 0.4 * pulse)
    }
  }

  // MARK: Orbe

  public static func orb(_ input: IconMotionInput) -> IconOrb {
    let time = input.time
    let level = Double(input.level)
    switch input.pose {
    case .idle:
      // Parado: o ícone fica à vista o dia todo, e um balanço a 12 quadros por segundo custou 4,5%
      // de um núcleo no build Debug (docs/evidencias/17). Em repouso não há relógio.
      return IconOrb(radiusScale: 1, spin: 0.2, ribbon: 0.65, opacity: 1)
    case .recording:
      if input.reduceMotion {
        return IconOrb(radiusScale: 1.12, spin: 0.35, ribbon: 0.9, opacity: 1)
      }
      return IconOrb(
        radiusScale: 1 + 0.2 * level, spin: sin(time * 1.3) * 0.3 + level * 0.6,
        ribbon: 0.75 + 0.25 * level, opacity: 1)
    case .paused:
      return IconOrb(radiusScale: 1, spin: 0.1, ribbon: 0.5, opacity: 0.8)
    case .processing:
      // Gira sem mudar de tamanho.
      let spin = input.reduceMotion ? 0.9 : time * 2 * .pi / 2.4
      return IconOrb(radiusScale: 1, spin: spin, ribbon: 0.85, opacity: 1)
    case .writing:
      // Pulsa durante a escrita.
      let pulse = input.reduceMotion ? 0 : sin(time * 2 * .pi / 1.1)
      let spin = input.reduceMotion ? 1.6 : time * 2 * .pi / 3.6
      return IconOrb(radiusScale: 1 + 0.05 * pulse, spin: spin, ribbon: 0.85, opacity: 1)
    case .done:
      return IconOrb(radiusScale: 1, spin: 0.5, ribbon: 0.8, opacity: 1)
    case .failed:
      return IconOrb(radiusScale: 1, spin: -0.4, ribbon: 0.45, opacity: 0.7)
    }
  }

  // MARK: Relógio

  /// Quadros por segundo de que o ícone precisa nesta pose, ou `nil` se ela é uma imagem parada.
  /// É o que mantém o ícone de graça fora da gravação: sem movimento, não há relógio.
  public static func frameRate(style: IconStyle, pose: IconPose, reduceMotion: Bool) -> Double? {
    guard !reduceMotion else { return nil }
    switch pose {
    case .recording, .processing, .writing: return 30
    case .idle, .paused, .done, .failed: return nil
    }
  }
}
