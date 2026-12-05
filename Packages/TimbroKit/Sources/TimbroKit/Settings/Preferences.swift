import Foundation

/// As preferências do app que a sessão lê (especificação, seções 7, 11 e 12), guardadas em
/// `UserDefaults`. É uma visão sobre o `UserDefaults`, sem estado próprio: duas instâncias sobre o
/// mesmo `UserDefaults` enxergam o mesmo, e a sessão lê de novo a cada uso, então uma mudança em
/// Configurações vale sem reabrir o app.
public struct Preferences: Sendable {
  enum Key {
    static let destination = "files.destinationFolder"
    static let keepAudio = "files.keepAudio"
    static let organizeWithClaude = "files.organizeWithClaude"
    static let organizationProvider = "files.organizationProvider"
    static let apiModel = "files.apiModel"
    static let apiBaseURL = "files.apiBaseURL"
    static let instructions = "instructions.local"
    static let iconStyle = "appearance.iconStyle"
    static let openAtLogin = "general.openAtLogin"
    static let openAtLoginApplied = "general.openAtLoginApplied"
    static let liveTranscription = "processing.liveTranscription"
    static let cloudTranscription = "processing.cloudTranscription"
    static let cloudPrivacyConfirmed = "processing.cloudPrivacyConfirmed"
    static let cloudRegion = "processing.cloudRegion"
    static let cloudModel = "processing.cloudModel"
    static let audioPrepFilter = "processing.audioPrep.filter"
    static let audioPrepSilenceCut = "processing.audioPrep.silenceCut"
    static let audioPrepEchoCancel = "processing.audioPrep.echoCancel"
  }

  /// `~/Documents/Reuniões`, a pasta padrão dos arquivos.
  public static var defaultDestination: URL {
    URL.documentsDirectory.appending(path: "Reuniões", directoryHint: .isDirectory)
  }

  /// O `UserDefaults` é seguro entre threads (a documentação garante), mas não declara `Sendable`.
  private nonisolated(unsafe) let defaults: UserDefaults

  public init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
  }

  /// Onde o ícone flutuante guarda a posição: nas mesmas preferências do resto. Um conjunto à parte
  /// (`--preferences-suite`, o modo falso) leva a posição junto, e um teste que arrasta o ícone não
  /// mexe no lugar em que o Kauan deixou o dele.
  public var placementStore: UserDefaultsPlacementStore {
    UserDefaultsPlacementStore(defaults: defaults)
  }

  /// A pasta escolhida em Configurações › Arquivos, ou `nil` para a padrão.
  public var destinationFolder: URL? {
    get {
      guard let path = defaults.string(forKey: Key.destination), !path.isEmpty else { return nil }
      return URL(filePath: path, directoryHint: .isDirectory)
    }
    nonmutating set {
      if let newValue {
        defaults.set(newValue.path, forKey: Key.destination)
      } else {
        defaults.removeObject(forKey: Key.destination)
      }
    }
  }

  /// Para onde a sessão exporta o Markdown: a pasta escolhida, ou a padrão.
  public var effectiveDestination: URL { destinationFolder ?? Self.defaultDestination }

  /// **Manter áudio** (D16): guarda a pasta da sessão depois de salvar. Desligado por padrão.
  public var keepAudio: Bool {
    get { defaults.bool(forKey: Key.keepAudio) }
    nonmutating set { defaults.set(newValue, forKey: Key.keepAudio) }
  }

  /// **Organizar com o Claude** (D19), em Configurações › Arquivos: o texto de cada reunião salva
  /// vai ao Claude, pelo caminho de `organizationProvider`. Desligado por padrão (D20): quem instala
  /// o Timbro escolhe mandar o texto. Quem já tem a escolha guardada continua com ela.
  public var organizeWithClaude: Bool {
    get { defaults.bool(forKey: Key.organizeWithClaude) }
    nonmutating set { defaults.set(newValue, forKey: Key.organizeWithClaude) }
  }

  /// Quem organiza (ticket 21): o Claude Code do Mac, o padrão, ou a API com uma chave. A chave
  /// não fica aqui, e sim no Keychain (`APIKeyVault`).
  public var organizationProvider: OrganizationProvider {
    get {
      defaults.string(forKey: Key.organizationProvider)
        .flatMap(OrganizationProvider.init(rawValue:)) ?? .claudeCode
    }
    nonmutating set { defaults.set(newValue.rawValue, forKey: Key.organizationProvider) }
  }

  /// O modelo da API como a pessoa o digitou; vazio, o padrão.
  public var apiModel: String {
    get { defaults.string(forKey: Key.apiModel) ?? "" }
    nonmutating set { storeAPIText(newValue, forKey: Key.apiModel) }
  }

  public var effectiveAPIModel: String {
    apiModel.isEmpty ? AnthropicAPI.defaultModel : apiModel
  }

  /// A URL da API como a pessoa a digitou; vazia, a da Anthropic.
  public var apiBaseURL: String {
    get { defaults.string(forKey: Key.apiBaseURL) ?? "" }
    nonmutating set { storeAPIText(newValue, forKey: Key.apiBaseURL) }
  }

  public var effectiveAPIBaseURL: String {
    apiBaseURL.isEmpty ? AnthropicAPI.defaultBaseURL : apiBaseURL
  }

  /// Uma chave colada num destes campos não vai para o disco.
  private func storeAPIText(_ text: String, forKey key: String) {
    let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
    if value.isEmpty || AnthropicAPI.looksLikeKey(value) {
      defaults.removeObject(forKey: key)
    } else {
      defaults.set(value, forKey: key)
    }
  }

  /// **Abrir ao iniciar sessão**, em Configurações › Geral. Ligado por padrão. Quem leva a escolha
  /// ao macOS é o `LoginItemSetting`.
  public var openAtLogin: Bool {
    get { defaults.object(forKey: Key.openAtLogin) as? Bool ?? true }
    nonmutating set { defaults.set(newValue, forKey: Key.openAtLogin) }
  }

  /// O app instalado já levou a escolha acima ao macOS uma vez. Daí em diante ele não se registra
  /// sozinho de novo.
  public var openAtLoginApplied: Bool {
    get { defaults.bool(forKey: Key.openAtLoginApplied) }
    nonmutating set { defaults.set(newValue, forKey: Key.openAtLoginApplied) }
  }

  /// Transcrever cada faixa enquanto grava (ticket 28). Ligado por padrão e sem controle em
  /// Configurações: `defaults write com.kauanbarateli.timbro processing.liveTranscription -bool
  /// false` volta a transcrever só ao parar. Lido ao iniciar uma gravação e ao recuperar uma.
  public var liveTranscription: Bool {
    get { defaults.object(forKey: Key.liveTranscription) as? Bool ?? true }
    nonmutating set { defaults.set(newValue, forKey: Key.liveTranscription) }
  }

  /// Passa-altas, nivelamento e limitador na cópia que vai ao motor (ticket 40). Desligado por
  /// padrão, porque não passou na medida (`docs/evidencias/40`), e sem controle em Configurações:
  /// `defaults write com.kauanbarateli.timbro processing.audioPrep.filter -bool true` liga. Lido ao
  /// processar uma gravação.
  public var audioPrepFilter: Bool {
    get { defaults.object(forKey: Key.audioPrepFilter) as? Bool ?? false }
    nonmutating set { defaults.set(newValue, forKey: Key.audioPrepFilter) }
  }

  /// Corte das pausas longas na cópia que vai ao motor (ticket 39). Desligado por padrão, porque não
  /// passou na medida (`docs/evidencias/39`):
  /// `defaults write com.kauanbarateli.timbro processing.audioPrep.silenceCut -bool true` liga, se o
  /// detector de voz estiver no disco. Lido ao processar uma gravação.
  public var audioPrepSilenceCut: Bool {
    get { defaults.object(forKey: Key.audioPrepSilenceCut) as? Bool ?? false }
    nonmutating set { defaults.set(newValue, forKey: Key.audioPrepSilenceCut) }
  }

  /// Cancelamento do eco da reunião na cópia do microfone que vai ao motor (ticket 41). Ligado por
  /// padrão (`docs/evidencias/41`), com as duas faixas e o modelo no disco:
  /// `defaults write com.kauanbarateli.timbro processing.audioPrep.echoCancel -bool false`
  /// desliga. Lido ao processar uma gravação.
  public var audioPrepEchoCancel: Bool {
    get { defaults.object(forKey: Key.audioPrepEchoCancel) as? Bool ?? true }
    nonmutating set { defaults.set(newValue, forKey: Key.audioPrepEchoCancel) }
  }

  /// **Transcrever na nuvem** (ticket 34), em Configurações › Transcrição. Desligado por padrão: o
  /// áudio só sai do Mac para quem liga.
  public var transcribesInCloud: Bool {
    get { defaults.bool(forKey: Key.cloudTranscription) }
    nonmutating set { defaults.set(newValue, forKey: Key.cloudTranscription) }
  }

  /// A pessoa leu o aviso de que o áudio sai do Mac e confirmou, na primeira vez que ligou.
  public var cloudPrivacyConfirmed: Bool {
    get { defaults.bool(forKey: Key.cloudPrivacyConfirmed) }
    nonmutating set { defaults.set(newValue, forKey: Key.cloudPrivacyConfirmed) }
  }

  /// Onde o serviço processa: a UE, salvo `defaults write com.kauanbarateli.timbro
  /// processing.cloudRegion us`.
  public var cloudRegion: CloudRegion {
    defaults.string(forKey: Key.cloudRegion).flatMap(CloudRegion.init(rawValue:))
      ?? CloudSettings.defaultRegion
  }

  /// O modelo do serviço, trocável só por `defaults write com.kauanbarateli.timbro
  /// processing.cloudModel <modelo>`; vazio, o padrão.
  public var cloudModel: String {
    let stored =
      defaults.string(forKey: Key.cloudModel)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    return stored.isEmpty ? CloudSettings.defaultModel : stored
  }

  /// O serviço, a região e o modelo de agora, com a nuvem ligada ou não: é o que **Testar** usa.
  public var cloudChoice: CloudSettings {
    CloudSettings(service: .assemblyAI, region: cloudRegion, model: cloudModel)
  }

  /// O que uma gravação que começa agora congela: a escolha, ou `nil` com a nuvem desligada.
  public var cloudSettings: CloudSettings? { transcribesInCloud ? cloudChoice : nil }

  /// O formato do ícone flutuante, aplicado em Configurações › Aparência. Sem nada guardado, ou
  /// com um nome que este app não conhece (de uma versão mais nova), vale o Redondo.
  public var iconStyle: IconStyle {
    get {
      defaults.string(forKey: Key.iconStyle).flatMap(IconStyle.init(rawValue:)) ?? .default
    }
    nonmutating set { defaults.set(newValue.rawValue, forKey: Key.iconStyle) }
  }

  /// As instruções do modo Local. Sem nada guardado, ou com o que não se lê, vale o padrão.
  public var instructions: LocalInstructions {
    get {
      guard
        let data = defaults.data(forKey: Key.instructions),
        let stored = try? JSONDecoder().decode(LocalInstructions.self, from: data)
      else { return LocalInstructions() }
      return stored
    }
    nonmutating set {
      if let data = try? JSONEncoder().encode(newValue.storable) {
        defaults.set(data, forKey: Key.instructions)
      }
    }
  }
}
