import Testing

@testable import TimbroKit

/// O posicionador decide, buffer a buffer, o que vai para o arquivo: amostras, ou silêncio onde a
/// fonte deixou de entregar. O que se observa é a sequência de operações e os eventos.
@Suite("Posicionador de faixas")
struct TrackPlacerTests {
  private let rate = 16_000.0
  private let origin = 1_000.0

  /// Chunks de 10 ms (160 quadros), do começo ao fim de `seconds`, a partir de `start`.
  private func feed(
    _ placer: inout TrackPlacer, from start: Double, seconds: Double, end: Double? = nil
  ) -> TrackPlacer.Result {
    var all = TrackPlacer.Result()
    var host = origin + start
    let stop = origin + start + seconds
    while host < stop - 1e-9 {
      let result = placer.place(hostStart: host, frameCount: 160, origin: origin, end: end)
      all.ops += result.ops
      all.events += result.events
      host += 0.010
    }
    return all
  }

  private func silentFrames(_ ops: [TrackPlacer.Op]) -> Int {
    ops.reduce(0) {
      if case .silence(let frames) = $1 { $0 + frames } else { $0 }
    }
  }

  @Test("buffers contínuos entram sem silêncio nem eventos")
  func continuous() {
    var placer = TrackPlacer(sampleRate: rate)
    let result = feed(&placer, from: 0, seconds: 2)
    #expect(result.events.isEmpty)
    #expect(silentFrames(result.ops) == 0)
    #expect(placer.framesWritten == 32_000)
  }

  @Test("uma fonte que começa depois da origem ganha silêncio no início, na posição certa")
  func leadIn() {
    var placer = TrackPlacer(sampleRate: rate)
    let result = feed(&placer, from: 0.3, seconds: 1)
    #expect(result.events == [.init(kind: .leadIn, atFrame: 0, frames: 4_800)])
    #expect(result.ops.first == .silence(frames: 4_800))
    // O segundo N do arquivo é o segundo N da linha do tempo.
    #expect(placer.framesWritten == 4_800 + 16_000)
  }

  @Test("atraso de início dentro da tolerância de 20 ms não vira silêncio")
  func leadInWithinTolerance() {
    var placer = TrackPlacer(sampleRate: rate)
    let result = feed(&placer, from: 0.015, seconds: 0.5)
    #expect(result.events.isEmpty)
    #expect(silentFrames(result.ops) == 0)
  }

  @Test("a fonte some por 200 ms: vira silêncio e uma lacuna, e a faixa continua alinhada")
  func gap() {
    var placer = TrackPlacer(sampleRate: rate)
    var result = feed(&placer, from: 0, seconds: 1)
    let after = feed(&placer, from: 1.2, seconds: 1)
    result.events += after.events
    #expect(result.events == [.init(kind: .gap, atFrame: 16_000, frames: 3_200)])
    // 1 s + 200 ms de silêncio + 1 s: o segundo 2,2 do arquivo é o segundo 2,2 da gravação.
    #expect(placer.framesWritten == 35_200)
  }

  @Test("queda de 100 ms já conta como lacuna, e de 90 ms não")
  func gapThreshold() {
    var exact = TrackPlacer(sampleRate: rate)
    _ = feed(&exact, from: 0, seconds: 1)
    let atThreshold = feed(&exact, from: 1.1, seconds: 0.1)
    #expect(atThreshold.events.map(\.kind) == [.gap])

    var below = TrackPlacer(sampleRate: rate)
    _ = feed(&below, from: 0, seconds: 1)
    let underThreshold = feed(&below, from: 1.09, seconds: 0.1)
    #expect(underThreshold.events.filter { $0.kind == .gap }.isEmpty)
  }

  @Test("jitter de 15 ms no horário dos buffers não vira correção")
  func jitter() {
    var placer = TrackPlacer(sampleRate: rate)
    _ = feed(&placer, from: 0, seconds: 0.5)
    var events: [TrackPlacer.Event] = []
    for index in 0..<400 {
      let jitter = index.isMultiple(of: 2) ? 0.015 : -0.015
      let host = origin + 0.5 + Double(index) * 0.010 + jitter
      events += placer.place(hostStart: host, frameCount: 160, origin: origin, end: nil).events
    }
    #expect(events.isEmpty)
    #expect(placer.framesWritten == 8_000 + 64_000)
  }

  @Test("um desvio sustentado de 50 ms é corrigido por silêncio, sem ser lacuna")
  func sustainedDrift() {
    var placer = TrackPlacer(sampleRate: rate)
    _ = feed(&placer, from: 0, seconds: 1)
    // O relógio do dispositivo passou a andar 50 ms atrás do de host e ficou lá.
    var host = origin + 1.05
    var events: [TrackPlacer.Event] = []
    for _ in 0..<100 {
      events += placer.place(hostStart: host, frameCount: 160, origin: origin, end: nil).events
      host += 0.010
    }
    // A média da janela corrige em passos, e os passos somam o desvio inteiro.
    #expect(events.allSatisfy { $0.kind == .resync })
    #expect(events.reduce(0) { $0 + $1.frames } == 800)
    #expect(placer.framesWritten == 16_000 + 800 + 16_000)
  }

  @Test("buffer que chega sobreposto ao anterior tem o excesso descartado")
  func overlap() {
    var placer = TrackPlacer(sampleRate: rate)
    _ = feed(&placer, from: 0, seconds: 1)
    // O próximo buffer diz ter começado 150 ms antes do fim do anterior.
    let result = placer.place(hostStart: origin + 0.85, frameCount: 4_800, origin: origin, end: nil)
    #expect(result.events == [.init(kind: .resync, atFrame: 16_000, frames: -2_400)])
    #expect(result.ops == [.samples(2_400..<4_800)])
    #expect(placer.framesWritten == 18_400)
  }

  @Test("o que veio antes da origem é cortado")
  func clippedAtOrigin() {
    var placer = TrackPlacer(sampleRate: rate)
    let result = placer.place(hostStart: origin - 0.01, frameCount: 800, origin: origin, end: nil)
    #expect(result.ops == [.samples(160..<800)])
    #expect(result.events.isEmpty)
  }

  @Test("o que veio depois do fim é cortado")
  func clippedAtEnd() {
    var placer = TrackPlacer(sampleRate: rate)
    _ = feed(&placer, from: 0, seconds: 1)
    let result = placer.place(
      hostStart: origin + 1, frameCount: 1_600, origin: origin, end: origin + 1.05)
    #expect(result.ops == [.samples(0..<800)])
    let beyond = placer.place(
      hostStart: origin + 1.2, frameCount: 160, origin: origin, end: origin + 1.05)
    #expect(beyond.ops.isEmpty)
  }

  @Test("a cauda é completada com silêncio até o fim da gravação")
  func tail() {
    var placer = TrackPlacer(sampleRate: rate)
    _ = feed(&placer, from: 0, seconds: 1)
    let result = placer.finish(duration: 3)
    #expect(result.ops == [.silence(frames: 32_000)])
    #expect(result.events == [.init(kind: .tail, atFrame: 16_000, frames: 32_000)])
    #expect(placer.framesWritten == 48_000)
  }

  @Test("uma sobra de arredondamento no fim não vira evento")
  func tailRounding() {
    var placer = TrackPlacer(sampleRate: rate)
    _ = feed(&placer, from: 0, seconds: 1)
    let result = placer.finish(duration: 1.01)
    #expect(result.ops == [.silence(frames: 160)])
    #expect(result.events.isEmpty)
  }

  @Test("uma fonte que nunca entregou nada vira silêncio da gravação inteira")
  func neverStarted() {
    var placer = TrackPlacer(sampleRate: rate)
    let result = placer.finish(duration: 2)
    #expect(result.ops == [.silence(frames: 32_000)])
    #expect(result.events == [.init(kind: .leadIn, atFrame: 0, frames: 32_000)])
  }
}
