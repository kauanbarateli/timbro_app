import Foundation
import TimbroKit

/// As preferências do app, uma só para a janela de Ajustes e para a sessão. A sessão lê daqui a
/// cada gravação (pasta, instruções, **Manter áudio**), então uma mudança em Ajustes vale sem
/// reabrir o app.
enum AppPreferences {
  nonisolated static let shared: Preferences = make()

  private nonisolated static func make() -> Preferences {
    #if DEBUG
      if let defaults = DebugPreferences.defaults() { return Preferences(defaults: defaults) }
    #endif
    return Preferences()
  }
}

#if DEBUG
  /// Só para desenvolvimento e evidências: um conjunto de preferências à parte, para o teste não
  /// tocar nas preferências de verdade do Kauan.
  ///
  /// - `--preferences-suite <nome>`: usa o `UserDefaults(suiteName:)` com esse nome. Reabrir o app
  ///   com o mesmo nome mostra as preferências persistidas (`docs/evidencias/18/`).
  /// - `--fake-session` sem a opção acima: um conjunto próprio, apagado a cada abertura.
  enum DebugPreferences {
    nonisolated static let fakeSuiteName = "com.kauanbarateli.timbro.debug-fakes"

    nonisolated static func defaults() -> UserDefaults? {
      let args = CommandLine.arguments
      if let index = args.firstIndex(of: "--preferences-suite"), index + 1 < args.count {
        return UserDefaults(suiteName: args[index + 1])
      }
      if args.contains("--fake-session") {
        UserDefaults(suiteName: fakeSuiteName)?.removePersistentDomain(forName: fakeSuiteName)
        return UserDefaults(suiteName: fakeSuiteName)
      }
      return nil
    }
  }
#endif
