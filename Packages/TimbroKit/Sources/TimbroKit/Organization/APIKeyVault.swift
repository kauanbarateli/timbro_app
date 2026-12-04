import Foundation
import Security
import Synchronization

/// Onde fica a chave da API (ticket 21): no Keychain do macOS (`KeychainAPIKeyVault`) ou, nos testes
/// e no modo falso, só na memória (`MemoryAPIKeyVault`). Nunca em preferências, arquivo ou log.
public protocol APIKeyVault: Sendable {
  /// Se há uma chave guardada, sem lê-la: abrir as Configurações não faz o macOS pedir nada.
  func hasKey() -> Bool
  func read() throws -> String?
  func save(_ key: String) throws
  func remove() throws
}

/// O código do Keychain, sem nada do que estava sendo guardado.
public struct KeychainError: Error, Equatable, Sendable {
  public var status: OSStatus

  public init(status: OSStatus) {
    self.status = status
  }
}

/// Um item de senha genérica no Keychain de login, que só o Timbro lê sem o macOS perguntar. No
/// Acesso às Chaves ele aparece com o rótulo, por exemplo "Timbro: chave da API da Anthropic".
public struct KeychainAPIKeyVault: APIKeyVault {
  public static let appService = "com.kauanbarateli.timbro.anthropic-api"
  public static let account = "api-key"
  public static let anthropicLabel = "Timbro: chave da API da Anthropic"

  private let service: String
  private let label: String

  /// Os testes que precisam do Keychain de verdade usam um serviço só deles. Cada chave tem o seu
  /// serviço e o seu rótulo (a da nuvem, no ticket 34).
  public init(service: String = appService, label: String = anthropicLabel) {
    self.service = service
    self.label = label
  }

  private var item: [String: Any] {
    [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: service,
      kSecAttrAccount as String: Self.account,
    ]
  }

  public func hasKey() -> Bool {
    var query = item
    query[kSecMatchLimit as String] = kSecMatchLimitOne
    query[kSecReturnAttributes as String] = true
    var found: CFTypeRef?
    return SecItemCopyMatching(query as CFDictionary, &found) == errSecSuccess
  }

  public func read() throws -> String? {
    var query = item
    query[kSecMatchLimit as String] = kSecMatchLimitOne
    query[kSecReturnData as String] = true
    var found: CFTypeRef?
    let status = SecItemCopyMatching(query as CFDictionary, &found)
    if status == errSecItemNotFound { return nil }
    guard status == errSecSuccess, let data = found as? Data else {
      throw KeychainError(status: status)
    }
    return String(decoding: data, as: UTF8.self)
  }

  public func save(_ key: String) throws {
    let value: [String: Any] = [
      kSecValueData as String: Data(key.utf8), kSecAttrLabel as String: label,
    ]
    var status = SecItemUpdate(item as CFDictionary, value as CFDictionary)
    if status == errSecItemNotFound {
      status = SecItemAdd(item.merging(value) { $1 } as CFDictionary, nil)
    }
    guard status == errSecSuccess else { throw KeychainError(status: status) }
  }

  public func remove() throws {
    let status = SecItemDelete(item as CFDictionary)
    guard status == errSecSuccess || status == errSecItemNotFound else {
      throw KeychainError(status: status)
    }
  }
}

/// A chave só na memória, para os testes e o modo falso: o Keychain de quem usa o Mac não é tocado.
/// Como a conexão, não se deixa imprimir.
public final class MemoryAPIKeyVault: APIKeyVault, CustomStringConvertible,
  CustomDebugStringConvertible, CustomReflectable
{
  private let stored: Mutex<String?>

  public init(_ key: String? = nil) {
    stored = Mutex(key)
  }

  public func hasKey() -> Bool { stored.withLock { $0 != nil } }
  public func read() throws -> String? { stored.withLock { $0 } }
  public func save(_ key: String) throws { stored.withLock { $0 = key } }
  public func remove() throws { stored.withLock { $0 = nil } }

  public var description: String { "MemoryAPIKeyVault" }
  public var debugDescription: String { description }
  public var customMirror: Mirror { Mirror(self, children: [:]) }
}
