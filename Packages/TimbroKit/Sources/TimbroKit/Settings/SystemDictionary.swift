import AppKit

/// As palavras que o corretor do Mac conhece, para o **ouvido como** (ticket 37) não trocar uma
/// palavra comum: "cara" apareceria em quase toda reunião.
public enum SystemDictionary {
  /// A palavra, em minúsculas, é do dicionário do idioma. Um nome próprio só passa com maiúscula, e
  /// por isso não conta, assim como o que a pessoa ensinou ao corretor. Sem dicionário do idioma,
  /// nenhuma palavra conta.
  @MainActor
  public static func isCommonWord(_ word: String, language: Locale) -> Bool {
    let checker = NSSpellChecker.shared
    guard let dictionary = dictionary(for: language, available: checker.availableLanguages) else {
      return false
    }
    let lowercased = word.lowercased()
    guard !checker.hasLearnedWord(lowercased), !checker.hasLearnedWord(word) else { return false }
    return checker.checkSpelling(
      of: lowercased, startingAt: 0, language: dictionary, wrap: false,
      inSpellDocumentWithTag: 0, wordCount: nil
    ).location == NSNotFound
  }

  /// O nome do dicionário do corretor para o idioma: `pt_BR`, ou só `en`.
  static func dictionary(for language: Locale, available: [String]) -> String? {
    guard let code = language.language.languageCode?.identifier else { return nil }
    let regional = language.region.map { "\(code)_\($0.identifier)" }
    if let regional, available.contains(regional) { return regional }
    return available.first { $0 == code } ?? available.first { $0.hasPrefix("\(code)_") }
  }
}
