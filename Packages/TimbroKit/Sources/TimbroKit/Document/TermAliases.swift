import Foundation

/// Um nome ou termo preferido, com as grafias que costumam sair no lugar dele (**ouvido como**,
/// ticket 37). A pessoa escreve `Auralink (ouvido como Or Link, Aura Link)`.
public struct PreferredTerm: Equatable, Sendable {
  public var term: String
  public var heardAs: [String]

  public init(term: String, heardAs: [String] = []) {
    self.term = term
    self.heardAs = heardAs
  }

  /// Lê um item da lista. Sem `(ouvido como …)`, o item inteiro é o termo. "Ouvida como" também
  /// vale, e o parêntese que falta fechar no fim não atrapalha quem está digitando.
  public init(entry: String) {
    let source = entry as NSString
    let matches = Self.heardAsGroup.matches(
      in: entry, range: NSRange(location: 0, length: source.length))
    guard !matches.isEmpty else {
      self.init(term: entry)
      return
    }
    var term = ""
    var aliases: [String] = []
    var end = 0
    for match in matches {
      term += source.substring(with: NSRange(location: end, length: match.range.location - end))
      term += " "
      aliases += source.substring(with: match.range(at: 1))
        .split(whereSeparator: { $0 == "," || $0 == ";" }).map(String.init)
      end = NSMaxRange(match.range)
    }
    term += source.substring(from: end)
    self.init(term: term, heardAs: aliases)
  }

  private static let heardAsGroup = try! NSRegularExpression(
    pattern: #"\(\s*ouvid[oa]\s+como(?![\p{L}\p{N}])\s*:?([^()]*)(?:\)|$)"#,
    options: [.caseInsensitive])
}

/// As trocas do **ouvido como** (ticket 37): depois de qualquer motor e antes de o documento ir para
/// o disco, cada grafia errada que a pessoa listou vira o termo, do jeito que ela o escreveu.
///
/// Só palavra inteira (um hífen, um apóstrofo, um ponto, um arroba ou uma barra entre letras juntam
/// a palavra à vizinha), sem diferença de maiúsculas, com os acentos contando e qualquer espaço
/// entre as palavras. O apelido mais longo ganha, um termo já escrito certo não muda, e um apelido
/// repetido em dois termos fica no primeiro. Uma grafia de uma palavra só que é palavra comum do
/// idioma não troca nada.
public struct TermAliases: Sendable {
  /// Uma grafia que a lista trouxe e que não troca nada, e por quê.
  public struct Ignored: Equatable, Sendable {
    public enum Reason: Equatable, Sendable {
      /// A grafia já é o próprio termo.
      case sameAsTerm
      /// A grafia é outro termo da lista, que fica como está.
      case anotherTerm(String)
      /// A grafia já é de um termo anterior.
      case takenBy(String)
      /// A grafia é uma palavra comum, que trocaria a conversa inteira.
      case commonWord
    }
    public var alias: String
    public var term: String
    public var reason: Reason
  }

  private struct Rule: Sendable {
    var expression: NSRegularExpression
    var term: String
  }

  private var rules: [Rule] = []
  private var terms: [Rule] = []
  public private(set) var ignored: [Ignored] = []

  @MainActor
  public init(instructions: LocalInstructions) {
    self.init(terms: instructions.preferredTerms) {
      SystemDictionary.isCommonWord($0, language: instructions.locale)
    }
  }

  /// `isCommonWord` diz se uma palavra solta é do vocabulário comum do idioma.
  public init(terms list: [PreferredTerm], isCommonWord: (String) -> Bool) {
    var owners: [String: String] = [:]
    for preferred in list { owners[Self.key(preferred.term)] = preferred.term }
    var taken: [String: String] = [:]
    for preferred in list {
      if let expression = Self.expression(preferred.term) {
        terms.append(Rule(expression: expression, term: preferred.term))
      }
      for alias in preferred.heardAs {
        let key = Self.key(alias)
        guard !key.isEmpty else { continue }
        let normalized = alias.precomposedStringWithCanonicalMapping
        if normalized == preferred.term.precomposedStringWithCanonicalMapping {
          ignored.append(Ignored(alias: alias, term: preferred.term, reason: .sameAsTerm))
        } else if let other = owners[key], Self.key(preferred.term) != key {
          ignored.append(Ignored(alias: alias, term: preferred.term, reason: .anotherTerm(other)))
        } else if let first = taken[key] {
          if first != preferred.term {
            ignored.append(Ignored(alias: alias, term: preferred.term, reason: .takenBy(first)))
          }
        } else if Self.isCommon(alias, unlike: preferred.term, isCommonWord) {
          ignored.append(Ignored(alias: alias, term: preferred.term, reason: .commonWord))
        } else if let expression = Self.expression(alias) {
          taken[key] = preferred.term
          rules.append(Rule(expression: expression, term: preferred.term))
        }
      }
    }
  }

  public var isEmpty: Bool { rules.isEmpty }
  /// Quantas grafias a lista troca.
  public var count: Int { rules.count }

  /// O texto com as trocas, e cada uma delas na ordem em que aparece.
  public func apply(to original: String) -> (text: String, replacements: [TermReplacement]) {
    guard !rules.isEmpty else { return (original, []) }
    let text = original.precomposedStringWithCanonicalMapping
    let source = text as NSString
    let all = NSRange(location: 0, length: source.length)
    let correct = terms.flatMap { rule in
      rule.expression.matches(in: text, range: all).map { ($0.range, rule.term) }
    }
    var candidates: [(range: NSRange, term: String, order: Int)] = []
    for (order, rule) in rules.enumerated() {
      for match in rule.expression.matches(in: text, range: all)
      where !Self.isProtected(match.range, for: rule.term, by: correct) {
        candidates.append((match.range, rule.term, order))
      }
    }
    // O mais longo primeiro; no empate, o que vem antes no texto e na lista.
    candidates.sort {
      ($1.range.length, $0.range.location, $0.order) < (
        $0.range.length, $1.range.location, $1.order
      )
    }
    var chosen: [(range: NSRange, term: String)] = []
    for candidate in candidates
    where !chosen.contains(where: { NSIntersectionRange($0.range, candidate.range).length > 0 }) {
      chosen.append((candidate.range, candidate.term))
    }
    let result = NSMutableString(string: text)
    var replacements: [TermReplacement] = []
    for (range, term) in chosen.sorted(by: { $0.range.location > $1.range.location }) {
      let heard = source.substring(with: range)
      guard heard != term else { continue }
      result.replaceCharacters(in: range, with: term)
      replacements.append(TermReplacement(heard: heard, term: term))
    }
    return replacements.isEmpty ? (original, []) : (result as String, replacements.reversed())
  }

  /// O documento com as trocas em cada fala, guardadas junto dela.
  public func apply(to document: SessionDocument) -> SessionDocument {
    guard !rules.isEmpty else { return document }
    var document = document
    for index in document.utterances.indices {
      let result = apply(to: document.utterances[index].text)
      guard !result.replacements.isEmpty else { continue }
      document.utterances[index].text = result.text
      document.utterances[index].replacements = result.replacements
    }
    return document
  }

  /// Um termo escrito certo fica: só uma grafia que o contém inteiro, ou que é ele mesmo com outras
  /// maiúsculas, mexe nele.
  private static func isProtected(
    _ range: NSRange, for term: String, by correct: [(NSRange, String)]
  ) -> Bool {
    correct.contains { occurrence, owner in
      guard NSIntersectionRange(occurrence, range).length > 0 else { return false }
      if NSEqualRanges(occurrence, range) { return owner != term }
      return !(range.location <= occurrence.location && NSMaxRange(range) >= NSMaxRange(occurrence))
    }
  }

  /// Uma palavra só, que o idioma já tem. O próprio termo com outras maiúsculas não conta.
  private static func isCommon(
    _ alias: String, unlike term: String, _ isCommonWord: (String) -> Bool
  ) -> Bool {
    let words = alias.split(whereSeparator: \.isWhitespace)
    guard words.count == 1, key(alias) != key(term) else { return false }
    let word = words[0].trimmingCharacters(in: .punctuationCharacters)
    return !word.isEmpty && isCommonWord(word)
  }

  private static func key(_ text: String) -> String {
    text.precomposedStringWithCanonicalMapping.lowercased()
      .split(whereSeparator: \.isWhitespace).joined(separator: " ")
  }

  private static func expression(_ alias: String) -> NSRegularExpression? {
    let parts = alias.precomposedStringWithCanonicalMapping.split(whereSeparator: \.isWhitespace)
    guard !parts.isEmpty else { return nil }
    let body = parts.map { NSRegularExpression.escapedPattern(for: String($0)) }
      .joined(separator: #"\s+"#)
    let word = #"[\p{L}\p{M}\p{N}]"#
    let joiner = #"[-'’._@/]"#
    return try? NSRegularExpression(
      pattern: "(?<!\(word))(?<!\(word)\(joiner))\(body)(?!\(word))(?!\(joiner)\(word))",
      options: [.caseInsensitive])
  }
}
