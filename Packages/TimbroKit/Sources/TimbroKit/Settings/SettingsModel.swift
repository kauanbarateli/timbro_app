import Foundation
import Observation

/// Um idioma que a pessoa pode escolher em Configurações › Instruções.
public struct LanguageChoice: Equatable, Sendable, Identifiable {
  public var identifier: String
  public var id: String { identifier }

  public init(_ identifier: String) {
    self.identifier = identifier
  }

  /// "Português (Brasil)", no idioma do app.
  public var name: String {
    let text =
      Locale(identifier: "pt-BR").localizedString(forIdentifier: identifier) ?? identifier
    return text.prefix(1).uppercased() + text.dropFirst()
  }

  /// Os idiomas que o app oferece ao motor, se ele os aceitar.
  public static let candidates = [
    "pt-BR", "pt-PT", "en-US", "en-GB", "es-ES", "es-MX", "fr-FR", "de-DE", "it-IT",
  ].map(LanguageChoice.init)

  /// Os candidatos que o motor de transcrição aceita neste Mac. O português do Brasil, o padrão do
  /// piloto, fica sempre na lista.
  public static func supported() async -> [LanguageChoice] {
    var result: [LanguageChoice] = []
    for candidate in candidates {
      if candidate.identifier == LocalInstructions.defaultLanguage {
        result.append(candidate)
        continue
      }
      let locale = Locale(identifier: candidate.identifier)
      if await AppleSpeechTranscriber.supportedLocale(for: locale) != nil {
        result.append(candidate)
      }
    }
    return result
  }
}

/// O que a janela de Configurações mostra e edita. Cada mudança é gravada na hora em
/// `Preferences`, então fechar e abrir o app mantém tudo. A sessão lê as preferências de novo a
/// cada gravação, e não este objeto.
@MainActor
@Observable
public final class SettingsModel {
  @ObservationIgnored private let preferences: Preferences

  /// A pasta escolhida, ou `nil` para `Documentos/Reuniões`.
  public var destinationFolder: URL? {
    didSet { preferences.destinationFolder = destinationFolder }
  }
  /// **Manter áudio**.
  public var keepAudio: Bool {
    didSet { preferences.keepAudio = keepAudio }
  }
  /// **Organizar com o Claude**.
  public var organizeWithClaude: Bool {
    didSet { preferences.organizeWithClaude = organizeWithClaude }
  }
  /// Quem organiza (ticket 21): o Claude Code do Mac ou a API com uma chave.
  public var organizationProvider: OrganizationProvider {
    didSet { preferences.organizationProvider = organizationProvider }
  }
  /// O Claude Code do Mac: se foi achado e se tem login.
  public let claudeCode: ClaudeCodeModel
  /// A chave da API e o **Testar conexão**.
  public let api: APIAccessModel
  /// O modelo e a URL da API como a pessoa os digita; vazios, valem os padrões.
  public var apiModelText: String {
    didSet {
      guard apiModelText != oldValue else { return }
      preferences.apiModel = apiModelText
      api.reset()
    }
  }
  public var apiBaseURLText: String {
    didSet {
      guard apiBaseURLText != oldValue else { return }
      preferences.apiBaseURL = apiBaseURLText
      api.reset()
    }
  }
  public var language: String {
    didSet { saveInstructions() }
  }
  public var ownName: String {
    didSet { saveInstructions() }
  }
  /// Os termos como a pessoa os digita. A fonte da verdade, para o campo não perder a quebra de
  /// linha que ela acabou de digitar.
  public var termsText: String {
    didSet { saveInstructions() }
  }
  public var timestamps: Bool {
    didSet { saveInstructions() }
  }
  /// O motor de transcrição que vale a partir da próxima gravação (ticket 23). Só muda por
  /// `chooseEngine`, que não deixa escolher o Parakeet sem o modelo.
  public private(set) var engine: TranscriptionEngine
  /// O modelo do Parakeet: se está baixado, o botão **Baixar** e o progresso.
  public let parakeetModel: ModelInstallation
  /// O formato do ícone flutuante que vale agora, o que a pessoa aplicou (ticket 17).
  public private(set) var iconStyle: IconStyle
  /// O cartão marcado em Aparência, ainda sem aplicar: é o formato que a prévia mostra.
  public var previewStyle: IconStyle
  /// Chamada quando **Usar este formato** aplica um formato, para o ícone flutuante se trocar.
  @ObservationIgnored
  public var onIconStyleApplied: (@MainActor (IconStyle) -> Void)?
  /// Os idiomas oferecidos. Começa só com o português e cresce quando o motor responde.
  public private(set) var languages: [LanguageChoice] = [
    LanguageChoice(LocalInstructions.defaultLanguage)
  ]

  /// Sem `api`, a chave fica só na memória: o app passa o do Keychain.
  public init(
    preferences: Preferences = Preferences(),
    parakeetModel: ModelInstallation = .parakeet(), claudeCode: ClaudeCodeModel = ClaudeCodeModel(),
    api: APIAccessModel? = nil
  ) {
    self.preferences = preferences
    self.parakeetModel = parakeetModel
    self.claudeCode = claudeCode
    self.api = api ?? APIAccessModel(preferences: preferences, vault: MemoryAPIKeyVault())
    organizationProvider = preferences.organizationProvider
    apiModelText = preferences.apiModel
    apiBaseURLText = preferences.apiBaseURL
    destinationFolder = preferences.destinationFolder
    keepAudio = preferences.keepAudio
    organizeWithClaude = preferences.organizeWithClaude
    let stored = preferences.instructions
    language = stored.language
    ownName = stored.ownName
    termsText = stored.termsText
    timestamps = stored.format.timestamps
    engine = stored.engine
    iconStyle = preferences.iconStyle
    previewStyle = preferences.iconStyle
  }

  /// A frase sob **Organizar com o Claude**: o que acontece e para onde o texto vai.
  public var organizationDetail: String {
    let destination =
      switch organizationProvider {
      case .claudeCode: "ao Claude Code deste Mac"
      case .api where usesAnthropicAddress: "à API da Anthropic, com a sua chave,"
      case .api: "ao endereço da sua URL, com a sua chave,"
      }
    return "Depois de salvar, o texto da reunião vai \(destination) e o arquivo vira a versão "
      + "organizada: resumo, decisões, tarefas e falas limpas. O áudio não sai do Mac."
  }

  /// Sem URL própria que valha, o texto vai à Anthropic (uma URL que não vale não recebe nada).
  private var usesAnthropicAddress: Bool {
    guard let url = AnthropicAPI.baseURL(from: apiBaseURLText) else { return true }
    return url.host() == URL(string: AnthropicAPI.defaultBaseURL)?.host()
  }

  /// Uma URL que não serve para a API, para a janela dizer na hora.
  public var apiURLWarning: String? {
    let text = apiBaseURLText.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !text.isEmpty, AnthropicAPI.baseURL(from: text) == nil else { return nil }
    return "Esta URL não vale. Use um endereço https, sem usuário nem parâmetros."
  }

  /// Uma chave colada no campo do modelo ou da URL.
  public var apiFieldWarning: String? {
    AnthropicAPI.looksLikeKey(apiModelText) || AnthropicAPI.looksLikeKey(apiBaseURLText)
      ? "Isso parece uma chave. Cole a chave no campo Chave." : nil
  }

  /// O formato marcado ainda não é o que vale.
  public var canApplyPreviewStyle: Bool { previewStyle != iconStyle }

  /// **Usar este formato**: guarda o formato marcado e avisa o ícone flutuante.
  public func applyPreviewStyle() {
    guard canApplyPreviewStyle else { return }
    iconStyle = previewStyle
    preferences.iconStyle = previewStyle
    onIconStyleApplied?(previewStyle)
  }

  /// As instruções como a janela as mostra agora.
  public var instructions: LocalInstructions {
    LocalInstructions(
      language: language, ownName: ownName, terms: LocalInstructions.terms(from: termsText),
      format: MarkdownFormat(timestamps: timestamps), engine: engine)
  }

  /// O Parakeet só fica escolhível com o modelo baixado. A Apple, sempre.
  public func canChoose(_ engine: TranscriptionEngine) -> Bool {
    switch engine {
    case .apple: true
    case .parakeet: parakeetModel.isReady
    }
  }

  /// Escolhe o motor e guarda na hora. Devolve `false`, sem mudar nada, se o Parakeet foi pedido
  /// sem o modelo.
  @discardableResult
  public func chooseEngine(_ engine: TranscriptionEngine) -> Bool {
    guard canChoose(engine) else { return false }
    self.engine = engine
    saveInstructions()
    return true
  }

  /// O Parakeet está escolhido, mas o modelo sumiu: a próxima gravação sai pela Apple e o app avisa.
  public var engineFallsBackToApple: Bool {
    engine == .parakeet && !parakeetModel.isReady
  }

  /// Para onde os arquivos vão agora.
  public var effectiveDestination: URL { destinationFolder ?? Preferences.defaultDestination }

  /// "Documentos / Reuniões".
  public var destinationLabel: String { FolderLabel.make(for: effectiveDestination) }

  /// O Markdown de exemplo com as instruções de agora.
  public var markdownPreview: String { MarkdownPreview.markdown(instructions: instructions) }

  /// Volta a pasta de destino para `Documentos/Reuniões`.
  public func restoreDefaultDestination() { destinationFolder = nil }

  /// Pergunta ao motor quais idiomas ele aceita e mostra só esses. O idioma escolhido continua na
  /// lista, mesmo que o motor não o aceite, para a pessoa ver o que está valendo.
  public func loadLanguages() async {
    var supported = await LanguageChoice.supported()
    if !supported.contains(where: { $0.identifier == language }) {
      supported.append(LanguageChoice(language))
    }
    languages = supported
  }

  private func saveInstructions() { preferences.instructions = instructions }
}
