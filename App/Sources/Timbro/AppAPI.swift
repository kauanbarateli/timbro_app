import Foundation
import TimbroKit

/// A chave da API e quem fala com ela (ticket 21), um só para a janela de Configurações e para a
/// organização.
enum AppAPI {
  /// No Keychain. Com `--fake-session` ou `--preferences-suite`, um cofre só na memória: nenhum
  /// teste nem roteiro toca o Keychain de quem usa o Mac.
  nonisolated static let vault: any APIKeyVault = makeVault()

  /// O cliente da Messages API com a conexão escolhida. No modo falso, sem rede (`DebugAPI`).
  nonisolated static func client(_ connection: APIConnection) -> AnthropicAPI {
    #if DEBUG
      if let fake = DebugAPI.shared {
        return AnthropicAPI(connection, configuration: fake.configuration)
      }
    #endif
    return AnthropicAPI(connection)
  }

  /// O que Configurações mostra: a chave guardada e o **Testar conexão**.
  @MainActor static func access() -> APIAccessModel {
    APIAccessModel(
      preferences: AppPreferences.shared, vault: vault,
      check: { try await client($0).testConnection() })
  }

  private nonisolated static func makeVault() -> any APIKeyVault {
    #if DEBUG
      if DebugPreferences.defaults != nil {
        // `TIMBRO_FAKE_API_KEY` semeia o cofre: o roteiro que reabre o app depois de um `kill -9`
        // precisa da chave de teste já na abertura. Vazia vale como ausente.
        let seed = ProcessInfo.processInfo.environment["TIMBRO_FAKE_API_KEY"]
        return MemoryAPIKeyVault(seed.flatMap { $0.isEmpty ? nil : $0 })
      }
    #endif
    return KeychainAPIKeyVault()
  }
}
