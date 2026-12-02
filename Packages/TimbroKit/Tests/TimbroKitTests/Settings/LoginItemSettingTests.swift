import Foundation
import Testing

@testable import TimbroKit

/// Um registrador de mentira: guarda o que foi pedido e responde o que o teste manda.
@MainActor
private final class FakeRegistrar: LoginItemRegistrar {
  struct Denied: LocalizedError {
    var errorDescription: String? { "o macOS recusou" }
  }

  var status: LoginItemStatus = .notRegistered
  var failsToRegister = false
  var calls: [String] = []

  func register() throws {
    calls.append("register")
    if failsToRegister { throw Denied() }
    status = .enabled
  }

  func unregister() throws {
    calls.append("unregister")
    status = .notRegistered
  }

  func openSystemSettings() { calls.append("openSystemSettings") }
}

@Suite("Abrir ao iniciar sessão")
@MainActor
struct LoginItemSettingTests {
  /// Uma abertura do app: as mesmas preferências e o mesmo macOS.
  private func launch(
    _ store: TestDefaults, _ registrar: FakeRegistrar, installed: Bool = true
  ) -> LoginItemSetting {
    let setting = LoginItemSetting(
      preferences: Preferences(defaults: store.defaults), registrar: registrar,
      isInstalled: installed)
    setting.applyAtLaunch()
    return setting
  }

  @Test("no primeiro uso do app instalado, registra e fica ligado")
  func firstLaunchRegisters() {
    let store = TestDefaults()
    defer { store.cleanUp() }
    let registrar = FakeRegistrar()

    let setting = launch(store, registrar)

    #expect(registrar.calls == ["register"])
    #expect(setting.isOn)
    #expect(setting.canChange)
    #expect(setting.notice == nil)
    #expect(Preferences(defaults: store.defaults).openAtLogin)
  }

  @Test("depois do primeiro uso, abrir o app não registra de novo")
  func laterLaunchesDoNotRegisterAgain() {
    let store = TestDefaults()
    defer { store.cleanUp() }
    let registrar = FakeRegistrar()
    _ = launch(store, registrar)

    let setting = launch(store, registrar)

    #expect(registrar.calls == ["register"])
    #expect(setting.isOn)
  }

  @Test("tirado em Ajustes do Sistema, o app respeita: não registra de novo e mostra desligado")
  func removedInSystemSettingsStaysRemoved() {
    let store = TestDefaults()
    defer { store.cleanUp() }
    let registrar = FakeRegistrar()
    _ = launch(store, registrar)
    registrar.status = .notRegistered

    let setting = launch(store, registrar)

    #expect(registrar.calls == ["register"])
    #expect(!setting.isOn)
    #expect(!Preferences(defaults: store.defaults).openAtLogin)
  }

  @Test("desligar no interruptor remove o registro, e continua desligado depois de reabrir")
  func switchingOff() {
    let store = TestDefaults()
    defer { store.cleanUp() }
    let registrar = FakeRegistrar()
    let first = launch(store, registrar)

    first.setOpenAtLogin(false)
    #expect(!first.isOn)
    #expect(!Preferences(defaults: store.defaults).openAtLogin)

    let second = launch(store, registrar)
    #expect(!second.isOn)
    #expect(registrar.calls == ["register", "unregister"])

    second.setOpenAtLogin(true)
    #expect(second.isOn)
    #expect(Preferences(defaults: store.defaults).openAtLogin)
    #expect(registrar.calls == ["register", "unregister", "register"])
  }

  @Test("desligado antes do primeiro uso, o app instalado não registra")
  func offBeforeFirstUse() {
    let store = TestDefaults()
    defer { store.cleanUp() }
    Preferences(defaults: store.defaults).openAtLogin = false
    let registrar = FakeRegistrar()

    let setting = launch(store, registrar)

    #expect(registrar.calls == [])
    #expect(!setting.isOn)
  }

  @Test("se o macOS já tem o item no primeiro uso, não registra outra vez")
  func alreadyRegisteredOnFirstUse() {
    let store = TestDefaults()
    defer { store.cleanUp() }
    let registrar = FakeRegistrar()
    registrar.status = .enabled

    let setting = launch(store, registrar)

    #expect(registrar.calls == [])
    #expect(setting.isOn)
  }

  @Test("um build de desenvolvimento nunca registra, nem gasta o primeiro uso do app instalado")
  func developmentBuildNeverTouchesTheSystem() {
    let store = TestDefaults()
    defer { store.cleanUp() }
    let registrar = FakeRegistrar()

    let development = launch(store, registrar, installed: false)
    development.setOpenAtLogin(false)
    development.setOpenAtLogin(true)
    development.refresh()

    #expect(registrar.calls == [])
    #expect(!development.canChange)
    #expect(development.notice == .developmentBuild)

    _ = launch(store, registrar)
    #expect(registrar.calls == ["register"])
  }

  @Test("o build de desenvolvimento mostra a escolha guardada, sem mudá-la")
  func developmentBuildShowsTheStoredChoice() {
    let store = TestDefaults()
    defer { store.cleanUp() }
    let registrar = FakeRegistrar()
    launch(store, registrar).setOpenAtLogin(false)
    registrar.status = .enabled

    let development = launch(store, registrar, installed: false)

    #expect(!development.isOn)
    #expect(!Preferences(defaults: store.defaults).openAtLogin)
  }

  @Test("bloqueado pelo macOS: fica ligado, com o aviso, e some quando a pessoa libera")
  func blockedBySystem() {
    let store = TestDefaults()
    defer { store.cleanUp() }
    let registrar = FakeRegistrar()
    _ = launch(store, registrar)
    registrar.status = .requiresApproval

    let setting = launch(store, registrar)

    #expect(setting.isOn)
    #expect(setting.notice == .requiresApproval)
    #expect(registrar.calls == ["register"])
    setting.openSystemSettings()
    #expect(registrar.calls == ["register", "openSystemSettings"])

    registrar.status = .enabled
    setting.refresh()
    #expect(setting.notice == nil)
  }

  @Test("se o primeiro registro falha, mostra por quê e tenta de novo na próxima abertura")
  func failedFirstRegisterRetries() {
    let store = TestDefaults()
    defer { store.cleanUp() }
    let registrar = FakeRegistrar()
    registrar.failsToRegister = true

    let first = launch(store, registrar)
    #expect(!first.isOn)
    #expect(first.notice == .failed("o macOS recusou"))
    #expect(Preferences(defaults: store.defaults).openAtLogin)
    first.refresh()
    #expect(first.notice == .failed("o macOS recusou"))
    #expect(Preferences(defaults: store.defaults).openAtLogin)

    registrar.failsToRegister = false
    let second = launch(store, registrar)
    #expect(second.isOn)
    #expect(second.notice == nil)
  }

  @Test("se ligar no interruptor falha, ele volta a desligado e diz por quê")
  func failedSwitchOn() {
    let store = TestDefaults()
    defer { store.cleanUp() }
    let registrar = FakeRegistrar()
    let setting = launch(store, registrar)
    setting.setOpenAtLogin(false)
    registrar.failsToRegister = true

    setting.setOpenAtLogin(true)

    #expect(!setting.isOn)
    #expect(setting.notice == .failed("o macOS recusou"))
    #expect(!Preferences(defaults: store.defaults).openAtLogin)

    registrar.failsToRegister = false
    setting.setOpenAtLogin(true)
    #expect(setting.isOn)
    #expect(setting.notice == nil)
  }
}
