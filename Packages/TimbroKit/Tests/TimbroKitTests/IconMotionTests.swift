import CoreGraphics
import Foundation
import Testing

@testable import TimbroKit

@Suite("Ícone flutuante: movimento por pose")
struct IconMotionTests {
  private let allPoses: [IconPose] = [
    .idle, .recording, .paused, .processing, .writing, .done, .failed,
  ]

  private func input(
    _ pose: IconPose, time: Double = 0, level: Float = 0, reduceMotion: Bool = false
  ) -> IconMotionInput {
    IconMotionInput(
      pose: pose, time: time, level: level, trail: Array(repeating: level, count: 6),
      reduceMotion: reduceMotion)
  }

  // MARK: Reduzir Movimento

  @Test("com Reduzir Movimento, cada pose é sempre a mesma, qualquer que seja o tempo e o áudio")
  func reduceMotionGivesFixedPoses() {
    for pose in allPoses {
      let still = input(pose, time: 0, level: 0, reduceMotion: true)
      for (time, level) in [(0.3, Float(0.9)), (7.7, 0.2), (123.4, 1)] {
        let later = input(pose, time: time, level: level, reduceMotion: true)
        #expect(IconMotion.classicBars(later) == IconMotion.classicBars(still), "\(pose) classic")
        #expect(IconMotion.timbroBars(later) == IconMotion.timbroBars(still), "\(pose) timbro")
        #expect(IconMotion.orb(later) == IconMotion.orb(still), "\(pose) orb")
      }
    }
  }

  @Test("com Reduzir Movimento nenhum estilo pede relógio")
  func reduceMotionStopsTheClock() {
    for style in IconStyle.allCases {
      for pose in allPoses {
        #expect(IconMotion.frameRate(style: style, pose: pose, reduceMotion: true) == nil)
      }
    }
  }

  @Test("a pose fixa ainda diz o estado: gravando difere de repouso, e pausado de processando")
  func fixedPosesStayDistinct() {
    func classic(_ pose: IconPose) -> IconBars {
      IconMotion.classicBars(input(pose, reduceMotion: true))
    }
    #expect(classic(.recording) != classic(.idle))
    #expect(classic(.paused) != classic(.processing))
    #expect(classic(.failed) != classic(.idle))
    func orb(_ pose: IconPose) -> IconOrb { IconMotion.orb(input(pose, reduceMotion: true)) }
    #expect(orb(.recording).radiusScale > orb(.idle).radiusScale)
    #expect(orb(.failed) != orb(.idle))
    #expect(orb(.processing) != orb(.paused))
  }

  // MARK: Amplitude real

  @Test("gravando, as barras do Redondo, da Pílula e do Quadrado crescem com o áudio")
  func classicBarsFollowAudio() {
    let silence = IconMotion.classicBars(input(.recording, level: 0))
    let loud = IconMotion.classicBars(input(.recording, level: 1))
    #expect(zip(loud.heights, silence.heights).allSatisfy { $0 > $1 })
    // No silêncio, as barras ficam um pouco abaixo do repouso: o ícone escuta.
    let rest = IconMotion.classicBars(input(.idle))
    #expect(zip(silence.heights, rest.heights).allSatisfy { $0 < $1 })
    // No máximo, nenhuma barra passa do que cabe no ícone de 46 pt.
    #expect(loud.heights.allSatisfy { $0 <= 28 })
  }

  @Test("cada barra mostra o seu instante da trilha")
  func barsShowTheirOwnSlice() {
    let trail: [Float] = [1, 0, 1, 0, 1, 0]
    let bars = IconMotion.classicBars(
      IconMotionInput(pose: .recording, trail: trail)
    ).heights
    #expect(bars[0] > IconMotion.classicRest[0])
    #expect(bars[1] < IconMotion.classicRest[1])
  }

  @Test("o balão do Timbro: duas barras que sobem com o áudio, e voltam ao repouso quando ele cala")
  func timbroBarsFollowAudio() {
    let silence = IconMotion.timbroBars(input(.recording, level: 0))
    let low = IconMotion.timbroBars(input(.recording, level: 0.3))
    let high = IconMotion.timbroBars(input(.recording, level: 1))
    #expect(silence.heights.count == 2)
    #expect(zip(low.heights, silence.heights).allSatisfy { $0 > $1 })
    #expect(zip(high.heights, low.heights).allSatisfy { $0 > $1 })
    // O repouso da marca (22 e 32) cai entre o silêncio e a gravação alta.
    let rest = IconMotion.timbroBars(input(.idle))
    #expect(rest.heights == [22, 32])
    #expect(zip(silence.heights, rest.heights).allSatisfy { $0 < $1 })
    #expect(zip(high.heights, rest.heights).allSatisfy { $0 > $1 })
  }

  @Test("o orbe cresce e gira mais com o áudio, sem passar do espaço que ocupa")
  func orbFollowsAudio() {
    let silence = IconMotion.orb(input(.recording, time: 1, level: 0))
    let loud = IconMotion.orb(input(.recording, time: 1, level: 1))
    #expect(loud.radiusScale > silence.radiusScale)
    #expect(loud.ribbon > silence.ribbon)
    #expect(loud.radiusScale <= 1.2 + 1e-9)
    #expect(silence.radiusScale == 1)
  }

  // MARK: Poses fora da captura

  @Test("pausado, as barras param, achatadas e apagadas, e não reagem ao áudio")
  func pausedIsFlatAndIgnoresAudio() {
    let quiet = IconMotion.classicBars(input(.paused, time: 3, level: 0))
    let loud = IconMotion.classicBars(input(.paused, time: 9, level: 1))
    #expect(quiet == loud)
    #expect(Set(quiet.heights).count == 1)
    #expect(quiet.opacity < 1)
    #expect(IconMotion.timbroBars(input(.paused)).heights == [10, 10])
  }

  @Test("processando, o orbe gira sem mudar de tamanho; escrevendo, ele pulsa")
  func orbProcessingSpinsAndWritingPulses() {
    let early = IconMotion.orb(input(.processing, time: 0.4))
    let late = IconMotion.orb(input(.processing, time: 1.1))
    #expect(early.radiusScale == 1 && late.radiusScale == 1)
    #expect(early.spin != late.spin)
    let pulses = stride(from: 0.0, to: 1.1, by: 0.1).map {
      IconMotion.orb(input(.writing, time: $0)).radiusScale
    }
    #expect(pulses.max()! > 1.03)
    #expect(pulses.min()! < 0.97)
  }

  @Test("processar não depende do áudio")
  func processingIgnoresAudio() {
    #expect(
      IconMotion.orb(input(.processing, time: 2, level: 0))
        == IconMotion.orb(input(.processing, time: 2, level: 1)))
    #expect(
      IconMotion.classicBars(input(.processing, time: 2, level: 0))
        == IconMotion.classicBars(input(.processing, time: 2, level: 1)))
  }

  // MARK: Relógio

  @Test("só pede relógio quem se mexe: gravando e processando a 30, e nada em repouso")
  func frameRates() {
    for style in IconStyle.allCases {
      #expect(IconMotion.frameRate(style: style, pose: .recording, reduceMotion: false) == 30)
      #expect(IconMotion.frameRate(style: style, pose: .processing, reduceMotion: false) == 30)
      #expect(IconMotion.frameRate(style: style, pose: .writing, reduceMotion: false) == 30)
      #expect(IconMotion.frameRate(style: style, pose: .paused, reduceMotion: false) == nil)
      #expect(IconMotion.frameRate(style: style, pose: .failed, reduceMotion: false) == nil)
      #expect(IconMotion.frameRate(style: style, pose: .done, reduceMotion: false) == nil)
    }
    // O ícone fica à vista o dia todo: em repouso, nenhum formato tem relógio.
    for style in IconStyle.allCases {
      #expect(IconMotion.frameRate(style: style, pose: .idle, reduceMotion: false) == nil)
    }
  }
}
