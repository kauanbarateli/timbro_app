import Foundation

@testable import TimbroKit

/// Erros de palavra de uma hipótese contra a referência, com a normalização da avaliação.
struct EvalWER: Codable, Equatable, Sendable {
  var substitutions = 0
  var deletions = 0
  var insertions = 0
  var referenceWords = 0

  var errors: Int { substitutions + deletions + insertions }
  var rate: Double {
    referenceWords == 0 ? (insertions == 0 ? 0 : 1) : Double(errors) / Double(referenceWords)
  }

  static func score(reference: String, hypothesis: String) -> EvalWER {
    compute(EvalNormalizer.words(reference), EvalNormalizer.words(hypothesis))
  }

  static func + (a: EvalWER, b: EvalWER) -> EvalWER {
    EvalWER(
      substitutions: a.substitutions + b.substitutions, deletions: a.deletions + b.deletions,
      insertions: a.insertions + b.insertions, referenceWords: a.referenceWords + b.referenceWords)
  }

  private static func compute(_ reference: [String], _ hypothesis: [String]) -> EvalWER {
    let n = reference.count
    let m = hypothesis.count
    if n == 0 { return EvalWER(insertions: m) }
    if m == 0 { return EvalWER(deletions: n, referenceWords: n) }
    let width = m + 1
    var cost = [Int32](repeating: 0, count: (n + 1) * width)
    for i in 0...n { cost[i * width] = Int32(i) }
    for j in 0...m { cost[j] = Int32(j) }
    for i in 1...n {
      for j in 1...m {
        let same: Int32 = reference[i - 1] == hypothesis[j - 1] ? 0 : 1
        cost[i * width + j] = min(
          cost[(i - 1) * width + j - 1] + same, cost[(i - 1) * width + j] + 1,
          cost[i * width + j - 1] + 1)
      }
    }
    var result = EvalWER(referenceWords: n)
    var i = n
    var j = m
    while i > 0 || j > 0 {
      let same: Int32 = i > 0 && j > 0 && reference[i - 1] == hypothesis[j - 1] ? 0 : 1
      if i > 0, j > 0, cost[i * width + j] == cost[(i - 1) * width + j - 1] + same {
        result.substitutions += Int(same)
        i -= 1
        j -= 1
      } else if i > 0, cost[i * width + j] == cost[(i - 1) * width + j] + 1 {
        result.deletions += 1
        i -= 1
      } else {
        result.insertions += 1
        j -= 1
      }
    }
    return result
  }
}

/// Quantas vezes os termos da lista saíram escritos certo, e quantas entraram sem ter sido ditos.
/// Um termo de várias palavras conta palavra por palavra. Maiúsculas não contam; o acento conta,
/// e a segunda contagem o ignora.
struct EvalTermTally: Codable, Equatable, Sendable {
  var spoken = 0
  var hits = 0
  var hitsIgnoringAccents = 0
  /// Palavras da lista que aparecem mais vezes na hipótese do que na referência.
  var excess = 0

  static func words(of terms: [String]) -> [String] {
    var seen: Set<String> = []
    return terms.flatMap(EvalNormalizer.plainWords).filter { seen.insert($0).inserted }
  }

  mutating func add(reference: String, hypothesis: String, terms: [String], list: [String]) {
    let ref = Self.count(EvalNormalizer.plainWords(reference))
    let hyp = Self.count(EvalNormalizer.plainWords(hypothesis))
    let flatRef = Self.count(EvalNormalizer.plainWords(reference).map(Self.flat))
    let flatHyp = Self.count(EvalNormalizer.plainWords(hypothesis).map(Self.flat))
    for word in Self.words(of: terms) {
      let expected = ref[word] ?? 0
      spoken += expected
      hits += min(expected, hyp[word] ?? 0)
      hitsIgnoringAccents += min(flatRef[Self.flat(word)] ?? 0, flatHyp[Self.flat(word)] ?? 0)
    }
    for word in Self.words(of: list) {
      excess += max(0, (flatHyp[Self.flat(word)] ?? 0) - (flatRef[Self.flat(word)] ?? 0))
    }
  }

  static func + (a: EvalTermTally, b: EvalTermTally) -> EvalTermTally {
    EvalTermTally(
      spoken: a.spoken + b.spoken, hits: a.hits + b.hits,
      hitsIgnoringAccents: a.hitsIgnoringAccents + b.hitsIgnoringAccents,
      excess: a.excess + b.excess)
  }

  private static func flat(_ word: String) -> String {
    word.folding(options: .diacriticInsensitive, locale: Locale(identifier: "pt_BR"))
  }

  private static func count(_ words: [String]) -> [String: Int] {
    words.reduce(into: [:]) { $0[$1, default: 0] += 1 }
  }
}

/// Falas da verdade atribuídas à faixa certa (Você ou um participante) e à voz certa, no documento
/// que a montagem do app produz. Cada fala vale a voz que mais a cobre no tempo; quem fala junto na
/// verdade (fala dupla) não conta. Cada pessoa da reunião casa com um participante só, do jeito que
/// mais acerta.
struct EvalSpeakerScore: Codable, Equatable, Sendable {
  var turns = 0
  var rightTrack = 0
  var rightVoice = 0
  /// Participantes que a montagem criou contra pessoas que falaram na reunião.
  var participants = 0
  var people = 0

  init() {}

  init(truth: [EvalTurn], document: SessionDocument) {
    turns = truth.count
    let remote = truth.filter { $0.faixa == .meeting }
    let names = Array(Set(remote.map(\.quem))).sorted()
    let groups = Array(
      Set(document.utterances.map(\.speakerID.rawValue).filter { $0 != "voce" })
    ).sorted()
    people = names.count
    participants = groups.count

    func overlaps(_ turn: EvalTurn) -> [String: Double] {
      var covered: [String: Double] = [:]
      for utterance in document.utterances {
        let overlap = min(turn.fim, utterance.end) - max(turn.inicio, utterance.start)
        if overlap > 0 { covered[utterance.speakerID.rawValue, default: 0] += overlap }
      }
      return covered
    }
    let covered = truth.map(overlaps)

    var shared: [String: [String: Double]] = [:]
    for (turn, cover) in zip(truth, covered) where turn.faixa == .meeting {
      for (group, seconds) in cover where group != "voce" {
        shared[turn.quem, default: [:]][group, default: 0] += seconds
      }
    }
    var mapping = Self.assignment(of: names, to: groups, scores: shared)
    for turn in truth where turn.faixa == .microphone { mapping[turn.quem] = "voce" }

    for (turn, cover) in zip(truth, covered) {
      let together = Set(
        truth.filter {
          $0.quem != turn.quem && min(turn.fim, $0.fim) - max(turn.inicio, $0.inicio) > 0.25
        }.compactMap { mapping[$0.quem] })
      let candidates = cover.filter { !together.contains($0.key) }
      guard
        let dominant = candidates.max(by: { ($0.value, $1.key) < ($1.value, $0.key) })?.key
      else { continue }
      if (dominant == "voce") == (turn.faixa == .microphone) { rightTrack += 1 }
      if dominant == mapping[turn.quem] { rightVoice += 1 }
    }
  }

  static func + (a: EvalSpeakerScore, b: EvalSpeakerScore) -> EvalSpeakerScore {
    var sum = EvalSpeakerScore()
    sum.turns = a.turns + b.turns
    sum.rightTrack = a.rightTrack + b.rightTrack
    sum.rightVoice = a.rightVoice + b.rightVoice
    sum.participants = a.participants + b.participants
    sum.people = a.people + b.people
    return sum
  }

  /// A correspondência um a um que soma mais tempo em comum. Poucas pessoas: vale testar todas.
  private static func assignment(
    of people: [String], to groups: [String], scores: [String: [String: Double]]
  ) -> [String: String] {
    var best: (total: Double, mapping: [String: String]) = (-1, [:])
    var current: [String: String] = [:]
    var used: Set<String> = []
    func search(_ index: Int, _ total: Double) {
      guard index < people.count else {
        if total > best.total { best = (total, current) }
        return
      }
      let person = people[index]
      let own = (scores[person] ?? [:]).sorted { ($0.value, $1.key) > ($1.value, $0.key) }
      // Só os grupos que cobrem a pessoa, para a busca não crescer com os grupos que sobram.
      for (group, seconds) in own.prefix(5) where groups.contains(group) && !used.contains(group) {
        used.insert(group)
        current[person] = group
        search(index + 1, total + seconds)
        current[person] = nil
        used.remove(group)
      }
      search(index + 1, total)
    }
    search(0, 0)
    return best.mapping
  }
}
