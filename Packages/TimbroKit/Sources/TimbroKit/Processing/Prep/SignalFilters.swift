import Foundation

/// Passa-altas Butterworth de 4ª ordem (ticket 40): dois biquads em série, que tiram o ronco e o
/// zumbido da rede (cerca de −16 dB em 50 Hz e −10 dB em 60 Hz) sem tocar na voz. Processa em
/// blocos, na ordem, com o mesmo resultado de uma vez só.
public struct HighPassFilter: Sendable {
  public static let defaultCutoff = 80.0

  /// Um biquad na forma direta II transposta, em precisão dupla: um polo tão baixo a 16 kHz não
  /// aguenta `Float`.
  private struct Section: Sendable {
    var b0 = 0.0
    var b1 = 0.0
    var b2 = 0.0
    var a1 = 0.0
    var a2 = 0.0
    var z1 = 0.0
    var z2 = 0.0

    /// Os coeficientes do passa-altas do "Audio EQ Cookbook" de Robert Bristow-Johnson.
    init(cutoff: Double, q: Double, sampleRate: Double) {
      let w = 2 * Double.pi * cutoff / sampleRate
      let alpha = sin(w) / (2 * q)
      let cosine = cos(w)
      let a0 = 1 + alpha
      b0 = (1 + cosine) / 2 / a0
      b1 = -(1 + cosine) / a0
      b2 = b0
      a1 = -2 * cosine / a0
      a2 = (1 - alpha) / a0
    }

    mutating func process(_ x: Double) -> Double {
      let y = b0 * x + z1
      z1 = b1 * x - a1 * y + z2
      z2 = b2 * x - a2 * y
      return y
    }
  }

  /// Os Q dos dois estágios de um Butterworth de 4ª ordem.
  private static let qualities = [0.541_196_100_146_197, 1.306_562_964_876_376_6]

  private var first: Section
  private var second: Section
  private var isSettled = false

  public init(cutoff: Double = defaultCutoff, sampleRate: Double = TrackFormat.sampleRate) {
    first = Section(cutoff: cutoff, q: Self.qualities[0], sampleRate: sampleRate)
    second = Section(cutoff: cutoff, q: Self.qualities[1], sampleRate: sampleRate)
  }

  public mutating func process(_ samples: inout [Float]) {
    guard !samples.isEmpty else { return }
    if !isSettled {
      // O filtro começa como se a faixa já estivesse parada na média dos primeiros 20 ms, para um
      // deslocamento contínuo do microfone não virar um estalo no começo.
      let head = samples.prefix(Int(TrackFormat.sampleRate / 50))
      let mean = head.reduce(0.0) { $0 + Double($1) } / Double(head.count)
      first.z2 = first.b2 * mean
      first.z1 = (first.b1 + first.b2) * mean
      isSettled = true
    }
    for index in samples.indices {
      samples[index] = Float(second.process(first.process(Double(samples[index]))))
    }
  }
}

/// Segura o pico num teto (ticket 40): ataque instantâneo e volta suave. Sem olhar à frente, a
/// amostra que passaria do teto sai exatamente nele.
public struct PeakLimiter: Sendable {
  private let ceiling: Double
  private let release: Double
  private var gain = 1.0

  public init(
    ceilingDecibels: Double = -1, releaseSeconds: Double = 0.05,
    sampleRate: Double = TrackFormat.sampleRate
  ) {
    ceiling = pow(10, ceilingDecibels / 20)
    release = exp(-1 / (releaseSeconds * sampleRate))
  }

  public mutating func process(_ samples: inout [Float]) {
    for index in samples.indices {
      let x = Double(samples[index])
      let magnitude = abs(x)
      let needed = magnitude > ceiling ? ceiling / magnitude : 1
      gain = min(needed, 1 - (1 - gain) * release)
      samples[index] = Float(x * gain)
    }
  }
}
