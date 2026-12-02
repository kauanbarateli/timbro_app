import Foundation

/// Como o host responde. `appClosed` simula o timbro-bridge sem o app aberto (B1).
public enum HostMode: String, Codable, Sendable, CaseIterable {
  case normal
  case appClosed = "app_closed"
  case idle
}

/// Estado que o operador muda de fora, por `timbro-spike-host cenario|modo`, sem reiniciar o Firefox.
/// Vive em `<base>/.controle.json`. O host relê a cada mensagem.
public struct Control: Codable, Sendable, Equatable {
  public var scenario: String
  public var mode: HostMode
  public var sessionId: String

  public static let initial = Control(scenario: "sem-cenario", mode: .normal, sessionId: UUID().uuidString.lowercased())

  public init(scenario: String, mode: HostMode, sessionId: String) {
    self.scenario = scenario
    self.mode = mode
    self.sessionId = sessionId
  }

  /// Só letras, números, hífen e sublinhado: o nome vira pasta.
  public static func sanitizedScenario(_ name: String) -> String {
    let allowed = Set("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_")
    let cleaned = String(name.map { allowed.contains($0) ? $0 : "_" }.prefix(60))
    return cleaned.isEmpty ? "sem-cenario" : cleaned
  }
}

public struct ControlStore: Sendable {
  public let baseDirectory: URL

  public init(baseDirectory: URL) {
    self.baseDirectory = baseDirectory
  }

  var fileURL: URL { baseDirectory.appendingPathComponent(".controle.json") }

  public func load() -> Control {
    guard let data = try? Data(contentsOf: fileURL), let control = try? JSONDecoder().decode(Control.self, from: data) else {
      return .initial
    }
    return control
  }

  public func save(_ control: Control) throws {
    try FileManager.default.createDirectory(at: baseDirectory, withIntermediateDirectories: true)
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    try encoder.encode(control).write(to: fileURL, options: .atomic)
  }

  /// Trocar de cenário sorteia uma sessão nova, como se a gravação recomeçasse.
  public func setScenario(_ name: String) throws {
    var control = load()
    control.scenario = Control.sanitizedScenario(name)
    control.sessionId = UUID().uuidString.lowercased()
    try save(control)
  }

  public func setMode(_ mode: HostMode) throws {
    var control = load()
    control.mode = mode
    try save(control)
  }
}
