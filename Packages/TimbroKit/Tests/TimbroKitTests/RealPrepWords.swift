import Foundation

@testable import TimbroKit

/// As palavras de uma transcrição com o seu tempo, para as medidas do preparo (tickets 39 e 41).
struct PrepWord: Equatable {
  var text: String
  var start: Double
  var end: Double
}

enum PrepWords {
  /// As palavras normalizadas como no WER, cada uma com o tempo da palavra do motor.
  static func timed(_ segments: [Segment]) -> [PrepWord] {
    segments.flatMap { segment -> [PrepWord] in
      let words =
        segment.words.isEmpty
        ? [Segment.Word(start: segment.start, end: segment.end, text: segment.text)] : segment.words
      return words.flatMap { word in
        RealParakeetSupport.words(word.text).map {
          PrepWord(text: $0, start: word.start, end: word.end)
        }
      }
    }
  }

  /// Os pares de índices de uma maior subsequência comum.
  static func matches(_ first: [String], _ second: [String]) -> [(Int, Int)] {
    guard !first.isEmpty, !second.isEmpty else { return [] }
    var length = [[Int32]](
      repeating: [Int32](repeating: 0, count: second.count + 1), count: first.count + 1)
    for i in stride(from: first.count - 1, through: 0, by: -1) {
      for j in stride(from: second.count - 1, through: 0, by: -1) {
        length[i][j] =
          first[i] == second[j] ? length[i + 1][j + 1] + 1 : max(length[i + 1][j], length[i][j + 1])
      }
    }
    var pairs: [(Int, Int)] = []
    var i = 0
    var j = 0
    while i < first.count, j < second.count {
      if first[i] == second[j] {
        pairs.append((i, j))
        i += 1
        j += 1
      } else if length[i + 1][j] >= length[i][j + 1] {
        i += 1
      } else {
        j += 1
      }
    }
    return pairs
  }

  static func percentile(_ values: [Double], _ fraction: Double) -> Double {
    guard !values.isEmpty else { return 0 }
    let sorted = values.sorted()
    return sorted[min(sorted.count - 1, Int((Double(sorted.count) * fraction).rounded(.up)) - 1)]
  }
}
