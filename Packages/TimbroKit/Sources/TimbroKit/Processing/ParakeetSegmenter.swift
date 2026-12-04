import FluidAudio
import Foundation

/// Do Parakeet, que devolve uma sequência de palavras com o tempo de cada uma, para os trechos que
/// o `DocumentBuilder` aceita. A quebra é a do `WordSegmenter`.
struct ParakeetSegmenter: Sendable {
  var words = WordSegmenter()

  func segments(from timings: [WordTiming]) -> [Segment] {
    words.segments(
      from: timings.map {
        WordSegmenter.Word(text: $0.word, start: $0.startTime, end: $0.endTime)
      })
  }
}
