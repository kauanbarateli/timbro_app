import FluidAudio
import Foundation

/// Do Parakeet, que devolve uma sequência de palavras com o tempo de cada uma, para os trechos que
/// o `DocumentBuilder` aceita (`Segment`, com `words`). Quebra por três razões, nesta ordem de
/// importância: o fim de uma frase, uma pausa e o tamanho. Trechos curtos deixam a montagem pôr
/// cada um na voz certa; trechos seguidos da mesma voz voltam a ser unidos por ela.
struct ParakeetSegmenter: Sendable {
  /// Pausa entre uma palavra e a seguinte que fecha o trecho.
  var pause: TimeInterval = 0.8
  /// Duração máxima de um trecho. Um monólogo sem pontuação nem pausa não vira um trecho de minutos.
  var maximumDuration: TimeInterval = 30

  private static let sentenceEndings: Set<Character> = [".", "?", "!", "…"]

  func segments(from timings: [WordTiming]) -> [Segment] {
    let words =
      timings
      .map { (text: $0.word.trimmingCharacters(in: .whitespacesAndNewlines), timing: $0) }
      .filter { !$0.text.isEmpty && $0.timing.startTime.isFinite && $0.timing.endTime.isFinite }
      .sorted { $0.timing.startTime < $1.timing.startTime }

    var segments: [Segment] = []
    var current: [Segment.Word] = []

    func flush() {
      guard let first = current.first, let last = current.last else { return }
      let text = current.map(\.text).joined().trimmingCharacters(in: .whitespacesAndNewlines)
      segments.append(Segment(start: first.start, end: last.end, text: text, words: current))
      current = []
    }

    for (index, entry) in words.enumerated() {
      let timing = entry.timing
      // Fecha o trecho antes desta palavra se a pausa foi longa ou o trecho já ficou grande.
      if let last = current.last, let first = current.first {
        let gap = timing.startTime - last.end
        if gap >= pause || timing.endTime - first.start > maximumDuration { flush() }
      }
      current.append(
        Segment.Word(
          start: timing.startTime, end: max(timing.endTime, timing.startTime),
          // As palavras do `Segment` guardam o espaço que as acompanha: juntas, dão o texto.
          text: current.isEmpty ? entry.text : " " + entry.text))
      // Fecha o trecho depois de uma palavra que termina a frase.
      if let ending = entry.text.last, Self.sentenceEndings.contains(ending),
        index < words.count - 1
      {
        flush()
      }
    }
    flush()
    return segments
  }
}
