import Foundation

/// O que reprova a limpeza de um trecho. As checagens são as da medição (ticket 42), sem a saída
/// esperada: só se pode apagar muleta, gagueira e o que uma autocorreção descartou.
public enum CleanupIssue: String, CaseIterable, Sendable {
  case empty
  /// Sobrou "hum", "né" e afins.
  case leftoverHesitation
  /// Apagou o aviso da autocorreção sem tirar o que ela descartou, ou tirou o lado errado.
  case lostCorrection
  /// Acrescentou ou trocou palavras, inclusive número, nome ou negação.
  case inventedWords
  case lostNegation
  case lostNumber
  case lostName
  /// Apagou mais do que muletas.
  case removedContent
  case changedQuestion
  /// Trouxe um trecho do exemplo do pedido.
  case copiedExample
}

/// A conferência de cada trecho, sem modelo: compara as palavras do texto reconhecido com as do
/// limpo. Um trecho reprovado fica como foi reconhecido.
public struct CleanupGuard: Sendable {
  private let vocabulary: [[String]]
  private let examples: [[String]]

  public init(vocabulary: [String] = [], examples: [CleanupExample] = []) {
    self.vocabulary = vocabulary.map(CleanupText.words).filter { !$0.isEmpty }
    self.examples = examples.map { CleanupText.words($0.output) }
  }

  public func issues(original: String, cleaned: String) -> [CleanupIssue] {
    let source = CleanupText.tokens(original)
    let result = CleanupText.tokens(cleaned)
    guard !result.isEmpty else { return [.empty] }

    var found: Set<CleanupIssue> = []
    if result.contains(where: { CleanupText.isMustRemoveHesitation($0.word) }) {
      found.insert(.leftoverHesitation)
    }
    if copiesExample(result, from: source) { found.insert(.copiedExample) }
    if changesQuestion(source, result) { found.insert(.changedQuestion) }

    var review = Review(source: source, result: result, vocabulary: vocabulary)
    for hunk in Self.hunks(source.map(\.word), result.map(\.word)) {
      review.check(deleted: hunk.deleted, inserted: hunk.inserted)
    }
    found.formUnion(review.issues)
    if review.unexplained > (source.count >= 6 ? 1 : 0) { found.insert(.removedContent) }
    return CleanupIssue.allCases.filter(found.contains)
  }

  private func copiesExample(_ result: [CleanupToken], from source: [CleanupToken]) -> Bool {
    let text = " " + result.map(\.word).joined(separator: " ") + " "
    let original = " " + source.map(\.word).joined(separator: " ") + " "
    return examples.contains { words in
      guard words.count >= 3 else { return false }
      return (0...(words.count - 3)).contains { start in
        let gram = " " + words[start..<start + 3].joined(separator: " ") + " "
        return text.contains(gram) && !original.contains(gram)
      }
    }
  }

  /// A pergunta não vira afirmação (a de "né?" e "sabe?" pode) nem o contrário.
  private func changesQuestion(_ source: [CleanupToken], _ result: [CleanupToken]) -> Bool {
    let tags: Set<String> = ["né", "sabe", "tá", "certo", "entendeu", "viu"]
    let asked = source.filter { $0.trailing.contains("?") }
    let required = asked.filter { !tags.contains($0.word) }.count
    let kept = result.filter { $0.trailing.contains("?") }.count
    return kept < required || kept > asked.count
  }

  private struct Hunk {
    var deleted: Range<Int>
    var inserted: Range<Int>
  }

  /// Os trechos que diferem, pela maior subsequência comum. Em empate, casa a última ocorrência:
  /// em "dois mil, ou melhor, três mil", o "mil" que fica é o segundo.
  private static func hunks(_ source: [String], _ result: [String]) -> [Hunk] {
    let rows = source.count
    let columns = result.count
    var length = [[Int]](repeating: [Int](repeating: 0, count: columns + 1), count: rows + 1)
    for i in 0..<rows {
      for j in 0..<columns {
        length[i + 1][j + 1] =
          source[i] == result[j]
          ? length[i][j] + 1 : max(length[i][j + 1], length[i + 1][j])
      }
    }
    var matches: [(Int, Int)] = []
    var i = rows
    var j = columns
    while i > 0 && j > 0 {
      if source[i - 1] == result[j - 1] {
        matches.append((i - 1, j - 1))
        i -= 1
        j -= 1
      } else if length[i - 1][j] >= length[i][j - 1] {
        i -= 1
      } else {
        j -= 1
      }
    }
    var hunks: [Hunk] = []
    var previous = (-1, -1)
    for match in matches.reversed() + [(rows, columns)] {
      let deleted = (previous.0 + 1)..<match.0
      let inserted = (previous.1 + 1)..<match.1
      if !deleted.isEmpty || !inserted.isEmpty {
        hunks.append(Hunk(deleted: deleted, inserted: inserted))
      }
      previous = match
    }
    return hunks
  }

  private struct Review {
    let source: [CleanupToken]
    let result: [CleanupToken]
    let free: [Bool]
    let termPositions: Set<Int>
    var issues: Set<CleanupIssue> = []
    var unexplained = 0
    private var insertedCount = 0

    init(source: [CleanupToken], result: [CleanupToken], vocabulary: [[String]]) {
      self.source = source
      self.result = result
      free = CleanupText.deletableFillers(in: source)
      var positions: Set<Int> = []
      let words = source.map(\.word)
      for term in vocabulary where term.count <= words.count {
        for start in 0...(words.count - term.count)
        where Array(words[start..<start + term.count]) == term {
          positions.formUnion(start..<start + term.count)
        }
      }
      termPositions = positions
    }

    mutating func check(deleted: Range<Int>, inserted: Range<Int>) {
      var remaining = deleted.filter { !free[$0] }
      for index in inserted {
        let token = result[index]
        insertedCount += 1
        if CleanupText.isNumber(token.word) || CleanupText.isNegation(token.word)
          || token.isMidSentenceName
        {
          issues.insert(.inventedWords)
        } else if let twin = remaining.firstIndex(where: {
          CleanupText.isSpellingVariant(token.word, of: source[$0].word)
        }) {
          remaining.remove(at: twin)
        } else if CleanupText.isFunctionWord(token.word) {
          if let twin = remaining.firstIndex(where: {
            CleanupText.isFunctionWord(source[$0].word)
          }) {
            remaining.remove(at: twin)
          }
        } else {
          issues.insert(.inventedWords)
        }
        if insertedCount > 1 { issues.insert(.inventedWords) }
      }
      guard !remaining.isEmpty else { return }
      if let correction = correction(in: remaining) {
        if !correction { issues.insert(.lostCorrection) }
        return
      }
      if isRepetition(remaining, around: deleted) { return }
      for index in remaining {
        let token = source[index]
        if CleanupText.isNegation(token.word) { issues.insert(.lostNegation) }
        if CleanupText.isNumber(token.word) { issues.insert(.lostNumber) }
        if token.isMidSentenceName || termPositions.contains(index) { issues.insert(.lostName) }
        unexplained += 1
      }
    }

    /// Onde começa um aviso de autocorreção em `index`, e quantas palavras ele ocupa.
    private func markerLength(at index: Int) -> Int? {
      let word = source[index].word
      let afterComma = index > 0 && !source[index - 1].trailing.isEmpty
      guard afterComma else { return nil }
      if word == "não", !source[index].trailing.isEmpty { return 1 }
      if ["aliás", "minto", "desculpa", "desculpe"].contains(word) { return 1 }
      if index + 1 < source.count {
        let next = source[index + 1].word
        if word == "quer" && next == "dizer" { return 2 }
        if word == "ou" && next == "melhor" { return 2 }
      }
      return nil
    }

    /// Se o apagado tem um aviso de autocorreção: `true` quando é uma troca bem feita (sai o que
    /// veio antes do aviso, fica o que vem depois), `false` quando algo se perdeu, `nil` quando
    /// não há aviso.
    private func correction(in remaining: [Int]) -> Bool? {
      guard let start = remaining.first(where: { markerLength(at: $0) != nil }),
        let length = markerLength(at: start)
      else { return nil }
      // "Eu não, eu não vou" é gagueira, não autocorreção.
      if length == 1, source[start].word == "não",
        isRepetition(remaining, around: remaining[0]..<(remaining[remaining.count - 1] + 1))
      {
        return nil
      }
      let before = remaining.filter { $0 < start }
      let after = remaining.filter { $0 >= start + length }
      guard (1...6).contains(before.count) else { return false }
      guard after.isEmpty else { return false }
      // Tem de sobrar a correção depois do aviso.
      return remaining[remaining.count - 1] < source.count - 1
    }

    /// O apagado repete o que vem logo depois ou logo antes: gagueira ou recomeço.
    private func isRepetition(_ remaining: [Int], around deleted: Range<Int>) -> Bool {
      let words = remaining.map { source[$0].word }
      let following = (deleted.upperBound..<source.count)
        .filter { !free[$0] }.prefix(words.count).map { source[$0].word }
      if Array(following) == words { return true }
      let preceding = (0..<deleted.lowerBound)
        .filter { !free[$0] }.suffix(words.count).map { source[$0].word }
      return Array(preceding) == words
    }
  }
}
