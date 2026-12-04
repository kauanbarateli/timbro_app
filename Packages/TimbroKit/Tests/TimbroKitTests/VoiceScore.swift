import Foundation

@testable import TimbroKit

/// Um turno da verdade de uma faixa sintética.
struct TruthTurn: Decodable {
  var turno: Int
  var pessoa: String
  var inicio: Double
  var fim: Double
}

/// A régua do ticket 09, a mesma de `spikes/engines` (`DiarizationScorer`): a fração do tempo em que
/// uma pessoa fala sozinha que caiu no grupo dela, com a correspondência um a um entre pessoas e
/// grupos que mais acerta. Quadros de 10 ms.
struct VoiceScore: Equatable {
  var people: Int
  var groups: Int
  /// Grupos com pelo menos 1 s de fala.
  var groupsOverOneSecond: Int
  var speechSeconds: Double
  var correctSeconds: Double
  var correct: Double { speechSeconds == 0 ? 0 : correctSeconds / speechSeconds }

  init(truth: [TruthTurn], turns: [VoiceTurn]) {
    let step = 0.01
    let end = max(truth.map(\.fim).max() ?? 0, turns.map(\.end).max() ?? 0)
    let count = Int((end / step).rounded(.up))
    func frames(_ start: Double, _ finish: Double) -> Range<Int> {
      let first = max(0, Int((start / step - 0.5).rounded(.up)))
      let last = min(count, Int((finish / step - 0.5).rounded(.up)))
      return first..<max(first, last)
    }
    let names = Array(Set(truth.map(\.pessoa))).sorted()
    let labels = Array(Set(turns.map(\.group))).sorted()
    // Quem fala em cada quadro: um bit por pessoa.
    var speakers = [UInt64](repeating: 0, count: count)
    for turn in truth {
      let bit: UInt64 = 1 << UInt64(names.firstIndex(of: turn.pessoa)!)
      for frame in frames(turn.inicio, turn.fim) { speakers[frame] |= bit }
    }
    var group = [Int](repeating: -1, count: count)
    for turn in turns {
      let index = labels.firstIndex(of: turn.group)!
      for frame in frames(turn.start, turn.end) { group[frame] = index }
    }
    var confusion = [[Double]](
      repeating: [Double](repeating: 0, count: names.count), count: labels.count)
    var speech = 0.0
    for frame in 0..<count where speakers[frame].nonzeroBitCount == 1 {
      speech += step
      if group[frame] >= 0 { confusion[group[frame]][speakers[frame].trailingZeroBitCount] += step }
    }
    // Melhor correspondência: cada grupo vira no máximo uma pessoa, e cada pessoa usa um grupo só.
    var best = [Double](repeating: -1, count: 1 << names.count)
    best[0] = 0
    for row in confusion {
      var next = best
      for mask in best.indices where best[mask] >= 0 {
        for person in names.indices where mask & (1 << person) == 0 {
          let used = mask | (1 << person)
          next[used] = max(next[used], best[mask] + row[person])
        }
      }
      best = next
    }
    var spoken: [String: Double] = [:]
    for turn in turns { spoken[turn.group, default: 0] += max(0, turn.end - turn.start) }
    people = names.count
    groups = labels.count
    groupsOverOneSecond = spoken.values.filter { $0 >= 1 }.count
    speechSeconds = speech
    correctSeconds = best.max() ?? 0
  }
}
