import Foundation

/// O que a pessoa pede ao Claude além do formato fixo (especificação, seção 11.1, ticket 29): um
/// texto de orientações e os títulos de seções extras. Vai só nas instruções das chamadas que
/// escrevem o resumo, as decisões, as tarefas e as extras; as partes da transcrição não o recebem.
///
/// Quem monta um destes passa o que a pessoa escreveu: aqui só fica o que cabe nos limites e não
/// consegue mexer no formato.
public struct OrganizationGuidance: Equatable, Sendable {
  /// Quantos caracteres das orientações vão ao Claude.
  public static let maximumTextLength = 1_500
  public static let maximumSections = 5
  public static let maximumSectionNameLength = 40

  /// O texto das orientações como entra no pedido.
  public let text: String
  /// Os títulos das seções extras, na ordem em que saem no arquivo.
  public let sections: [String]

  /// Nada pedido: o pedido é o de sempre.
  public static let none = OrganizationGuidance()

  public var isEmpty: Bool { text.isEmpty && sections.isEmpty }

  public init(text: String = "", sections: [String] = []) {
    self.text = Self.requestText(text)
    self.sections = Self.accepted(sections)
  }

  // MARK: O texto

  /// As orientações como vão para o disco: com os finais de linha iguais, e vazias se parecem uma
  /// chave de API, que não vai para o disco nem para o Claude.
  static func storableText(_ text: String) -> String {
    guard !AnthropicAPI.looksLikeKey(text) else { return "" }
    return text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
      .joined(separator: "\n")
  }

  /// O texto como entra no pedido: sem título de Markdown, sem a marca do fim nem o fecho do bloco
  /// que o delimita, e dentro do limite.
  private static func requestText(_ text: String) -> String {
    let lines = storableText(text).split(
      omittingEmptySubsequences: false, whereSeparator: \.isNewline
    )
    .map(neutralized)
    return String(lines.joined(separator: "\n").prefix(maximumTextLength))
      .trimmingCharacters(in: .whitespacesAndNewlines)
  }

  private static func neutralized(_ line: Substring) -> String {
    var rest = line
    let start = rest.drop(while: \.isWhitespace)
    if start.hasPrefix("##") { rest = start.drop { $0 == "#" }.drop(while: \.isWhitespace) }
    return String(rest)
      .replacingOccurrences(of: OrganizationInstructions.endMarker, with: "(fim)")
      .replacingOccurrences(
        of: "<(/?)orientacoes>", with: "($1orientacoes)",
        options: [.regularExpression, .caseInsensitive])
  }

  // MARK: Os nomes das seções

  /// Por que um nome não vira seção extra.
  public enum SectionProblem: Error, Equatable, Sendable, CaseIterable {
    case empty, severalLines, reservedMark, key, tooLong, fixedTitle, duplicate, listFull

    /// A frase que a janela mostra.
    public var message: String {
      switch self {
      case .empty: "Escreva o nome da seção."
      case .severalLines: "Escreva o nome numa linha só."
      case .reservedMark: "O nome não pode ter # nem <<<FIM>>>."
      case .key: "Isso parece uma chave. Cole a chave no campo Chave, em Arquivos."
      case .tooLong: "Use até \(OrganizationGuidance.maximumSectionNameLength) caracteres."
      case .fixedTitle: "Resumo, Decisões, Tarefas e Transcrição já fazem parte do arquivo."
      case .duplicate: "Essa seção já está na lista."
      case .listFull: "No máximo \(OrganizationGuidance.maximumSections) seções extras."
      }
    }
  }

  /// O nome limpo de uma seção extra para entrar depois de `others`: numa linha, sem espaços
  /// sobrando nem dois-pontos no fim, sem repetir outra nem um título fixo.
  public static func sectionName(_ text: String, among others: [String])
    throws(SectionProblem) -> String
  {
    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    if AnthropicAPI.looksLikeKey(trimmed) { throw .key }
    if trimmed.contains(where: \.isNewline) { throw .severalLines }
    if trimmed.contains("#") || trimmed.contains(OrganizationInstructions.endMarker) {
      throw .reservedMark
    }
    var name = trimmed.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    while name.last == ":" || name.last == " " { name.removeLast() }
    if name.isEmpty { throw .empty }
    if name.count > maximumSectionNameLength { throw .tooLong }
    let key = name.lowercased()
    let fixed = OrganizationResponse.Section.allCases.map { $0.rawValue.dropFirst(3).lowercased() }
    if fixed.contains(key) { throw .fixedTitle }
    if others.contains(where: { $0.lowercased() == key }) { throw .duplicate }
    if others.count >= maximumSections { throw .listFull }
    return name
  }

  /// Os nomes que valem, limpos, na ordem em que vieram.
  static func accepted(_ names: [String]) -> [String] {
    names.reduce(into: []) { result, text in
      if let name = try? sectionName(text, among: result) { result.append(name) }
    }
  }
}
