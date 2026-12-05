import TimbroKit

/// O modelo da limpeza no Mac (ticket 42), um só para a janela de Configurações e para a sessão:
/// o do Apple Intelligence ou, no modo falso, um falso (`DebugCleanup`).
enum AppCleanup {
  static let model: any CleanupModel = makeModel()

  private static func makeModel() -> any CleanupModel {
    #if DEBUG
      if DebugFakes.isEnabled { return DebugCleanup.shared }
    #endif
    return AppleCleanupModel()
  }
}
