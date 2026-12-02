import Foundation
import Testing

@testable import TimbroKit

@Suite("Ícone flutuante: amplitude")
struct IconAmplitudeTests {
  // MARK: Do RMS ao nível do ícone

  @Test("o silêncio fica em repouso, e a fala sobe pela escala em decibéis")
  func normalizesRMSInDecibels() {
    #expect(IconAmplitude.normalized(rms: 0) == 0)
    #expect(IconAmplitude.normalized(rms: 0.001) == 0)  // −60 dB, abaixo do piso
    // −34 dB, a meio caminho entre −50 e −18.
    #expect(abs(IconAmplitude.normalized(rms: 0.0200) - 0.5) < 0.02)
    // −18 dB ou mais: no máximo.
    #expect(IconAmplitude.normalized(rms: 0.126) == 1)
    #expect(IconAmplitude.normalized(rms: 0.9) == 1)
  }

  @Test("uma fala baixa já se vê, e a escala é crescente")
  func quietSpeechIsVisible() {
    let quiet = IconAmplitude.normalized(rms: 0.01)  // −40 dB
    let normal = IconAmplitude.normalized(rms: 0.04)  // −28 dB
    #expect(quiet > 0.25)
    #expect(normal > quiet)
  }

  @Test("o ícone acompanha a faixa mais alta, do microfone ou da reunião")
  func followsTheLouderTrack() {
    let remote = TrackLevels(microphone: 0.002, remote: 0.05)
    let both = TrackLevels(microphone: 0.05, remote: 0.05)
    #expect(IconAmplitude.level(of: remote) == IconAmplitude.level(of: both))
    #expect(IconAmplitude.level(of: TrackLevels()) == 0)
  }

  // MARK: O medidor

  /// Um roteiro de quadros a 30 Hz: `tone` segundos de som, depois `silence` segundos de silêncio.
  private func run(
    _ meter: inout IconAmplitudeMeter, from start: Double, seconds: Double, target: Float
  ) -> Double {
    var time = start
    let end = start + seconds
    while time < end {
      time += 1.0 / 30
      meter.advance(to: time, target: target)
    }
    return time
  }

  @Test("tons e silêncio: o nível sobe nos tons e volta ao repouso no silêncio")
  func risesOnToneAndReturnsToRest() {
    var meter = IconAmplitudeMeter()
    meter.advance(to: 0, target: 0)
    #expect(meter.level == 0)

    var time = run(&meter, from: 0, seconds: 0.5, target: 0.9)
    #expect(meter.level > 0.85)

    time = run(&meter, from: time, seconds: 1.5, target: 0)
    #expect(meter.level == 0)
    #expect(meter.trail.allSatisfy { $0 == 0 || $0 < 0.05 })

    time = run(&meter, from: time, seconds: 0.5, target: 0.9)
    #expect(meter.level > 0.85)
    _ = run(&meter, from: time, seconds: 2, target: 0)
    #expect(meter.level == 0)
  }

  @Test("sobe depressa e cai devagar: um pico curto ainda se vê no quadro seguinte")
  func attackIsFasterThanRelease() {
    var meter = IconAmplitudeMeter()
    meter.advance(to: 0, target: 0)
    meter.advance(to: 0.1, target: 1)
    let afterOneBurst = meter.level
    #expect(afterOneBurst > 0.8)
    meter.advance(to: 0.2, target: 0)
    #expect(meter.level > 0.5)  // ainda não caiu
    #expect(meter.level < afterOneBurst)
  }

  @Test("a trilha leva o que acabou de passar: a barra 0 é a mais nova, a última a mais velha")
  func trailCarriesRecentLevels() {
    var meter = IconAmplitudeMeter(barCount: 6, attack: 0.001, release: 0.001, trailInterval: 0.1)
    meter.advance(to: 0, target: 0)
    // Um nível distinto a cada 0,1 s: 0,2, 0,4, 0,6, 0,8.
    for (index, value) in [Float(0.2), 0.4, 0.6, 0.8].enumerated() {
      meter.advance(to: Double(index + 1) * 0.1 + 0.001, target: value)
    }
    // Entre dois intervalos, a barra 0 segue o nível ao vivo e as outras guardam o passado.
    meter.advance(to: 0.435, target: 0.9)
    #expect(meter.trail.map { ($0 * 10).rounded() / 10 } == [0.9, 0.8, 0.6, 0.4, 0.2, 0])
    #expect(meter.level(atBar: 0) > meter.level(atBar: 1))
    #expect(meter.level(atBar: 5) == 0)
    #expect(meter.level(atBar: 99) == 0)
  }

  @Test("o mesmo roteiro de tempos dá sempre o mesmo resultado")
  func isDeterministic() {
    func play() -> IconAmplitudeMeter {
      var meter = IconAmplitudeMeter()
      for step in 0..<120 {
        let time = Double(step) / 30
        meter.advance(to: time, target: SimulatedAmplitude.level(at: time))
      }
      return meter
    }
    #expect(play() == play())
  }

  @Test("reset volta ao repouso sem esperar a queda")
  func resetClearsEverything() {
    var meter = IconAmplitudeMeter()
    meter.advance(to: 0, target: 1)
    meter.advance(to: 0.2, target: 1)
    meter.reset()
    #expect(meter.level == 0)
    #expect(meter.trail.allSatisfy { $0 == 0 })
  }

  @Test("um quadro que demora mais que a trilha inteira não a deixa torta")
  func longGapDoesNotBreakTheTrail() {
    var meter = IconAmplitudeMeter(trailInterval: 0.1)
    meter.advance(to: 0, target: 0.5)
    meter.advance(to: 30, target: 0.5)  // o app ficou parado
    #expect(meter.trail.count == 6)
    #expect(meter.level > 0.49)
  }

  // MARK: A amplitude de mentira da prévia

  @Test("a prévia simula frases com pausas entre elas, dentro de 0 a 1, sempre igual")
  func simulatedAmplitude() {
    let samples = stride(from: 0.0, to: 12.0, by: 1.0 / 30).map { SimulatedAmplitude.level(at: $0) }
    #expect(samples.allSatisfy { (0...1).contains($0) })
    #expect(samples.max()! > 0.7)
    // O fim de cada frase tem 0,7 s de silêncio.
    #expect(SimulatedAmplitude.level(at: 2.5) == 0)
    #expect(SimulatedAmplitude.level(at: 3.0) == 0)
    // O silêncio é uma fração, não a maior parte.
    let quiet = samples.filter { $0 == 0 }.count
    #expect(quiet < samples.count / 2)
    #expect(SimulatedAmplitude.level(at: 1.234) == SimulatedAmplitude.level(at: 1.234))
  }
}
