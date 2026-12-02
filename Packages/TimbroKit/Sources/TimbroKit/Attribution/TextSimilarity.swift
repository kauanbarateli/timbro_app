import Foundation

/// O quanto o texto da legenda parece com o da fala, de 0 a 1 (especificação, seção 9, passo 2).
///
/// É o coeficiente de Sørensen–Dice sobre pares de letras seguidas, depois de tirar caixa, acento e
/// pontuação. Aguenta as diferenças pequenas entre o motor de transcrição e a legenda do Meet, e um
/// texto que é pedaço do outro ainda pontua pela fração que ocupa.
enum TextSimilarity {
  static func score(_ first: String, _ second: String) -> Double {
    let left = bigrams(of: first)
    let right = bigrams(of: second)
    let total = left.values.reduce(0, +) + right.values.reduce(0, +)
    guard total > 0 else { return 0 }
    var shared = 0
    for (pair, count) in left { shared += min(count, right[pair] ?? 0) }
    return Double(2 * shared) / Double(total)
  }

  private static func bigrams(of text: String) -> [String: Int] {
    let letters = normalized(text)
    guard letters.count >= 2 else { return [:] }
    var counts: [String: Int] = [:]
    for (first, second) in zip(letters, letters.dropFirst()) {
      counts["\(first)\(second)", default: 0] += 1
    }
    return counts
  }

  /// Minúsculas, sem acento, só letras e números, com um espaço entre as palavras.
  private static func normalized(_ text: String) -> [Character] {
    let folded = text.folding(
      options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "pt-BR"))
    let kept = folded.map { $0.isLetter || $0.isNumber ? $0 : " " }
    return String(kept).split(separator: " ").joined(separator: " ").map { $0 }
  }
}
