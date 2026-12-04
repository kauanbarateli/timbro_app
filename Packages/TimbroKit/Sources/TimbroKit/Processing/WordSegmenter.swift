import Foundation

/// De uma sequência de palavras com o tempo de cada uma, como a do Parakeet e a dos serviços na
/// nuvem, para os trechos que o `DocumentBuilder` aceita (`Segment`, com `words`). Quebra por três
/// razões, nesta ordem de importância: o fim de uma frase, uma pausa e o tamanho. Trechos curtos
/// deixam a montagem pôr cada um na voz certa; trechos seguidos da mesma voz voltam a ser unidos
/// por ela.
struct WordSegmenter: Sendable {
  struct Word: Sendable, Equatable {
    var text: String
    var start: TimeInterval
    var end: TimeInterval
  }

  /// Pausa entre uma palavra e a seguinte que fecha o trecho.
  var pause: TimeInterval = 0.8
  /// Duração máxima de um trecho. Um monólogo sem pontuação nem pausa não vira um trecho de minutos.
  var maximumDuration: TimeInterval = 30

  private static let sentenceEndings: Set<Character> = [".", "?", "!", "…"]

  func segments(from input: [Word]) -> [Segment] {
    let words =
      input
      .map {
        Word(
          text: $0.text.trimmingCharacters(in: .whitespacesAndNewlines), start: $0.start,
          end: $0.end)
      }
      .filter { !$0.text.isEmpty && $0.start.isFinite && $0.end.isFinite }
      .sorted { $0.start < $1.start }

    var segments: [Segment] = []
    var current: [Segment.Word] = []

    func flush() {
      guard let first = current.first, let last = current.last else { return }
      let text = current.map(\.text).joined().trimmingCharacters(in: .whitespacesAndNewlines)
      segments.append(Segment(start: first.start, end: last.end, text: text, words: current))
      current = []
    }

    for (index, word) in words.enumerated() {
      // Fecha o trecho antes desta palavra se a pausa foi longa ou o trecho já ficou grande.
      if let last = current.last, let first = current.first {
        let gap = word.start - last.end
        if gap >= pause || word.end - first.start > maximumDuration { flush() }
      }
      current.append(
        Segment.Word(
          start: word.start, end: max(word.end, word.start),
          // As palavras do `Segment` guardam o espaço que as acompanha: juntas, dão o texto.
          text: current.isEmpty ? word.text : " " + word.text))
      // Fecha o trecho depois de uma palavra que termina a frase.
      if let ending = word.text.last, Self.sentenceEndings.contains(ending),
        index < words.count - 1
      {
        flush()
      }
    }
    flush()
    return segments
  }
}
