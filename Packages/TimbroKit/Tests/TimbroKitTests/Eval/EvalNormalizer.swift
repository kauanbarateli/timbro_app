import Foundation

/// A normalização em pt-BR do WER da avaliação (ticket 36): minúsculas, sem pontuação, número por
/// extenso igual ao escrito em dígitos e as palavras de preenchimento fora ("hum", "é", "né",
/// "tipo", "ah"). Vale igual para a referência e para a hipótese. Os acentos contam.
enum EvalNormalizer {
  static let fillers: Set<String> = [
    "hum", "hmm", "hm", "uhum", "uhm", "ahn", "ãh", "hã", "ah", "é", "eh", "né", "tipo",
  ]

  /// As palavras que o WER compara.
  static func words(_ text: String) -> [String] {
    let tokens = plainWords(expandSymbols(text.precomposedStringWithCanonicalMapping.lowercased()))
      .filter { !fillers.contains($0) }
    return numbers(tokens)
  }

  /// Minúsculas e sem pontuação, e só: para achar os termos escritos.
  static func plainWords(_ text: String) -> [String] {
    var words: [String] = []
    var current = String.UnicodeScalarView()
    func flush() {
      if !current.isEmpty { words.append(String(current)) }
      current = String.UnicodeScalarView()
    }
    for scalar in text.precomposedStringWithCanonicalMapping.lowercased().unicodeScalars {
      if CharacterSet.letters.contains(scalar) || CharacterSet.decimalDigits.contains(scalar)
        || CharacterSet.nonBaseCharacters.contains(scalar)
      {
        current.append(scalar)
      } else {
        flush()
      }
    }
    flush()
    return words
  }

  // MARK: Símbolos

  private static let ordinals = [
    1: "primeir", 2: "segund", 3: "terceir", 4: "quart", 5: "quint", 6: "sext", 7: "sétim",
    8: "oitav", 9: "non", 10: "décim",
  ]

  private static func expandSymbols(_ text: String) -> String {
    var text = text
    // "1.500" vira "1500" antes de tudo; "3.2" fica para a regra do ponto.
    text = replace(#"(?<=\d)\.(?=\d{3}(?!\d))"#, in: text) { _ in "" }
    // Dinheiro: a moeda vai para depois do valor, como se fala.
    text = replace(
      #"(r\$|us\$)\s?(\d+(?:,\d+)?)(\s+(?:mil\b|milh(?:ão|ões)\b|bilh(?:ão|ões)\b))?"#, in: text
    ) { groups in
      let scale = groups[3]
      let of = scale.contains("lh") ? " de" : ""
      return "\(groups[2])\(scale)\(of) \(groups[1] == "r$" ? "reais" : "dólares")"
    }
    text = replace(#"(\d),00(?!\d)"#, in: text) { $0[1] }
    text = replace(#"(\d{1,2})[h:]00(?!\d)"#, in: text) { "\($0[1]) horas" }
    text = replace(#"(\d{1,2})[h:](\d{2})(?!\d)"#, in: text) { "\($0[1]) e \($0[2])" }
    text = replace(#"(\d{1,2})\s?h(?![\p{L}\d])"#, in: text) { "\($0[1]) horas" }
    text = replace(#"(\d+)\s?(º|°|ª)"#, in: text) { groups in
      guard let number = Int(groups[1]), let stem = ordinals[number] else { return groups[1] }
      return stem + (groups[2] == "ª" ? "a" : "o")
    }
    text = replace(#"(\d),(\d)"#, in: text) { "\($0[1]) vírgula \($0[2])" }
    text = replace(#"(\d)\.(\d)"#, in: text) { "\($0[1]) ponto \($0[2])" }
    text = replace(#"(\d)\s?ms(?!\p{L})"#, in: text) { "\($0[1]) milissegundos" }
    text = text.replacingOccurrences(of: "%", with: " por cento ")
    return text
  }

  private static func replace(
    _ pattern: String, in text: String, with transform: ([String]) -> String
  ) -> String {
    guard let expression = try? NSRegularExpression(pattern: pattern) else { return text }
    let source = text as NSString
    var result = ""
    var last = 0
    for match in expression.matches(in: text, range: NSRange(location: 0, length: source.length)) {
      result += source.substring(with: NSRange(location: last, length: match.range.location - last))
      let groups = (0..<match.numberOfRanges).map { index in
        let range = match.range(at: index)
        return range.location == NSNotFound ? "" : source.substring(with: range)
      }
      result += transform(groups)
      last = match.range.location + match.range.length
    }
    return result + source.substring(from: last)
  }

  // MARK: Números

  private static let small: [String: Int] = [
    "zero": 0, "um": 1, "uma": 1, "dois": 2, "duas": 2, "três": 3, "quatro": 4, "cinco": 5,
    "seis": 6, "sete": 7, "oito": 8, "nove": 9, "dez": 10, "onze": 11, "doze": 12, "treze": 13,
    "catorze": 14, "quatorze": 14, "quinze": 15, "dezesseis": 16, "dezasseis": 16,
    "dezessete": 17, "dezassete": 17, "dezoito": 18, "dezenove": 19, "dezanove": 19, "vinte": 20,
    "trinta": 30, "quarenta": 40, "cinquenta": 50, "sessenta": 60, "setenta": 70, "oitenta": 80,
    "noventa": 90, "cem": 100, "cento": 100, "duzentos": 200, "duzentas": 200, "trezentos": 300,
    "trezentas": 300, "quatrocentos": 400, "quatrocentas": 400, "quinhentos": 500,
    "quinhentas": 500, "seiscentos": 600, "seiscentas": 600, "setecentos": 700,
    "setecentas": 700, "oitocentos": 800, "oitocentas": 800, "novecentos": 900,
    "novecentas": 900,
  ]
  private static let scales: [String: Int] = [
    "mil": 1_000, "milhão": 1_000_000, "milhões": 1_000_000, "bilhão": 1_000_000_000,
    "bilhões": 1_000_000_000,
  ]

  /// Um número (por palavras, dígitos ou os dois) vira os dígitos dele.
  private static func numbers(_ tokens: [String]) -> [String] {
    var result: [String] = []
    var index = 0
    while index < tokens.count {
      // Depois de "vírgula" ou "ponto", "milhões" é palavra: "2,5 milhões" não vira outro número.
      let decimals = result.last == "vírgula" || result.last == "ponto"
      guard let (value, end) = number(in: tokens, from: index, scales: !decimals) else {
        result.append(tokens[index])
        index += 1
        continue
      }
      let alone = end == index + 1
      if alone, tokens[index] == "um" || tokens[index] == "uma" {
        // Artigo, não número.
        result.append(tokens[index])
      } else if alone, value == 1 {
        result.append("um")
      } else {
        result.append(String(value))
      }
      index = end
    }
    return result
  }

  private static func number(in tokens: [String], from start: Int, scales allowed: Bool)
    -> (value: Int, end: Int)?
  {
    var total = 0
    var group: Int?
    var index = start
    var found = false
    func digits(_ token: String) -> Int? {
      token.allSatisfy(\.isNumber) && token.count <= 12 ? Int(token) : nil
    }
    /// Quanto cabe depois de um grupo: menos de 100 depois de "cento" ou "duzentos", menos de 10
    /// depois de "vinte" ou "cento e vinte", e nada depois de "treze" ou "sete".
    func room(_ value: Int) -> Int {
      let tail = value % 100
      if value >= 100, tail == 0 { return 100 }
      return tail >= 20 && tail % 10 == 0 ? 10 : 0
    }
    while index < tokens.count {
      var token = tokens[index]
      var connected = false
      if token == "e", found, index + 1 < tokens.count {
        let next = tokens[index + 1]
        if let value = small[next], group.map({ value < room($0) && value > 0 }) ?? (value > 0) {
          connected = true
        } else if group == nil, let value = digits(next), value < 1_000 {
          connected = true
        }
        if !connected { break }
        index += 1
        token = tokens[index]
      }
      if allowed, let scale = scales[token] {
        // "milhões" sozinho é palavra; "mil" sozinho é mil.
        if group == nil, scale > 1_000 { break }
        if scale == 1_000, total % 1_000_000 != total % 1_000 { break }
        total += (group ?? 1) * scale
        group = nil
      } else if let value = small[token] {
        if let current = group {
          guard connected, value < room(current) else { break }
          group = current + value
        } else {
          group = value
        }
      } else if let value = digits(token) {
        guard group == nil else { break }
        group = value
      } else {
        break
      }
      found = true
      index += 1
    }
    guard found else { return nil }
    return (total + (group ?? 0), index)
  }
}
