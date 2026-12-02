import FluidAudio
import Foundation
import Testing

@testable import TimbroKit

private func word(_ text: String, _ start: Double, _ end: Double) -> WordTiming {
  WordTiming(word: text, startTime: start, endTime: end)
}

/// Do Parakeet, que só entrega palavras com tempo, aos trechos que o `DocumentBuilder` aceita.
@Suite("Parakeet · palavras com tempo viram trechos")
struct ParakeetSegmenterTests {
  private let segmenter = ParakeetSegmenter()

  @Test("sem palavras, sem trechos")
  func empty() {
    #expect(segmenter.segments(from: []).isEmpty)
    #expect(segmenter.segments(from: [word("  ", 0, 1), word("", 1, 2)]).isEmpty)
  }

  @Test("palavras seguidas, sem pausa nem ponto, formam um trecho só")
  func oneSegment() throws {
    let segments = segmenter.segments(from: [
      word("Bom", 1.0, 1.3), word("dia", 1.35, 1.6), word("a", 1.65, 1.7), word("todos", 1.75, 2.2),
    ])
    let segment = try #require(segments.first)
    #expect(segments.count == 1)
    #expect(segment.text == "Bom dia a todos")
    #expect(segment.start == 1.0)
    #expect(segment.end == 2.2)
    #expect(segment.words.count == 4)
  }

  @Test("o fim de uma frase fecha o trecho, e o ponto fica com a palavra")
  func sentenceEndings() {
    let segments = segmenter.segments(from: [
      word("Oi.", 0, 0.4), word("Tudo", 0.45, 0.7), word("bem?", 0.75, 1.1),
      word("Sim!", 1.15, 1.5), word("Claro", 1.55, 1.9),
    ])
    #expect(segments.map(\.text) == ["Oi.", "Tudo bem?", "Sim!", "Claro"])
  }

  @Test("uma pausa longa fecha o trecho mesmo sem pontuação, uma curta não")
  func pauses() {
    let segments = segmenter.segments(from: [
      word("primeiro", 0, 0.5), word("trecho", 0.6, 1.0),
      // 0,5 s de pausa: ainda é o mesmo trecho.
      word("continua", 1.5, 2.0),
      // 1,5 s de pausa: começa outro.
      word("segundo", 3.5, 4.0), word("trecho", 4.1, 4.5),
    ])
    #expect(segments.map(\.text) == ["primeiro trecho continua", "segundo trecho"])
    #expect(segments[1].start == 3.5)
  }

  @Test("um monólogo sem pontuação nem pausa é cortado em trechos de no máximo 30 s")
  func maximumDuration() {
    let words = (0..<100).map { index in
      word("palavra\(index)", Double(index), Double(index) + 0.9)
    }
    let segments = segmenter.segments(from: words)
    #expect(segments.count > 1)
    for segment in segments { #expect(segment.end - segment.start <= 30) }
    // Nada se perde: as palavras de todos os trechos são as 100.
    #expect(segments.flatMap(\.words).count == 100)
  }

  @Test("as palavras do trecho carregam o espaço que as acompanha: juntas, dão o texto")
  func wordsJoinToTheText() {
    let segments = segmenter.segments(from: [
      word("Bom", 0, 0.3), word("dia,", 0.35, 0.7), word("pessoal.", 0.75, 1.2),
      word("Vamos", 2.5, 2.9), word("começar", 2.95, 3.4),
    ])
    for segment in segments {
      #expect(
        segment.words.map(\.text).joined().trimmingCharacters(in: .whitespaces) == segment.text)
      // A primeira palavra não leva espaço: o texto do trecho não começa com ele.
      #expect(segment.words.first?.text.hasPrefix(" ") == false)
    }
    #expect(segments.map(\.text) == ["Bom dia, pessoal.", "Vamos começar"])
  }

  @Test("palavras fora de ordem são ordenadas, e as de tempo inválido são ignoradas")
  func sortsAndFilters() {
    let segments = segmenter.segments(from: [
      word("mundo", 1.2, 1.5), word("Olá", 1.0, 1.15), word("lixo", .nan, 3),
      word("fim", 1.6, .infinity),
    ])
    #expect(segments.map(\.text) == ["Olá mundo"])
  }

  @Test("um trecho nunca termina antes de começar, e os trechos seguem em ordem")
  func monotonic() {
    let segments = segmenter.segments(from: [
      word("a.", 5, 4.9), word("b", 6, 6.2), word("c.", 6.3, 6.5), word("d", 20, 20.4),
    ])
    for segment in segments {
      #expect(segment.end >= segment.start)
      for word in segment.words { #expect(word.end >= word.start) }
    }
    #expect(zip(segments, segments.dropFirst()).allSatisfy { $0.end <= $1.start })
  }

  @Test("o `DocumentBuilder` aceita os trechos do Parakeet: com e sem turnos de voz")
  func documentBuilderAcceptsTheSegments() throws {
    let segments = segmenter.segments(from: [
      word("Bom", 1.0, 1.3), word("dia.", 1.35, 1.7), word("Podemos", 3.0, 3.5),
      word("começar?", 3.55, 4.1), word("Claro", 6.0, 6.4), word("que", 6.45, 6.6),
      word("sim.", 6.65, 7.0),
    ])
    #expect(segments.count == 3)

    // Só o microfone: cada trecho vira uma fala, na ordem.
    let alone = DocumentBuilder.build(
      sessionID: UUID(), title: "Teste", startedAt: Date(timeIntervalSince1970: 0), duration: 10,
      sourceLabel: "Microfone", microphone: segments, remote: nil, microphoneGaps: [],
      remoteGaps: [], userName: nil)
    #expect(
      alone.utterances.map(\.text).joined(separator: " ")
        == "Bom dia. Podemos começar? Claro que sim.")
    #expect(zip(alone.utterances, alone.utterances.dropFirst()).allSatisfy { $0.start <= $1.start })

    // A faixa da reunião com duas vozes: as palavras do trecho deixam a montagem dividir pelo
    // turno, como faz com a Apple.
    let turns = [
      VoiceTurn(group: "S1", start: 0.9, end: 4.2), VoiceTurn(group: "S2", start: 5.9, end: 7.1),
    ]
    let remote = DocumentBuilder.build(
      sessionID: UUID(), title: "Teste", startedAt: Date(timeIntervalSince1970: 0), duration: 10,
      sourceLabel: "Reunião", microphone: [], remote: segments, turns: turns, microphoneGaps: [],
      remoteGaps: [], userName: nil)
    #expect(Set(remote.utterances.map(\.speakerID)).count == 2)
    #expect(
      remote.utterances.map(\.text).joined(separator: " ")
        == "Bom dia. Podemos começar? Claro que sim.")
  }
}
