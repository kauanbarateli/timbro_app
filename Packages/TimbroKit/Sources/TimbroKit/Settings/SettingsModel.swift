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
  /// A chave da transcrição na nuvem e o **Testar** (ticket 34).
  public let cloud: CloudAccessModel
  /// **Transcrever na nuvem**. Só muda por `setCloudTranscription`, que na primeira vez pede a
  /// confirmação.
  public private(set) var transcribesInCloud: Bool
  /// A pessoa ligou a nuvem pela primeira vez e ainda não confirmou o aviso.
  public private(set) var cloudConfirmationPending = false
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
    didSet {
      saveInstructions()
      refreshCleanupAvailability()
    }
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
  /// As **Orientações** para o Claude que organiza (ticket 29), como a pessoa as digita.
  public var guidanceText: String {
    didSet { saveInstructions() }
  }
  /// **Limpar a transcrição no Mac** (ticket 42), como a pessoa o deixou. O interruptor mostra
  /// `showsLocalCleanup`.
  public var localCleanup: Bool {
    didSet { saveInstructions() }
  }
  /// Se o modelo do Mac pode limpar, no idioma escolhido.
  public private(set) var cleanupAvailability = CleanupAvailability.unavailable
  @ObservationIgnored private let cleanupModel: (any CleanupModel)?
  /// Os nomes das **Seções extras**, na ordem do arquivo. Só mudam por `addSection` e
  /// `removeSection`.
  public private(set) var extraSections: [String]
  /// O nome digitado no campo de uma seção nova.
  public var sectionDraft = "" {
    didSet { if sectionDraft != oldValue { sectionProblem = nil } }
  }
  /// Por que a última seção não entrou.
  public private(set) var sectionProblem: OrganizationGuidance.SectionProblem?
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

  /// Sem `api` e sem `cloud`, as chaves ficam só na memória: o app passa as do Keychain.
  public init(
    preferences: Preferences = Preferences(),
    parakeetModel: ModelInstallation = .parakeet(), claudeCode: ClaudeCodeModel = ClaudeCodeModel(),
    api: APIAccessModel? = nil, cloud: CloudAccessModel? = nil,
    cleanupModel: (any CleanupModel)? = nil
  ) {
    self.preferences = preferences
    self.parakeetModel = parakeetModel
    self.claudeCode = claudeCode
    self.cleanupModel = cleanupModel
    self.api = api ?? APIAccessModel(preferences: preferences, vault: MemoryAPIKeyVault())
    self.cloud =
      cloud
      ?? CloudAccessModel(preferences: preferences, vault: MemoryAPIKeyVault()) { _ in
        throw CloudError.missingKey
      }
    transcribesInCloud = preferences.transcribesInCloud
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
    guidanceText = stored.guidance
    extraSections = OrganizationGuidance.accepted(stored.extraSections)
    engine = stored.engine
    localCleanup = stored.localCleanup
    iconStyle = preferences.iconStyle
    previewStyle = preferences.iconStyle
    refreshCleanupAvailability()
  }

  // MARK: Limpeza no Mac (ticket 42)

  /// Pergunta de novo ao macOS: o Apple Intelligence pode ter sido ligado com a janela fechada.
  public func refreshCleanupAvailability() {
    cleanupAvailability =
      cleanupModel?.availability(for: Locale(identifier: language)) ?? .unavailable
  }

  /// Dá para escolher a limpeza: o modelo está disponível e o Claude não organiza.
  public var canUseLocalCleanup: Bool { cleanupAvailability == .available && !organizeWithClaude }

  /// O interruptor: desligado quando não dá para usar, sem esquecer a escolha.
  public var showsLocalCleanup: Bool {
    get { canUseLocalCleanup && localCleanup }
    set { if canUseLocalCleanup { localCleanup = newValue } }
  }

  /// A explicação embaixo do interruptor.
  public var localCleanupDetail: String {
    if organizeWithClaude { return "Com o Claude organizando, a limpeza já vem dele." }
    switch cleanupAvailability {
    case .available:
      return "Depois de salvar, o modelo da Apple, no próprio Mac, tira hesitações como “hum” e "
        + "“né” e aplica autocorreções. A fala que mudar além disso fica como foi reconhecida. "
        + "Nada sai do Mac."
    case .intelligenceOff:
      return "Para usar, ligue o Apple Intelligence em Ajustes do Sistema › Apple Intelligence "
        + "e Siri."
    case .deviceNotEligible: return "Este Mac não tem o Apple Intelligence."
    case .modelNotReady:
      return "O macOS ainda está preparando o modelo da Apple. Tente mais tarde."
    case .languageUnsupported:
      return "Só para reuniões em português: escolha o idioma em Transcrição."
    case .unavailable: return "O modelo da Apple não está disponível neste Mac."
    }
  }

  // MARK: Transcrição na nuvem (ticket 34)

  /// O interruptor. Na primeira vez, ligar só abre a confirmação.
  public func setCloudTranscription(_ isOn: Bool) {
    guard isOn else {
      cloudConfirmationPending = false
      storeCloudTranscription(false)
      return
    }
    guard !transcribesInCloud else { return }
    if preferences.cloudPrivacyConfirmed {
      storeCloudTranscription(true)
    } else {
      cloudConfirmationPending = true
    }
  }

  /// A pessoa leu o aviso e confirmou.
  public func confirmCloudTranscription() {
    guard cloudConfirmationPending else { return }
    cloudConfirmationPending = false
    preferences.cloudPrivacyConfirmed = true
    storeCloudTranscription(true)
  }

  public func cancelCloudTranscription() {
    cloudConfirmationPending = false
  }

  private func storeCloudTranscription(_ isOn: Bool) {
    transcribesInCloud = isOn
    preferences.transcribesInCloud = isOn
  }

  private var cloudRegion: CloudRegion { preferences.cloudRegion }

  /// O serviço e onde ele processa.
  public var cloudServiceName: String {
    "\(preferences.cloudChoice.service.displayName) · \(cloudRegion.displayName)"
  }

  public var cloudToggleDetail: String {
    "Depois de parar, a AssemblyAI transcreve e separa as vozes. Se ela não responder, o motor deste Mac faz o texto."
  }

  /// O aviso de privacidade, sempre junto do interruptor.
  public var cloudPrivacyNote: String {
    "Ligada, o áudio das reuniões sai deste Mac: vai para a AssemblyAI, \(cloudRegion.inSentence), e o Timbro pede a exclusão depois de baixar o texto. Avise quem participa."
  }

  public var cloudConfirmationText: String {
    "O áudio das próximas reuniões, o seu microfone e a voz dos outros, será enviado à AssemblyAI, \(cloudRegion.inSentence). Ligue só se puder enviar."
  }

  /// De quem é a chave e quanto custa: cada reunião vai em duas faixas, e o serviço cobra por hora de
  /// áudio.
  public var cloudCostNote: String {
    "A chave é a da sua conta em assemblyai.com, que cobra o uso. Cada reunião vai em duas faixas: "
      + "cerca de US$\u{00A0}0,32 por hora de reunião, ou US$\u{00A0}0,42 com nomes e termos preferidos."
  }

  /// Ligada e sem chave, a nuvem não serve.
  public var cloudWarning: String? {
    transcribesInCloud && !cloud.hasKey
      ? "Sem chave, o motor deste Mac faz o texto e o painel avisa." : nil
  }

  /// A nota do motor local: sozinho ou como reserva da nuvem.
  public var engineNote: String {
    transcribesInCloud
      ? "Com a nuvem ligada, este motor é a reserva: faz o texto quando ela não responde. As mudanças valem a partir da próxima gravação."
      : "A transcrição roda neste Mac, e o áudio não sai dele. As mudanças valem a partir da próxima gravação."
  }

  /// O idioma escolhido chega a alguém: ao motor Apple ou à nuvem.
  public var languageIsUsed: Bool { engine.usesLanguage || transcribesInCloud }

  public var languageNote: String {
    if engine.usesLanguage { return "O idioma falado nas reuniões." }
    return transcribesInCloud
      ? "Vale para a nuvem. O Parakeet reconhece o idioma sozinho."
      : "Vale só para o motor Apple. O Parakeet reconhece o idioma sozinho."
  }

  /// Os termos preferidos chegam a alguém: ao motor local, à nuvem ou ao **ouvido como**, que
  /// troca as grafias no texto de qualquer motor.
  public var termsAreUsed: Bool { termsReachEngine || transcribesInCloud || hasTermAliases }

  /// Algum termo tem grafias de **ouvido como** (ticket 37).
  private var hasTermAliases: Bool {
    instructions.preferredTerms.contains { !$0.heardAs.isEmpty }
  }

  /// Quem usa a lista e como escrever o **ouvido como**.
  public var termsNote: String {
    "\(termsReachNote) Em qualquer motor, Auralink (ouvido como Or Link) troca essa grafia pelo termo."
  }

  /// A primeira grafia do **ouvido como** que não troca nada, e por quê. `nil` quando todas valem.
  public var termsWarning: String? {
    let ignored = TermAliases(instructions: instructions).ignored
    guard let first = ignored.first else { return nil }
    let reason =
      switch first.reason {
      case .sameAsTerm: "“\(first.alias)” já é o próprio termo e não troca nada."
      case .anotherTerm(let other): "“\(first.alias)” é o termo \(other), que fica como está."
      case .takenBy(let owner):
        "“\(first.alias)” já é de \(owner): em \(first.term) não troca nada."
      case .commonWord: "“\(first.alias)” é uma palavra comum e não troca nada."
      }
    return ignored.count == 1 ? reason : "\(reason) E mais \(ignored.count - 1)."
  }

  private var termsReachNote: String {
    if termsReachEngine {
      return transcribesInCloud
        ? "Um por linha: pessoas, empresas e termos que o motor e a nuvem devem preferir ao reconhecer."
        : "Um por linha: pessoas, empresas e termos que o motor deve preferir ao reconhecer."
    }
    return transcribesInCloud
      ? "O Parakeet v3 não usa esta lista; a nuvem usa."
      : "O Parakeet v3 não usa esta lista. Com o Parakeet Ultra, ela vale."
  }

  /// O que a organização diz do áudio: com a nuvem ligada, ele sai do Mac por outro caminho.
  private var organizationAudioNote: String {
    transcribesInCloud ? "A organização não envia o áudio." : "O áudio não sai do Mac."
  }

  /// A nota do modo API sobre o que sai.
  public var apiPrivacyNote: String {
    let audio = transcribesInCloud ? "a organização não envia o áudio" : "o áudio fica no Mac"
    return
      "Sai só o texto da reunião; \(audio). O teste também é cobrado na conta da API, uma fração de centavo."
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
      + "organizada: resumo, decisões, tarefas e falas limpas. \(organizationAudioNote)"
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
      format: MarkdownFormat(timestamps: timestamps), engine: engine, guidance: guidanceText,
      extraSections: extraSections, localCleanup: localCleanup)
  }

  // MARK: Organização pelo Claude (ticket 29)

  /// As seções que entram com um clique.
  public static let sectionSuggestions = [
    "Riscos", "Perguntas em aberto", "Próximos passos por pessoa", "Objeções do cliente",
  ]

  public var canAddSection: Bool { extraSections.count < OrganizationGuidance.maximumSections }

  /// As sugestões que ainda não entraram; nenhuma com a lista cheia.
  public var suggestedSections: [String] {
    guard canAddSection else { return [] }
    return Self.sectionSuggestions.filter { suggestion in
      !extraSections.contains { $0.lowercased() == suggestion.lowercased() }
    }
  }

  /// Acrescenta uma seção extra. `false`, com o motivo em `sectionProblem`, se o nome não vale.
  @discardableResult
  public func addSection(_ name: String) -> Bool {
    do throws(OrganizationGuidance.SectionProblem) {
      extraSections.append(try OrganizationGuidance.sectionName(name, among: extraSections))
      sectionProblem = nil
      saveInstructions()
      return true
    } catch {
      sectionProblem = error
      return false
    }
  }

  /// Return no campo, ou o botão **Adicionar**. O campo vazio não faz nada.
  public func addDraftSection() {
    guard !sectionDraft.allSatisfy(\.isWhitespace) else { return }
    if addSection(sectionDraft) { sectionDraft = "" }
  }

  public func removeSection(_ name: String) {
    extraSections.removeAll { $0 == name }
    sectionProblem = nil
    saveInstructions()
  }

  /// "120 de 1.500 caracteres".
  public var guidanceCountText: String {
    "\(Self.count(guidanceText.count)) de \(Self.count(OrganizationGuidance.maximumTextLength)) "
      + "caracteres"
  }

  /// O que a janela diz quando nem tudo o que está no campo vai ao Claude.
  public var guidanceWarning: String? {
    if AnthropicAPI.looksLikeKey(guidanceText) {
      return "Isso parece uma chave, e as orientações não são guardadas. Cole a chave no campo "
        + "Chave, em Arquivos."
    }
    guard guidanceText.count > OrganizationGuidance.maximumTextLength else { return nil }
    return
      "Só os primeiros \(Self.count(OrganizationGuidance.maximumTextLength)) caracteres vão ao "
      + "Claude."
  }

  /// O `.md` organizado de exemplo com as seções extras de agora.
  public var organizedPreview: String { MarkdownPreview.organized(instructions: instructions) }

  private static func count(_ value: Int) -> String {
    value.formatted(.number.locale(Locale(identifier: "pt_BR")))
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

  /// Os nomes e termos preferidos chegam ao motor da próxima gravação. Só não chegam ao Parakeet
  /// v3, que segue em uso até o Ultra chegar (ticket 31).
  public var termsReachEngine: Bool { engine != .parakeet || !parakeetModel.usesPrevious }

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
