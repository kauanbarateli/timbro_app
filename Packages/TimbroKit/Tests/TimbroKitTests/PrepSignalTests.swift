import Foundation
import Testing

@testable import TimbroKit

/// O passa-altas, o nivelamento e o limitador do preparo (ticket 40), com sinais sintéticos.
@Suite("Preparo da faixa: filtro, nível e limitador")
struct PrepSignalTests {
  static let rate = 16_000.0

  static func sine(_ frequency: Double, level: Double, seconds: Double = 1) -> [Float] {
    let amplitude = pow(10, level / 20) * 2.0.squareRoot()
    return (0..<Int(seconds * rate)).map {
      Float(amplitude * sin(2 * .pi * frequency * Double($0) / rate))
    }
  }

  /// Ruído branco reproduzível, com RMS em dBFS.
  static func noise(level: Double, seconds: Double, seed: UInt64 = 7) -> [Float] {
    var state = seed
    var raw: [Double] = (0..<Int(seconds * rate)).map { _ in
      state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
      return Double(state >> 11) / Double(1 << 53) * 2 - 1
    }
    let rms = (raw.reduce(0) { $0 + $1 * $1 } / Double(raw.count)).squareRoot()
    raw = raw.map { $0 / rms * pow(10, level / 20) }
    return raw.map { Float($0) }
  }

  static func level(_ samples: some Collection<Float>) -> Double {
    let power = samples.reduce(0.0) { $0 + Double($1) * Double($1) } / Double(max(1, samples.count))
    return power > 0 ? 10 * log10(power) : -200
  }

  /// O ganho do passa-altas numa senoide, medido depois do transitório.
  static func response(_ frequency: Double) -> Double {
    var filter = HighPassFilter()
    var samples = sine(frequency, level: -20, seconds: 2)
    let before = level(samples[16_000...])
    filter.process(&samples)
    return level(samples[16_000...]) - before
  }

  @Test("o passa-altas corta 50 e 60 Hz e deixa a voz")
  func highPassResponse() {
    #expect(abs(Self.response(50) - -16.4) < 1)
    #expect(abs(Self.response(60) - -10.4) < 1)
    #expect(abs(Self.response(80) - -3) < 0.5)
    #expect(abs(Self.response(200)) < 0.2)
    #expect(abs(Self.response(1_000)) < 0.05)
    #expect(abs(Self.response(6_000)) < 0.05)
  }

  @Test("o passa-altas assenta num deslocamento contínuo sem estalo")
  func highPassSettles() {
    var filter = HighPassFilter()
    var samples = [Float](repeating: 0.25, count: 16_000)
    filter.process(&samples)
    #expect(samples.map(abs).max()! < 0.001)
  }

  @Test("em blocos, o passa-altas dá o mesmo que de uma vez")
  func highPassStreams() {
    let input = Self.noise(level: -20, seconds: 1)
    var whole = input
    var one = HighPassFilter()
    one.process(&whole)
    var blocks = HighPassFilter()
    var joined: [Float] = []
    for start in stride(from: 0, to: input.count, by: 1_234) {
      var block = Array(input[start..<min(input.count, start + 1_234)])
      blocks.process(&block)
      joined += block
    }
    #expect(joined == whole)
  }

  /// Uma faixa com fala (senoide) no nível pedido em metade do tempo e ruído de fundo no resto.
  static func speech(_ speechLevel: Double, floor: Double) -> LevelMeter {
    var meter = LevelMeter()
    var samples: [Float] = []
    for second in 0..<10 {
      samples +=
        second % 2 == 0
        ? sine(300, level: speechLevel) : noise(level: floor, seconds: 1, seed: UInt64(second + 1))
    }
    meter.append(samples)
    return meter
  }

  @Test(
    "o ganho segue a fala, o limite e o piso de ruído",
    arguments: [
      // Fala baixa sobe até −23 dBFS.
      (speech: -30.0, floor: -70.0, gain: 7.0),
      // No máximo +12 dB.
      (speech: -40.0, floor: -70.0, gain: 12.0),
      // O ruído não passa de −50 dBFS.
      (speech: -35.0, floor: -55.0, gain: 5.0),
      (speech: -35.0, floor: -45.0, gain: 0.0),
      // Ganho de menos de 0,5 dB não se aplica.
      (speech: -23.3, floor: -70.0, gain: 0.0),
      // Entre −23 e −12 nada muda.
      (speech: -18.0, floor: -70.0, gain: 0.0),
      // Fala alta desce em direção a −12, no máximo 6 dB.
      (speech: -8.0, floor: -70.0, gain: -4.0),
      (speech: -3.5, floor: -70.0, gain: -6.0),
    ])
  func gain(speech: Double, floor: Double, gain: Double) {
    let measured = Self.speech(speech, floor: floor)
    #expect(abs(SpeechLeveling.gain(for: measured.statistics) - gain) < 0.3)
  }

  @Test("sem fala, ou só com silêncio digital, não há ganho")
  func gainWithoutSpeech() {
    var silent = LevelMeter()
    silent.append([Float](repeating: 0, count: 32_000))
    #expect(SpeechLeveling.gain(for: silent.statistics) == 0)
    var quiet = LevelMeter()
    quiet.append(Self.noise(level: -70, seconds: 4))
    #expect(SpeechLeveling.gain(for: quiet.statistics) == 0)
  }

  @Test("o silêncio digital das pausas não vira o piso de ruído")
  func floorIgnoresDigitalSilence() {
    var meter = LevelMeter()
    meter.append([Float](repeating: 0, count: 16_000 * 8))
    meter.append(Self.noise(level: -48, seconds: 4))
    meter.append(Self.sine(300, level: -30, seconds: 4))
    #expect(abs(meter.statistics.noiseFloor! - -48) < 1)
    #expect(SpeechLeveling.gain(for: meter.statistics) == 0)
  }

  @Test("o limitador segura o pico em −1 dBFS e solta depois")
  func limiter() {
    var limiter = PeakLimiter()
    var samples = Self.sine(300, level: -20, seconds: 0.2)
    samples += Self.sine(300, level: 3, seconds: 0.2)
    samples += Self.sine(300, level: -20, seconds: 1)
    let original = samples
    limiter.process(&samples)
    let ceiling = Float(pow(10, -1.0 / 20))
    #expect(samples.map(abs).max()! <= ceiling + 1e-6)
    // Antes do pico, nada muda.
    #expect(samples[0..<3_200] == original[0..<3_200])
    // Meio segundo depois do pico, o ganho já voltou.
    #expect(abs(Self.level(samples[16_000..<20_000]) - -20) < 0.1)
  }
}
