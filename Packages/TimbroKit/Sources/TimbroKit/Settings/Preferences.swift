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
    static let instructions = "instructions.local"
    static let iconStyle = "appearance.iconStyle"
    static let openAtLogin = "general.openAtLogin"
    static let openAtLoginApplied = "general.openAtLoginApplied"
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
  /// vai ao Claude Code do Mac. Desligado por padrão (D20): quem instala o Timbro escolhe mandar o
  /// texto. Quem já tem a escolha guardada continua com ela.
  public var organizeWithClaude: Bool {
    get { defaults.bool(forKey: Key.organizeWithClaude) }
    nonmutating set { defaults.set(newValue, forKey: Key.organizeWithClaude) }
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
      if let data = try? JSONEncoder().encode(newValue) {
        defaults.set(data, forKey: Key.instructions)
      }
    }
  }
}
