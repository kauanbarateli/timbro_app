import CoreGraphics
import Foundation
import Testing

@testable import TimbroKit

@Suite("Ícone flutuante: amplitude")
struct IconAmplitudeTests {
  // MARK: O que o ícone ouve

  @Test("o ícone acompanha a faixa mais alta, do microfone ou da reunião")
  func followsTheLouderTrack() {
    #expect(IconAmplitude.level(of: TrackLevels(microphone: 0.002, remote: 0.05)) == 0.05)
    #expect(IconAmplitude.level(of: TrackLevels(microphone: 0.07, remote: 0.05)) == 0.07)
    #expect(IconAmplitude.level(of: TrackLevels()) == 0)
  }

  // MARK: A escala que se adapta ao ambiente (ticket 27)

  /// O RMS linear de um nível em dBFS.
  private func linear(_ decibels: Float) -> Float { pow(10, decibels / 20) }

  /// Uma sala de mentira como a `SyntheticNoisyRoom`, com outro ruído e outra fala.
  private func room(noise: Float, speech: Float) -> (Double) -> Float {
    let floor = linear(noise)
    let loudest = linear(speech)
    return { time in
      let syllable = SimulatedAmplitude.level(at: time)
      return (floor * floor + (loudest * loudest - floor * floor) * syllable * syllable)
        .squareRoot()
    }
  }

  private typealias Frame = (time: Double, level: Float, trail: [Float])

  /// Alimenta o medidor a 30 quadros por segundo com o RMS de `sound`, de `start` a `end`.
  @discardableResult
  private func play(
    _ meter: inout IconAmplitudeMeter, from start: Double, to end: Double,
    _ sound: (Double) -> Float
  ) -> [Frame] {
    var frames: [Frame] = []
    for step in Int((start * 30).rounded())..<Int((end * 30).rounded()) {
      let time = Double(step) / 30
      meter.advance(to: time, rms: sound(time))
      frames.append((time, meter.level, meter.trail))
    }
    return frames
  }

  /// Quanto da amplitude inteira de um formato o ícone percorre nestes quadros: 1 é de um extremo ao
  /// outro, 0 é parado. Das barras, vale a que menos se mexe.
  private func swing(of style: IconStyle, over frames: [Frame]) -> Double {
    func drawn(_ input: IconMotionInput) -> [Double] {
      switch style {
      case .round, .pill, .square: IconMotion.classicBars(input).heights.map { Double($0) }
      case .timbro: IconMotion.timbroBars(input).heights.map { Double($0) }
      case .orb: [IconMotion.orb(input).radiusScale]
      }
    }
    func still(_ level: Float) -> [Double] {
      drawn(
        IconMotionInput(pose: .recording, level: level, trail: Array(repeating: level, count: 6)))
    }
    let quiet = still(0)
    let loud = still(1)
    let values = frames.map {
      drawn(IconMotionInput(pose: .recording, time: $0.time, level: $0.level, trail: $0.trail))
    }
    return quiet.indices.map { part in
      let column = values.map { $0[part] }
      return (column.max()! - column.min()!) / (loud[part] - quiet[part])
    }.min()!
  }

  @Test(
    "numa sala barulhenta, as barras de todos os formatos sobem e descem com a fala",
    arguments: IconStyle.allCases)
  func noisyRoomMovesEveryStyle(style: IconStyle) {
    var meter = IconAmplitudeMeter()
    // Ruído constante em −20 dBFS, fala por cima até −10 dBFS: o caso de 03/12.
    let frames = play(&meter, from: 0, to: 40, SyntheticNoisyRoom.rms(at:))
      .filter { $0.time >= 10 }
    #expect(swing(of: style, over: frames) >= 0.5, "\(style)")
  }

  @Test("numa sala barulhenta, o nível desce nas pausas, sobe na fala e não fica no máximo")
  func noisyRoomIsNotStuckAtTheTop() {
    var meter = IconAmplitudeMeter()
    let levels = play(&meter, from: 0, to: 40, SyntheticNoisyRoom.rms(at:))
      .filter { $0.time >= 10 }.map(\.level)
    #expect(levels.min()! < 0.15)
    #expect(levels.max()! > 0.75)
    let stuck = Double(levels.filter { $0 >= 0.99 }.count) / Double(levels.count)
    #expect(stuck < 0.1)
  }

  @Test("já na primeira frase da gravação as barras se mexem, sem esperar a escala aprender")
  func noisyRoomMovesFromTheStart() {
    var meter = IconAmplitudeMeter()
    let levels = play(&meter, from: 0, to: 3.1, SyntheticNoisyRoom.rms(at:)).map(\.level)
    #expect(levels.max()! > 0.6)
    #expect(levels.suffix(6).max()! < 0.3)  // o fim da pausa, antes da frase seguinte
  }

  @Test("ruído constante sem ninguém falando deixa as barras embaixo, por mais alto que seja")
  func constantNoiseStaysLow() {
    for decibels: Float in [-40, -20, -8] {
      var meter = IconAmplitudeMeter()
      let levels = play(&meter, from: 0, to: 20) { _ in self.linear(decibels) }.map(\.level)
      #expect(levels.suffix(300).max()! == 0, "\(decibels) dBFS")
    }
  }

  @Test("um silêncio de verdade ainda abaixa as barras, mesmo depois de uma sala barulhenta")
  func realSilenceLowersTheBars() {
    for silence: Float in [0, linear(-80), linear(-55)] {
      var meter = IconAmplitudeMeter()
      play(&meter, from: 0, to: 15, SyntheticNoisyRoom.rms(at:))
      play(&meter, from: 15, to: 17) { _ in silence }
      #expect(meter.level == 0, "\(silence)")
      #expect(meter.trail.allSatisfy { $0 < 0.05 }, "\(silence)")
    }
  }

  @Test("uma fala baixa num ambiente quieto ainda levanta as barras")
  func quietSpeechInAQuietRoomIsVisible() {
    var meter = IconAmplitudeMeter()
    let levels = play(&meter, from: 0, to: 20, room(noise: -65, speech: -42)).map(\.level)
    #expect(levels.prefix(90).max()! > 0.6)  // já na primeira frase
    #expect(levels.suffix(300).max()! > 0.6)
    #expect(levels.suffix(300).min()! < 0.05)
  }

  @Test("a fala baixa que vem depois de uma sala barulhenta volta a aparecer em segundos")
  func quietSpeechAfterALoudRoom() {
    var meter = IconAmplitudeMeter()
    play(&meter, from: 0, to: 20, SyntheticNoisyRoom.rms(at:))
    let quiet = play(&meter, from: 20, to: 40, room(noise: -65, speech: -42))
    // Logo depois ela ainda se mexe pouco: os picos da sala barulhenta seguem na memória.
    #expect(quiet.filter { $0.time >= 21 && $0.time < 24 }.map(\.level).max()! > 0.1)
    // Passada a janela, como numa sala quieta desde o começo.
    #expect(quiet.filter { $0.time >= 27 }.map(\.level).max()! > 0.5)
  }

  @Test("quando a sala fica barulhenta no meio, o piso sobe e as barras voltam a seguir a fala")
  func theFloorFollowsANewNoise() {
    var meter = IconAmplitudeMeter()
    play(&meter, from: 0, to: 20, room(noise: -65, speech: -30))
    let noisy = play(&meter, from: 20, to: 45, SyntheticNoisyRoom.rms(at:))
      .filter { $0.time >= 30 }.map(\.level)
    #expect(noisy.min()! < 0.15)
    #expect(noisy.max()! > 0.75)
  }

  @Test("um estalo curto não encolhe a escala")
  func aShortBangDoesNotFlattenTheScale() {
    var meter = IconAmplitudeMeter()
    let sound: (Double) -> Float = { time in
      (20..<20.2).contains(time) ? 1 : SyntheticNoisyRoom.rms(at: time)
    }
    let after = play(&meter, from: 0, to: 26, sound).filter { $0.time >= 21 }.map(\.level)
    #expect(after.max()! > 0.75)
  }

  @Test("o silêncio digital, de uma faixa sem dado, não ensina ao ícone que a sala ficou quieta")
  func digitalSilenceIsNotTheRoom() {
    var meter = IconAmplitudeMeter()
    play(&meter, from: 0, to: 15) { _ in self.linear(-20) }
    play(&meter, from: 15, to: 18) { _ in 0 }
    let back = play(&meter, from: 18, to: 20) { _ in self.linear(-20) }.map(\.level)
    #expect(back.max()! < 0.15)
  }

  @Test("o mesmo som no mesmo roteiro de tempos dá sempre o mesmo resultado")
  func adaptationIsDeterministic() {
    func run() -> IconAmplitudeMeter {
      var meter = IconAmplitudeMeter()
      play(&meter, from: 0, to: 25, SyntheticNoisyRoom.rms(at:))
      return meter
    }
    #expect(run() == run())
  }

  @Test("reset esquece o ambiente: a gravação seguinte começa como a primeira")
  func resetForgetsTheRoom() {
    var used = IconAmplitudeMeter()
    play(&used, from: 0, to: 15, SyntheticNoisyRoom.rms(at:))
    used.reset()
    var fresh = IconAmplitudeMeter()
    play(&used, from: 15, to: 20, room(noise: -65, speech: -42))
    play(&fresh, from: 15, to: 20, room(noise: -65, speech: -42))
    #expect(used == fresh)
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

  @Test("a sala barulhenta de mentira fica entre o ruído em −20 dBFS e a fala em −10 dBFS")
  func syntheticNoisyRoom() {
    let decibels = stride(from: 0.0, to: 12.0, by: 1.0 / 30).map {
      20 * log10(SyntheticNoisyRoom.rms(at: $0))
    }
    #expect(decibels.min()! > -20.01 && decibels.min()! < -19.99)
    #expect(decibels.max()! > -11 && decibels.max()! < -9.99)
    #expect(SyntheticNoisyRoom.rms(at: 2.5) == SyntheticNoisyRoom.rms(at: 3.0))  // a pausa
  }
}
