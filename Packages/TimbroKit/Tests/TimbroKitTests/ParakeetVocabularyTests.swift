import FluidAudio
import Foundation
import Testing

@testable import TimbroKit

/// O reforço dos termos no Parakeet Ultra (ticket 31), sem modelo: como a faixa é cortada em janelas
/// e como a troca de um termo mantém os tempos e a pontuação. O reforço com os modelos de verdade
/// fica em `RealVocabularyBoostTests` (opcional).
@Suite("Parakeet: termos preferidos")
struct ParakeetVocabularyTests {
  /// Um token por palavra, a cada `step` segundos, com `length` de fala.
  private func tokens(
    count: Int, step: TimeInterval = 1, length: TimeInterval = 0.5,
    pauses: [Int: TimeInterval] = [:]
  ) -> [TokenTiming] {
    var time: TimeInterval = 0
    return (0..<count).map { index in
      time += pauses[index] ?? 0
      let start = time
      time += step
      return TokenTiming(
        token: "▁p\(index)", tokenId: index, startTime: start, endTime: start + length,
        confidence: 1)
    }
  }

  @Test("uma faixa curta é uma janela só, com folga antes e depois")
  func shortTrack() {
    let windows = ParakeetVocabulary.windows(of: tokens(count: 10))
    #expect(windows == [.init(tokens: 0..<10, start: 0, end: 9.5 + 0.5)])
    #expect(ParakeetVocabulary.windows(of: []).isEmpty)
  }

  @Test("depois de 45 s a janela fecha na primeira pausa, entre palavras")
  func cutsAtAPause() {
    // Palavras coladas (sem pausa), com uma pausa de 1 s antes da palavra 50.
    let track = tokens(count: 80, step: 1, length: 0.9, pauses: [50: 1])
    let windows = ParakeetVocabulary.windows(of: track)
    #expect(windows.map(\.tokens) == [0..<50, 50..<80])
    #expect(windows[1].start == track[50].startTime - 0.5)
  }

  @Test("sem pausa nenhuma, a janela não passa de 60 s")
  func hardLimit() {
    let windows = ParakeetVocabulary.windows(of: tokens(count: 200, step: 1, length: 0.9))
    #expect(windows.count == 4)
    for window in windows {
      #expect(window.end - window.start <= ParakeetVocabulary.windowLimit + 1)
    }
    #expect(windows.flatMap { Array($0.tokens) } == Array(0..<200))
  }

  @Test("a janela nunca corta no meio de uma palavra")
  func neverSplitsAWord() {
    var track = tokens(count: 70, step: 1, length: 0.9)
    // O limite de 60 s cairia antes do token 60, que é o fim da palavra 59: o corte vai para o 61.
    track[60] = TokenTiming(
      token: "ba", tokenId: 60, startTime: track[60].startTime, endTime: track[60].endTime,
      confidence: 1)
    #expect(ParakeetVocabulary.windows(of: track).map(\.tokens) == [0..<61, 61..<70])
  }

  @Test("o termo entra no lugar das palavras erradas, com os tempos delas e a pontuação")
  func appliesReplacements() {
    let words = [
      WordTiming(word: "a", startTime: 0, endTime: 0.1),
      WordTiming(word: "Supa", startTime: 0.2, endTime: 0.4),
      WordTiming(word: "base,", startTime: 0.4, endTime: 0.8),
      WordTiming(word: "no", startTime: 1, endTime: 1.1),
      WordTiming(word: "(MET?", startTime: 1.2, endTime: 1.5),
    ]
    let result = ParakeetVocabulary.apply(
      [.init(words: 4..<5, term: "Meet"), .init(words: 1..<3, term: "Supabase")], to: words)
    #expect(result.map(\.word) == ["a", "Supabase,", "no", "(Meet?"])
    #expect(result[1].startTime == 0.2 && result[1].endTime == 0.8)
    #expect(result[3].startTime == 1.2 && result[3].endTime == 1.5)
  }

  @Test("trocas sobrepostas ou fora das palavras não estragam o texto")
  func ignoresBadReplacements() {
    let words = [
      WordTiming(word: "um", startTime: 0, endTime: 1),
      WordTiming(word: "dois", startTime: 1, endTime: 2),
    ]
    let result = ParakeetVocabulary.apply(
      [
        .init(words: 0..<2, term: "Um"), .init(words: 1..<2, term: "Dois"),
        .init(words: 3..<4, term: "Nada"), .init(words: 1..<1, term: "Vazio"),
      ], to: words)
    #expect(result.map(\.word) == ["Um"])
  }
}
