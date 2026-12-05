import Foundation

/// Uma palavra de uma fala, sem a pontuação das pontas, com o que a guarda precisa saber dela.
public struct CleanupToken: Equatable, Sendable {
  /// A palavra em minúsculas, com acentos: é a que se compara.
  public let word: String
  /// A pontuação depois da palavra ("," de "terça,").
  public var trailing: String
  /// Começa uma frase: a primeira, ou a que vem depois de ".", "?", "!" ou "…".
  public let startsSentence: Bool
  public let isCapitalized: Bool

  /// Um nome próprio provável: maiúscula no meio da frase.
  public var isMidSentenceName: Bool { isCapitalized && !startsSentence }
  public var endsSentence: Bool { trailing.contains { ".?!…".contains($0) } }
}

/// A leitura de uma fala em palavras, e as listas de que a guarda e a medição precisam.
public enum CleanupText {
  private static let locale = Locale(identifier: "pt_BR")
  private static let punctuation = CharacterSet(charactersIn: ".,;:!?…\"'“”‘’«»()[]{}—–-")

  public static func tokens(_ text: String) -> [CleanupToken] {
    var tokens: [CleanupToken] = []
    for piece in text.split(whereSeparator: \.isWhitespace) {
      var scalars = Substring(piece).unicodeScalars
      while let first = scalars.first, punctuation.contains(first) { scalars.removeFirst() }
      var trailing = ""
      while let last = scalars.last, punctuation.contains(last) {
        trailing = String(Character(last)) + trailing
        scalars.removeLast()
      }
      let bare = String(scalars)
      if bare.isEmpty {
        if !tokens.isEmpty { tokens[tokens.count - 1].trailing += String(piece) }
        continue
      }
      tokens.append(
        CleanupToken(
          word: bare.lowercased(with: locale), trailing: trailing,
          startsSentence: tokens.last?.endsSentence ?? true,
          isCapitalized: bare.first?.isUppercase ?? false))
    }
    return tokens
  }

  public static func words(_ text: String) -> [String] { tokens(text).map(\.word) }

  /// Hesitações que nunca são conteúdo: se sobram, a limpeza falhou.
  private static let mustRemove: Set<String> = [
    "hum", "humm", "hummm", "hm", "hmm", "hmmm", "uhm", "uhmm", "ahn", "ahm", "hã", "né", "éé",
    "ééé",
  ]
  /// Podem sair de qualquer lugar.
  private static let alwaysDeletable: Set<String> = mustRemove.union(["ah", "eh", "ehh", "uh"])
  /// Podem ser muleta ou conteúdo ("tipo de contrato"): só saem sem custo quando a pontuação as
  /// separa do resto.
  private static let setOffDeletable: Set<String> = [
    "é", "tipo", "aí", "assim", "sabe", "então", "tá", "certo", "bom", "bem", "olha", "enfim",
  ]
  private static let negations: Set<String> = [
    "não", "nunca", "nem", "sem", "nenhum", "nenhuma", "jamais", "ninguém", "nada", "tampouco",
  ]
  private static let numberWords: Set<String> = [
    "zero", "dois", "duas", "três", "quatro", "cinco", "seis", "sete", "oito", "nove", "dez",
    "onze", "doze", "treze", "catorze", "quatorze", "quinze", "dezesseis", "dezessete", "dezoito",
    "dezenove", "vinte", "trinta", "quarenta", "cinquenta", "sessenta", "setenta", "oitenta",
    "noventa", "cem", "cento", "duzentos", "duzentas", "trezentos", "trezentas", "quatrocentos",
    "quatrocentas", "quinhentos", "quinhentas", "seiscentos", "seiscentas", "setecentos",
    "setecentas", "oitocentos", "oitocentas", "novecentos", "novecentas", "mil", "milhão",
    "milhões", "bilhão", "bilhões",
  ]
  /// Palavras de ligação: uma delas a mais não muda o sentido o bastante para recusar o trecho.
  private static let functionWords: Set<String> = [
    "a", "à", "o", "as", "às", "os", "um", "uma", "de", "do", "da", "dos", "das", "em", "no", "na",
    "nos", "nas", "ao", "aos", "e", "que", "com", "por", "pelo", "pela", "para", "pra", "pro",
  ]

  public static func isMustRemoveHesitation(_ word: String) -> Bool { mustRemove.contains(word) }
  public static func isAlwaysDeletable(_ word: String) -> Bool { alwaysDeletable.contains(word) }
  public static func isSetOffDeletable(_ word: String) -> Bool { setOffDeletable.contains(word) }
  public static func isNegation(_ word: String) -> Bool { negations.contains(word) }
  public static func isFunctionWord(_ word: String) -> Bool { functionWords.contains(word) }

  /// Com algarismo ou escrito por extenso. "um" e "uma" ficam de fora: quase sempre são artigos.
  public static func isNumber(_ word: String) -> Bool {
    numberWords.contains(word) || word.unicodeScalars.contains { ("0"..."9").contains($0) }
  }

  /// A mesma palavra escrita com outro acento ("esta" e "está").
  public static func isSpellingVariant(_ word: String, of other: String) -> Bool {
    word != other
      && word.folding(options: .diacriticInsensitive, locale: locale)
        == other.folding(options: .diacriticInsensitive, locale: locale)
  }

  private static func isFillerCandidate(_ word: String) -> Bool {
    alwaysDeletable.contains(word) || setOffDeletable.contains(word)
  }

  /// Quais posições são muleta que pode sair sem custo: as sempre apagáveis, e as outras quando a
  /// pontuação as separa dos dois lados, também em cadeia ("Tipo assim,"). "A resposta é, sim"
  /// não é muleta: antes de "é" não há pontuação.
  public static func deletableFillers(in tokens: [CleanupToken]) -> [Bool] {
    var result = tokens.map { alwaysDeletable.contains($0.word) }
    var start = 0
    while start < tokens.count {
      guard isFillerCandidate(tokens[start].word) else {
        start += 1
        continue
      }
      var end = start
      while tokens[end].trailing.isEmpty, end + 1 < tokens.count,
        isFillerCandidate(tokens[end + 1].word)
      {
        end += 1
      }
      let opens =
        start == 0 || tokens[start].startsSentence || !tokens[start - 1].trailing.isEmpty
      let closes = end == tokens.count - 1 || !tokens[end].trailing.isEmpty
      if opens && closes {
        for index in start...end { result[index] = true }
      }
      start = end + 1
    }
    return result
  }
}
