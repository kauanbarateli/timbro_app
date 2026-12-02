#if DEBUG
  import Foundation
  import TimbroKit

  /// O registrador falso do `--fake-session`, do `--preferences-suite` e do `--render-settings`:
  /// nada chega ao macOS. Com um `UserDefaults`, o estado fica nele e sobrevive a fechar e abrir o
  /// app, como o registro de verdade.
  final class FakeLoginItem: LoginItemRegistrar {
    struct Refused: LocalizedError {
      var errorDescription: String? { "recusado pelo registrador falso." }
    }

    private static let statusKey = "debug.fakeLoginItem.status"

    private let defaults: UserDefaults?
    private var current: LoginItemStatus
    /// O próximo `register` falha.
    var failsNextRegister = false
    /// O que o app pediu, para o `dump-state`.
    private(set) var calls: [String] = []

    init(defaults: UserDefaults? = nil, status: LoginItemStatus = .notRegistered) {
      self.defaults = defaults
      current =
        defaults?.string(forKey: Self.statusKey).flatMap(LoginItemStatus.init(rawValue:)) ?? status
    }

    /// O registrador que acompanha as preferências à parte, ou `nil` quando valem as de verdade.
    static func forIsolatedPreferences() -> FakeLoginItem? {
      DebugPreferences.defaults.map { FakeLoginItem(defaults: $0) }
    }

    var status: LoginItemStatus {
      get { current }
      set {
        current = newValue
        defaults?.set(newValue.rawValue, forKey: Self.statusKey)
      }
    }

    func register() throws {
      calls.append("register")
      if failsNextRegister {
        failsNextRegister = false
        throw Refused()
      }
      status = .enabled
    }

    func unregister() throws {
      calls.append("unregister")
      status = .notRegistered
    }

    func openSystemSettings() { calls.append("openSystemSettings") }
  }
#endif
