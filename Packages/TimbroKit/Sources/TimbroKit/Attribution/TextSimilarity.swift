import Foundation

/// O quanto o texto da legenda parece com o da fala, de 0 a 1 (especificação, seção 9, passo 2).
///
/// Compara pares de palavras seguidas, sem caixa, acento, pontuação nem o "s" do plural, e divide o
/// que os dois textos têm em comum pelos pares do texto **menor**. Assim um texto que é pedaço do
/// outro vale 1, qualquer que seja o tamanho do outro: na reunião real de 02/12 a legenda chegava em
/// blocos de até 500 caracteres contra falas curtas, e falas de 90 s contra legendas de uma frase.
/// Pares de palavras, e não de letras, para uma fala longa não "conter" qualquer legenda só por ter
/// as mesmas letras.
///
/// Textos curtos demais para ter pares suficientes (uma ou duas palavras) usam o coeficiente de
/// Sørensen–Dice sobre pares de letras, que não deixa uma palavra solta casar com uma frase inteira.
enum TextSimilarity {
  /// Pares de palavras que o texto menor precisa ter para a comparação por palavras valer.
  static let minimumWordPairs = 3

  static func score(_ first: String, _ second: String) -> Double {
    let left = wordPairs(of: first)
    let right = wordPairs(of: second)
    let smaller = min(left.values.reduce(0, +), right.values.reduce(0, +))
    guard smaller >= minimumWordPairs else { return letterDice(first, second) }
    var shared = 0
    for (pair, count) in left { shared += min(count, right[pair] ?? 0) }
    return Double(shared) / Double(smaller)
  }

  // MARK: Palavras

  /// As palavras do texto como são comparadas: minúsculas, sem acento, pontuação nem o "s" do plural.
  static func words(of text: String) -> [Substring] {
    normalized(text).split(separator: " ").map(stem)
  }

  private static func wordPairs(of text: String) -> [String: Int] {
    let words = words(of: text)
    guard words.count >= 2 else { return [:] }
    var counts: [String: Int] = [:]
    for (first, second) in zip(words, words.dropFirst()) {
      counts["\(first) \(second)", default: 0] += 1
    }
    return counts
  }

  /// Tira o "s" final de palavras com mais de 3 letras: o motor e a legenda divergem muito em plural.
  private static func stem(_ word: Substring) -> Substring {
    word.count > 3 && word.hasSuffix("s") ? word.dropLast() : word
  }

  // MARK: Letras

  private static func letterDice(_ first: String, _ second: String) -> Double {
    let left = letterPairs(of: first)
    let right = letterPairs(of: second)
    let total = left.values.reduce(0, +) + right.values.reduce(0, +)
    guard total > 0 else { return 0 }
    var shared = 0
    for (pair, count) in left { shared += min(count, right[pair] ?? 0) }
    return Double(2 * shared) / Double(total)
  }

  private static func letterPairs(of text: String) -> [String: Int] {
    let letters = Array(normalized(text))
    guard letters.count >= 2 else { return [:] }
    var counts: [String: Int] = [:]
    for (first, second) in zip(letters, letters.dropFirst()) {
      counts["\(first)\(second)", default: 0] += 1
    }
    return counts
  }

  /// Minúsculas, sem acento, só letras e números, com um espaço entre as palavras.
  private static func normalized(_ text: String) -> String {
    let folded = text.folding(
      options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "pt-BR"))
    let kept = folded.map { $0.isLetter || $0.isNumber ? $0 : " " }
    return String(kept).split(separator: " ").joined(separator: " ")
  }
}
