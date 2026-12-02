import ServiceManagement
import TimbroKit

/// O item de início de sessão do próprio app, pelo `SMAppService.mainApp` do macOS.
final class SystemLoginItem: LoginItemRegistrar {
  var status: LoginItemStatus {
    switch SMAppService.mainApp.status {
    case .notRegistered: .notRegistered
    case .enabled: .enabled
    case .requiresApproval: .requiresApproval
    case .notFound: .notFound
    @unknown default: .notFound
    }
  }

  func register() throws {
    Log.ui.info("Registrando o Timbro para abrir ao iniciar sessão")
    try SMAppService.mainApp.register()
  }

  func unregister() throws {
    Log.ui.info("Removendo o Timbro dos itens de início de sessão")
    try SMAppService.mainApp.unregister()
  }

  func openSystemSettings() { SMAppService.openSystemSettingsLoginItems() }
}

extension LoginItemSetting {
  /// O **Abrir ao iniciar sessão** deste processo. Só o Timbro de `/Applications` (o do
  /// `make install`) mexe no macOS: os builds de desenvolvimento têm o mesmo identificador e vivem
  /// em pastas que somem. No modo falso e com `--preferences-suite`, nada chega ao sistema.
  static func forThisApp() -> LoginItemSetting {
    #if DEBUG
      if let fake = FakeLoginItem.forIsolatedPreferences() {
        return LoginItemSetting(
          preferences: AppPreferences.shared, registrar: fake, isInstalled: true)
      }
    #endif
    return LoginItemSetting(
      preferences: AppPreferences.shared, registrar: SystemLoginItem(),
      isInstalled: BridgeInstaller().runsFromApplications)
  }
}
