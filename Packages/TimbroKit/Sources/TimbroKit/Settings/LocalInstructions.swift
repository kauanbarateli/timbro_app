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

  /// Os termos com o que costuma sair no lugar deles (**ouvido como**, ticket 37): limpos, sem termo
  /// repetido (as grafias de um termo repetido se juntam) e dentro dos limites.
  public var preferredTerms: [PreferredTerm] {
    var result: [PreferredTerm] = []
    var positions: [String: Int] = [:]
    for entry in terms {
      var preferred = PreferredTerm(entry: entry)
      preferred.term = Self.clean(preferred.term)
      guard !preferred.term.isEmpty else { continue }
      preferred.heardAs = preferred.heardAs.map(Self.clean).filter { !$0.isEmpty }
      let key = preferred.term.lowercased()
      if let position = positions[key] {
        result[position].heardAs += preferred.heardAs
      } else if result.count < Self.maximumTerms {
        positions[key] = result.count
        result.append(preferred)
      }
    }
    return result
  }

  /// Os termos como o motor os recebe: só o termo, sem as grafias do **ouvido como**.
  public var vocabulary: [String] { preferredTerms.map(\.term) }

  /// Os termos como a pessoa os digita: um por linha.
  public var termsText: String { terms.joined(separator: "\n") }

  /// Quebra o texto do campo em termos. Vale uma quebra de linha, vírgula ou ponto e vírgula como
  /// separador; dentro de parênteses, só a quebra de linha, para as grafias do **ouvido como**.
  public static func terms(from text: String) -> [String] {
    var result: [String] = []
    var current = ""
    var depth = 0
    for character in text {
      if character.isNewline || (depth == 0 && (character == "," || character == ";")) {
        result.append(current)
        current = ""
        depth = 0
        continue
      }
      if character == "(" { depth += 1 } else if character == ")" { depth = max(0, depth - 1) }
      current.append(character)
    }
    result.append(current)
    return result.filter { !$0.isEmpty }
  }

  private static func clean(_ term: String) -> String {
    let collapsed = term.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    return String(collapsed.prefix(maximumTermLength))
  }
}
