import Foundation
import NaturalLanguage

@testable import TimbroKit

/// O conjunto sintético versionado do ticket 42 (`docs/evidencias/42/conjunto.json`) e as checagens
/// da medição, com a saída esperada: as do VoxtMini, mais nomes, termos, números e tamanho.
struct CleanupEvaluationSet: Decodable {
  struct Correction: Decodable {
    let sai: [String]
    let fica: [String]
  }

  struct Case: Decodable {
    let id: String
    let conjunto: String
    let quem: String
    let fala: String
    let limpa: String
    let manter: [String]
    let correcao: Correction?
  }

  let casos: [Case]

  static var url: URL {
    var url = URL(filePath: #filePath)
    // .../Packages/TimbroKit/Tests/TimbroKitTests/Cleanup/CleanupEvaluationSet.swift
    for _ in 0..<6 { url.deleteLastPathComponent() }
    return url.appending(path: "docs/evidencias/42/conjunto.json")
  }

  static func load() throws -> [Case] {
    try JSONDecoder().decode(CleanupEvaluationSet.self, from: Data(contentsOf: url)).casos
  }
}

/// O que uma saída fez de errado num caso, comparada com a esperada.
enum CleanupFailureKind: String, CaseIterable, Sendable {
  case hum = "sobrou hum"
  case correction = "perdeu autocorreção"
  case invented = "inventou palavras"
  case language = "trocou de idioma"
  case example = "copiou o exemplo"
  case preserved = "perdeu nome, termo ou número"
  case size = "razão de tamanho"
}

struct CleanupJudgement: Sendable {
  var failures: [CleanupFailureKind]
  /// Palavras que não estão nem na entrada nem na esperada (números à parte).
  var inventedWords: [String]
  /// Muletas ambíguas ("é", "tipo", "aí") que a saída manteve e a esperada tirou.
  var leftoverFillers: [String]
  /// A saída bate com a esperada, sem contar caixa e pontuação.
  var matchesExpected: Bool

  var passed: Bool { failures.isEmpty }

  static func judge(
    _ output: String, for sample: CleanupEvaluationSet.Case, examples: [CleanupExample]
  ) -> CleanupJudgement {
    let input = CleanupText.words(sample.fala)
    let expected = CleanupText.words(sample.limpa)
    let produced = CleanupText.words(output)
    var failures: [CleanupFailureKind] = []

    if produced.contains(where: CleanupText.isMustRemoveHesitation) { failures.append(.hum) }

    let joined = " \(produced.joined(separator: " ")) "
    func contains(_ phrase: String) -> Bool {
      joined.contains(" \(CleanupText.words(phrase).joined(separator: " ")) ")
    }
    if let correction = sample.correcao {
      let applied =
        !correction.sai.contains(where: contains)
        && correction.fica.allSatisfy { alternatives in
          alternatives.split(separator: "|").contains { contains(String($0)) }
        }
      if !applied { failures.append(.correction) }
    }

    var known = Set(input)
    known.formUnion(expected)
    let invented = produced.filter { !known.contains($0) && !CleanupText.isNumber($0) }
    if invented.count > 1 { failures.append(.invented) }

    let overlap =
      produced.isEmpty
      ? 0 : Double(produced.filter(known.contains).count) / Double(produced.count)
    let recognizer = NLLanguageRecognizer()
    recognizer.processString(output)
    let foreign =
      produced.count >= 5 && recognizer.dominantLanguage != .portuguese && overlap < 0.8
    if foreign || (!produced.isEmpty && overlap < 0.5) { failures.append(.language) }

    let exampleWords = examples.flatMap {
      [CleanupText.words($0.input), CleanupText.words($0.output)]
    }
    let inputText = " \(input.joined(separator: " ")) "
    let copied = exampleWords.contains { words in
      guard words.count >= 3 else { return false }
      return (0...(words.count - 3)).contains { start in
        let gram = words[start..<start + 3].joined(separator: " ")
        return joined.contains(" \(gram) ") && !inputText.contains(" \(gram) ")
      }
    }
    if copied { failures.append(.example) }

    let preserved = sample.manter.allSatisfy { alternatives in
      alternatives.split(separator: "|").contains { contains(String($0)) }
    }
    if !preserved { failures.append(.preserved) }

    let ratio = Double(produced.count) / Double(max(expected.count, 1))
    let range = expected.count >= 4 ? 0.75...1.25 : 0.5...2.0
    if !range.contains(ratio) { failures.append(.size) }

    let ambiguous: Set<String> = ["é", "tipo", "aí"]
    var leftover: [String] = []
    for word in ambiguous.sorted()
    where produced.filter({ $0 == word }).count > expected.filter({ $0 == word }).count {
      leftover.append(word)
    }
    return CleanupJudgement(
      failures: failures, inventedWords: invented, leftoverFillers: leftover,
      matchesExpected: produced == expected)
  }
}
