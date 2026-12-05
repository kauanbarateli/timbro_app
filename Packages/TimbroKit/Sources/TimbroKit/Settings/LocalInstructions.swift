import Foundation

/// Como o Markdown de uma sessão é montado. Faz parte das instruções do modo Local.
public struct MarkdownFormat: Codable, Equatable, Sendable {
  /// O horário (HH:MM:SS da linha do tempo) no começo de cada fala, como na especificação, seção
  /// 11. Desligado, a fala começa pelo nome do falante.
  public var timestamps: Bool

  public init(timestamps: Bool = true) {
    self.timestamps = timestamps
  }
}

/// As instruções do modo Local (especificação, seção 7): idioma, nome próprio, nomes e termos
/// preferidos, formato, a limpeza no Mac e o que a pessoa pede ao Claude que organiza (seção 11.1). A
/// sessão congela
/// uma cópia no manifesto ao iniciar, então mudar as preferências com uma gravação em andamento só
/// vale para a próxima.
public struct LocalInstructions: Codable, Equatable, Sendable {
  public static let defaultLanguage = "pt-BR"
  /// Quantos termos seguem para o motor. Um vocabulário enorme só atrapalha o reconhecimento.
  public static let maximumTerms = 100
  /// Tamanho máximo de um termo, em caracteres.
  public static let maximumTermLength = 80

  /// Identificador BCP 47, como `pt-BR`.
  public var language: String
  /// Como a pessoa quer ser chamada no Markdown. Vazio usa **Você**.
  public var ownName: String
  /// Nomes de pessoas, empresas e termos que o motor deve preferir ao reconhecer.
  public var terms: [String]
  public var format: MarkdownFormat
  /// O motor que transcreve (ticket 23). Congelado com o resto ao iniciar a gravação, então **Tentar
  /// novamente** e a recuperação usam o motor da gravação, não o de agora.
  public var engine: TranscriptionEngine
  /// Com o Parakeet, o modelo congelado ao iniciar (ticket 31). `nil` nas preferências, com a Apple
  /// e nos manifestos de antes do ticket, que eram do v3.
  public var parakeetModel: ParakeetVersion?
  /// As **Orientações** para o Claude que organiza (ticket 29), como a pessoa as escreveu. O que
  /// entra no pedido é `organizationGuidance`.
  public var guidance: String
  /// Os nomes das **Seções extras** do `.md` organizado, na ordem.
  public var extraSections: [String]
  /// **Limpar a transcrição no Mac** (ticket 42). Só vale quando o Claude não organiza a reunião.
  public var localCleanup: Bool

  public init(
    language: String = LocalInstructions.defaultLanguage, ownName: String = "",
    terms: [String] = [], format: MarkdownFormat = MarkdownFormat(),
    engine: TranscriptionEngine = .default, guidance: String = "", extraSections: [String] = [],
    parakeetModel: ParakeetVersion? = nil, localCleanup: Bool = false
  ) {
    self.language = language
    self.ownName = ownName
    self.terms = terms
    self.format = format
    self.engine = engine
    self.guidance = guidance
    self.extraSections = extraSections
    self.parakeetModel = parakeetModel
    self.localCleanup = localCleanup
  }

  /// Só as chaves que estiverem no arquivo mudam o padrão: um manifesto gravado antes de um campo
  /// existir continua legível.
  public init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    language =
      try container.decodeIfPresent(String.self, forKey: .language) ?? Self.defaultLanguage
    ownName = try container.decodeIfPresent(String.self, forKey: .ownName) ?? ""
    terms = try container.decodeIfPresent([String].self, forKey: .terms) ?? []
    format = try container.decodeIfPresent(MarkdownFormat.self, forKey: .format) ?? MarkdownFormat()
    // Um nome de motor que esta versão não conhece (de uma mais nova) vale o padrão.
    engine =
      try container.decodeIfPresent(String.self, forKey: .engine)
      .flatMap(TranscriptionEngine.init(rawValue:)) ?? .default
    guidance = try container.decodeIfPresent(String.self, forKey: .guidance) ?? ""
    extraSections = try container.decodeIfPresent([String].self, forKey: .extraSections) ?? []
    parakeetModel =
      try container.decodeIfPresent(String.self, forKey: .parakeetModel)
      .flatMap(ParakeetVersion.init(rawValue:))
    localCleanup = try container.decodeIfPresent(Bool.self, forKey: .localCleanup) ?? false
  }

  /// O idioma pedido ao motor de transcrição.
  public var locale: Locale { Locale(identifier: language) }

  /// O nome do falante do microfone, ou `nil` para usar **Você**.
  public var userName: String? {
    let trimmed = ownName.trimmingCharacters(in: .whitespacesAndNewlines)
    return trimmed.isEmpty ? nil : trimmed
  }

  /// O que vai ao Claude além do formato fixo: o texto e os nomes limpos e dentro dos limites.
  public var organizationGuidance: OrganizationGuidance {
    OrganizationGuidance(text: guidance, sections: extraSections)
  }

  /// O que vai para o disco: sem uma chave de API colada nas orientações, e só os nomes de seção que
  /// valem.
  var storable: LocalInstructions {
    var copy = self
    copy.guidance = OrganizationGuidance.storableText(guidance)
    copy.extraSections = OrganizationGuidance.accepted(extraSections)
    return copy
  }

  /// Os termos como o motor os recebe: limpos, sem repetição e dentro dos limites.
  public var vocabulary: [String] {
    var seen: Set<String> = []
    var result: [String] = []
    for term in terms {
      let clean = Self.clean(term)
      guard !clean.isEmpty, seen.insert(clean.lowercased()).inserted else { continue }
      result.append(clean)
      if result.count == Self.maximumTerms { break }
    }
    return result
  }

  /// Os termos como a pessoa os digita: um por linha.
  public var termsText: String { terms.joined(separator: "\n") }

  /// Quebra o texto do campo em termos. Vale uma quebra de linha, vírgula ou ponto e vírgula como
  /// separador.
  public static func terms(from text: String) -> [String] {
    text.split(whereSeparator: { $0.isNewline || $0 == "," || $0 == ";" }).map { String($0) }
  }

  private static func clean(_ term: String) -> String {
    let collapsed = term.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    return String(collapsed.prefix(maximumTermLength))
  }
}
