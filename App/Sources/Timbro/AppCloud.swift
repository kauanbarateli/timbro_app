import Foundation
import TimbroKit

/// A chave da nuvem e quem fala com o serviço (ticket 34), um só para a janela de Configurações e
/// para a sessão.
enum AppCloud {
  /// No Keychain, num item separado do da Anthropic. Com a nuvem falsa (`--fake-session`,
  /// `--preferences-suite` ou `TIMBRO_FAKE_CLOUD`), um cofre só na memória: nenhum teste nem roteiro
  /// toca o Keychain de quem usa o Mac.
  nonisolated static let vault: any APIKeyVault = makeVault()

  /// O cliente do serviço escolhido, com a chave lida agora (pode esperar o Keychain). No modo
  /// falso, sem rede (`DebugCloud`).
  nonisolated static func transcriber(_ settings: CloudSettings) throws -> any CloudTranscriber {
    #if DEBUG
      if let fake = DebugCloud.shared {
        return try AssemblyAI.resolve(
          settings, vault: vault, configuration: fake.configuration, backoff: .milliseconds(100))
      }
    #endif
    return try AssemblyAI.resolve(settings, vault: vault)
  }

  /// Como a sessão usa a nuvem: **Transcrever na nuvem** é lido ao iniciar cada gravação.
  nonisolated static func configuration(preferences: Preferences) -> CloudConfiguration {
    var limits = CloudLimits()
    #if DEBUG
      if let fake = DebugCloud.shared { limits = fake.limits }
    #endif
    return CloudConfiguration(
      settings: { preferences.cloudSettings }, makeTranscriber: { try transcriber($0) },
      limits: limits,
      // **Transcrever de novo** só oferece a nuvem com o aviso confirmado e a chave guardada.
      isReady: { preferences.cloudPrivacyConfirmed && vault.hasKey() })
  }

  /// O que Configurações mostra: a chave guardada e o **Testar**.
  @MainActor static func access() -> CloudAccessModel {
    CloudAccessModel(
      preferences: AppPreferences.shared, vault: vault, makeTranscriber: { try transcriber($0) })
  }

  private nonisolated static func makeVault() -> any APIKeyVault {
    #if DEBUG
      if DebugCloud.shared != nil {
        // `TIMBRO_FAKE_CLOUD_KEY` semeia o cofre: o roteiro que reabre o app depois de um `kill -9`
        // precisa da chave de teste já na abertura. Vazia vale como ausente.
        let seed = ProcessInfo.processInfo.environment["TIMBRO_FAKE_CLOUD_KEY"]
        return MemoryAPIKeyVault(seed.flatMap { $0.isEmpty ? nil : $0 })
      }
    #endif
    return AssemblyAI.keychainVault()
  }
}
