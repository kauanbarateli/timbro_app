import Foundation
import Testing

@testable import TimbroKit

/// O corte de silêncio e o mapa de tempo (ticket 39).
@Suite("Corte de silêncio e mapa de tempo")
struct PrepSilenceCutTests {
  private static let second = 16_000

  private func seconds(_ value: Double) -> Int { Int((value * 16_000).rounded()) }

  private func span(_ start: Double, _ end: Double) -> Range<Int> { seconds(start)..<seconds(end) }

  private func map(_ speech: [Range<Int>], length: Double) throws -> TimeMap {
    guard case .cut(let map) = SilenceCut.plan(speech: speech, length: seconds(length)) else {
      Issue.record("esperava um corte")
      throw CancellationError()
    }
    return map
  }

  @Test("sem fala, a faixa não tem o que ler")
  func silent() {
    #expect(SilenceCut.plan(speech: [], length: 160_000) == .silent)
    #expect(SilenceCut.plan(speech: [], length: 0) == .silent)
  }

  @Test("fala do começo ao fim não corta")
  func allSpeech() {
    #expect(SilenceCut.plan(speech: [span(0.1, 9.9)], length: 160_000) == .unchanged)
  }

  @Test("a pausa curta fica e a economia pequena não corta")
  func shortPause() {
    let speech = [span(0.3, 4), span(5, 9.7)]
    #expect(SilenceCut.plan(speech: speech, length: seconds(10)) == .unchanged)
    // 200 ms sobrando em cada ponta não valem a cópia: menos de 500 ms no total.
    #expect(SilenceCut.plan(speech: [span(0.5, 9.5)], length: seconds(10)) == .unchanged)
  }

  @Test("a pausa longa vira 400 ms, com 200 ms de cada lado da fala")
  func longPause() throws {
    let map = try map([span(0.2, 2), span(12, 14)], length: 14.1)
    // Sobra: tudo até 2,2 s e de 11,8 s em diante.
    #expect(map.pieces.count == 2)
    #expect(map.pieces[0].source == 0)
    #expect(map.pieces[0].length >= seconds(2.2))
    #expect(map.pieces[1].source == seconds(11.8))
    // A parte removida é múltipla de 80 ms: o que sobra fica junto de uma das falas.
    let removed = map.pieces[1].source - (map.pieces[0].source + map.pieces[0].length)
    #expect(removed % 1_280 == 0)
    #expect(map.pieces[0].length - seconds(2.2) < 1_280)
    #expect(map.outputLength == map.pieces.reduce(0) { $0 + $1.length })
    #expect(map.sourceLength == seconds(14.1))
  }

  @Test("o começo e o fim guardam 300 ms de margem")
  func edges() throws {
    let map = try map([span(10, 12)], length: 30)
    let first = try #require(map.pieces.first)
    #expect(map.pieces.count == 1)
    #expect(first.source <= seconds(9.7))
    #expect(seconds(9.7) - first.source < 1_280)
    #expect(first.source % 1_280 == 0)
    #expect(first.source + first.length == seconds(12.3))
  }

  @Test("a probabilidade do detector vira trechos com histerese")
  func probabilities() {
    let spans = SpeechSpans.from(
      probabilities: [0.1, 0.6, 0.4, 0.2, 0.1, 0.45, 0.9, 0.1], chunkLength: 100, length: 750,
      enter: 0.5, exit: 0.3)
    // Entra com 0,5, fica com 0,3 e sai abaixo disso. O último pedaço vai até o fim da faixa.
    #expect(spans == [100..<300, 600..<700])
    #expect(
      SpeechSpans.from(
        probabilities: [0.2, 0.2], chunkLength: 100, length: 150, enter: 0.5, exit: 0.3) == [])
    #expect(
      SpeechSpans.from(
        probabilities: [0.2, 0.9], chunkLength: 100, length: 150, enter: 0.5, exit: 0.3)
        == [100..<150])
  }

  @Test("trechos que se sobrepõem ou se tocam contam como um")
  func merging() {
    let merged = SilenceCut.merged([span(5, 6), span(1, 2), span(1.5, 3), span(3, 4)])
    #expect(merged == [span(1, 4), span(5, 6)])
  }

  @Test("o mapa devolve cada instante ao original, à amostra")
  func timeMap() throws {
    let map = try map([span(5, 7), span(20, 22), span(40, 41)], length: 60)
    for piece in map.pieces {
      for offset in [0, 1, piece.length / 2, piece.length - 1] {
        let output = Double(piece.output + offset) / 16_000
        #expect(abs(map.sourceStart(output) - Double(piece.source + offset) / 16_000) < 1e-9)
      }
    }
    // Na emenda, um começo é do pedaço seguinte, e um fim, do anterior.
    let second = map.pieces[1]
    let joint = Double(second.output) / 16_000
    #expect(map.sourceStart(joint) == Double(second.source) / 16_000)
    let first = map.pieces[0]
    #expect(map.sourceEnd(joint) == Double(first.source + first.length) / 16_000)
    // Depois do fim da cópia, continua o último pedaço.
    let last = try #require(map.pieces.last)
    let beyond = Double(map.outputLength) / 16_000 + 0.5
    #expect(map.sourceStart(beyond) == Double(last.source + last.length) / 16_000 + 0.5)
  }

  @Test("falas e palavras voltam ao instante original, e a fala se divide na parte cortada")
  func segments() throws {
    let map = try map([span(5, 7), span(20, 22)], length: 23)
    let cut = Double(map.pieces[1].output) / 16_000
    let first = Double(map.pieces[0].source) / 16_000
    let second = Double(map.pieces[1].source) / 16_000
    // Sem a pausa, o motor junta numa fala só o que se disse antes e depois dela: devolvida inteira,
    // ela cobriria o que o outro falou no meio.
    let segment = Segment(
      start: 0.5, end: cut + 1.4, text: "um dois três.",
      words: [
        .init(start: 0.5, end: 1.5, text: "um "),
        .init(start: cut + 0.2, end: cut + 1, text: "dois "),
        .init(start: cut + 1, end: cut + 1.4, text: "três."),
      ])
    let restored = map.restore([segment])
    #expect(restored.map(\.text) == ["um", "dois três."])
    #expect(restored.map { $0.words.count } == [1, 2])
    #expect(abs(restored[0].start - (first + 0.5)) < 1e-9)
    #expect(restored[0].end == restored[0].words[0].end)
    #expect(abs(restored[1].start - (second + 0.2)) < 1e-9)
    #expect(restored[1].end == restored[1].words[1].end)
  }

  @Test("a fala de um pedaço só mantém o texto do motor, e a pontuação solta fica com a palavra")
  func keptText() throws {
    let map = try map([span(5, 7), span(20, 22)], length: 23)
    let cut = Double(map.pieces[1].output) / 16_000
    let whole = Segment(
      start: 0.5, end: 1.9, text: "Um, dois",
      words: [
        .init(start: 0.5, end: 1.2, text: "um "), .init(start: 1.2, end: 1.9, text: "dois"),
      ])
    #expect(map.restore([whole]).map(\.text) == ["Um, dois"])
    // O ponto que o motor marca depois da emenda não vira uma fala sozinha.
    let dotted = Segment(
      start: 0.5, end: cut + 0.3, text: "um.",
      words: [
        .init(start: 0.5, end: 1.2, text: "um"), .init(start: cut + 0.2, end: cut + 0.3, text: "."),
      ])
    let restored = map.restore([dotted])
    #expect(restored.map(\.text) == ["um."])
    #expect(restored[0].end == restored[0].words[0].end)
  }

  @Test("a palavra que o motor puxa para dentro da pausa não salta a parte cortada")
  func wordAcrossJoint() throws {
    let map = try map([span(5, 7), span(60, 62)], length: 63)
    let joint = Double(map.pieces[1].output) / 16_000
    let before = Double(map.pieces[0].source + map.pieces[0].length) / 16_000
    let after = Double(map.pieces[1].source) / 16_000
    // Uma acaba um pouco depois da emenda e se ouviu antes dela; a outra começa um pouco antes e
    // se ouve depois.
    let words = [
      Segment.Word(start: joint - 0.5, end: joint + 0.1, text: "um "),
      Segment.Word(start: joint - 0.15, end: joint + 0.5, text: "dois"),
    ]
    let restored = map.restore(
      words.map { Segment(start: $0.start, end: $0.end, text: $0.text, words: [$0]) })
    #expect(abs(restored[0].words[0].start - (before - 0.5)) < 1e-9)
    #expect(restored[0].words[0].end == before)
    #expect(restored[1].words[0].start == after)
    #expect(abs(restored[1].words[0].end - (after + 0.5)) < 1e-9)
    #expect(restored[0].start == restored[0].words[0].start)
    #expect(restored[1].end == restored[1].words[0].end)
    // Sem tempo por palavra, a fala segue a mesma regra nas duas pontas.
    let bare = map.restore([
      Segment(start: joint - 0.15, end: joint + 1, text: "três"),
      Segment(start: 0.5, end: joint + 0.1, text: "quatro"),
      Segment(start: 0.5, end: joint + 1, text: "cinco"),
    ])
    #expect(bare[0].start == after)
    #expect(bare[1].end == before)
    // Uma fala que atravessa de verdade a parte cortada continua atravessando.
    #expect(abs(bare[2].start - (Double(map.pieces[0].source) / 16_000 + 0.5)) < 1e-9)
    #expect(abs(bare[2].end - (after + 1)) < 1e-9)
  }

  @Test("a cópia cortada leva rampas de 4 ms só nas emendas")
  func render() throws {
    let map = try map([span(5, 7), span(20, 22)], length: 30)
    let source = [Float](repeating: 0.5, count: seconds(30))
    var renderer = CutRenderer(map: map)
    var output: [Float] = []
    for start in stride(from: 0, to: source.count, by: 4_321) {
      output += renderer.render(
        Array(source[start..<min(source.count, start + 4_321)]), at: start)
    }
    #expect(output.count == map.outputLength)
    let joint = map.pieces[1].output
    // Há rampa dos dois lados da emenda do meio, e no começo e no fim cortados.
    #expect(output[0] == 0)
    #expect(output[joint - 1] < 0.02)
    #expect(output[joint] == 0)
    #expect(output[joint + 64] == 0.5)
    #expect(output[joint - 65] == 0.5)
    #expect(output[output.count - 1] < 0.02)
  }

  @Test("o arquivo que começa e acaba falando não leva rampa nas pontas")
  func noRampAtFileEdges() throws {
    let map = try map([span(0, 2), span(12, 14)], length: 14)
    var renderer = CutRenderer(map: map)
    let output = renderer.render([Float](repeating: 0.5, count: seconds(14)), at: 0)
    #expect(output.first == 0.5)
    #expect(output.last == 0.5)
  }
}
