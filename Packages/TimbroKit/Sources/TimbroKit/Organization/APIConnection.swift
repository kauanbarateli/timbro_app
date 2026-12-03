import Foundation

/// Quem organiza a reunião, escolhido em Configurações › Arquivos (ticket 21).
public enum OrganizationProvider: String, CaseIterable, Sendable {
  /// O Claude Code do Mac, logado no plano (D19).
  case claudeCode = "claude-code"
  /// A Messages API da Anthropic, com uma chave.
  case api
}

/// Com o que falar com a API: a chave, a URL e o modelo. A chave não se deixa imprimir, nem em
/// `String(describing:)` nem em `dump`.
public struct APIConnection: Sendable, CustomStringConvertible, CustomDebugStringConvertible,
  CustomReflectable
{
  public var key: String
  public var baseURL: URL
  public var model: String

  public init(key: String, baseURL: URL, model: String) {
    self.key = key
    self.baseURL = baseURL
    self.model = model
  }

  public var description: String { "APIConnection(\(model))" }
  public var debugDescription: String { description }
  public var customMirror: Mirror { Mirror(self, children: ["model": model]) }

  /// O que as Configurações guardam, com a chave do cofre, lida agora. Pode esperar o macOS: não é
  /// para a thread principal.
  public static func resolve(preferences: Preferences, vault: any APIKeyVault)
    throws(OrganizationFailure) -> APIConnection
  {
    guard let baseURL = AnthropicAPI.baseURL(from: preferences.effectiveAPIBaseURL) else {
      throw .api(.invalidURL)
    }
    let stored: String?
    do {
      stored = try vault.read()
    } catch {
      let status = (error as? KeychainError)?.status ?? 0
      Log.session.error("API: Keychain \(status, privacy: .public)")
      throw .api(.keychain)
    }
    guard let key = stored, !key.isEmpty else { throw .api(.missingKey) }
    return APIConnection(key: key, baseURL: baseURL, model: preferences.effectiveAPIModel)
  }
}

extension AnthropicAPI {
  /// A URL como a pessoa a digitou, ou `nil` se não serve. A chave vai num cabeçalho: só `https`,
  /// ou `http` para este próprio Mac, e nada de usuário, senha, consulta ou fragmento.
  public static func baseURL(from text: String) -> URL? {
    guard
      let components = URLComponents(string: text.trimmingCharacters(in: .whitespacesAndNewlines)),
      let scheme = components.scheme?.lowercased(), let host = components.host?.lowercased(),
      !host.isEmpty, components.user == nil, components.password == nil, components.query == nil,
      components.fragment == nil,
      scheme == "https"
        || (scheme == "http" && ["localhost", "127.0.0.1", "::1", "[::1]"].contains(host))
    else { return nil }
    return components.url
  }

  /// Uma chave da Anthropic colada no campo errado. O que passar por aqui não é guardado.
  static func looksLikeKey(_ text: String) -> Bool { text.contains("sk-ant-") }
}

extension MeetingOrganizer {
  /// Segue a escolha das Configurações, lida no começo de cada reunião (ticket 21). A chave só sai
  /// do cofre quando a API vai mesmo ser usada. `tuning` são os ajustes que só se mudam por
  /// `defaults` (ticket 30): sem nenhum, três chamadas ao mesmo tempo.
  public static func chosen(
    preferences: Preferences, vault: any APIKeyVault,
    claudeCode: @escaping @Sendable () throws -> any ClaudeRunning,
    api: @escaping @Sendable (APIConnection) -> any ClaudeRunning = { AnthropicAPI($0) },
    tuning: @escaping @Sendable () -> OrganizationTuning = { .read(from: .standard) }
  ) -> MeetingOrganizer {
    MeetingOrganizer(
      resolving: {
        switch preferences.organizationProvider {
        case .claudeCode: try claudeCode()
        case .api: api(try APIConnection.resolve(preferences: preferences, vault: vault))
        }
      }, tuning: tuning)
  }
}
