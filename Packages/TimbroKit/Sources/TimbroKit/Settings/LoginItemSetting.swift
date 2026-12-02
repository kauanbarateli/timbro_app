import Foundation
import Observation

/// O que o macOS diz do item de início de sessão do app (`SMAppService.Status`).
public enum LoginItemStatus: String, Sendable, Equatable {
  /// Não há registro.
  case notRegistered
  /// Registrado: o app abre ao iniciar sessão.
  case enabled
  /// Registrado, mas o macOS está bloqueando: a pessoa precisa permitir em Ajustes do Sistema.
  case requiresApproval
  /// O macOS não achou o app.
  case notFound

  public var isRegistered: Bool { self == .enabled || self == .requiresApproval }
}

/// Quem registra o app para abrir ao iniciar sessão. De verdade é o `SMAppService.mainApp`; nos
/// testes e no modo falso, um registrador de mentira.
@MainActor
public protocol LoginItemRegistrar: AnyObject {
  var status: LoginItemStatus { get }
  func register() throws
  func unregister() throws
  /// Abre Ajustes do Sistema na lista dos itens de início de sessão.
  func openSystemSettings()
}

/// **Abrir ao iniciar sessão** (decisão do Kauan, 02/12): ligado por padrão no primeiro uso do
/// Timbro instalado. Depois disso o app só registra ou remove quando a pessoa usa o interruptor, e o
/// que ela fizer em Ajustes do Sistema vale: o Timbro não se registra de novo por conta própria.
///
/// Só o app instalado em `/Applications` mexe no sistema. Um build de desenvolvimento, numa pasta
/// que some a cada limpeza e com o mesmo identificador do instalado, não registra, não remove e não
/// grava preferências.
@MainActor
@Observable
public final class LoginItemSetting {
  /// O que a janela explica abaixo do interruptor.
  public enum Notice: Equatable, Sendable {
    case developmentBuild
    case requiresApproval
    /// O macOS recusou o último pedido, com o motivo que ele deu.
    case failed(String)
  }

  /// O interruptor.
  public private(set) var isOn = false
  public private(set) var notice: Notice?
  /// O app está em `/Applications` (ou é um registrador falso, no modo de desenvolvimento).
  public let isInstalled: Bool
  /// Num build de desenvolvimento o interruptor fica parado.
  public var canChange: Bool { isInstalled }

  @ObservationIgnored private let preferences: Preferences
  @ObservationIgnored private let registrar: any LoginItemRegistrar
  /// O último pedido que o macOS recusou, enquanto o sistema continuar sem atendê-lo.
  @ObservationIgnored private var failure: (message: String, wanted: Bool)?

  public init(preferences: Preferences, registrar: any LoginItemRegistrar, isInstalled: Bool) {
    self.preferences = preferences
    self.registrar = registrar
    self.isInstalled = isInstalled
    isOn = preferences.openAtLogin
    notice = isInstalled ? nil : .developmentBuild
  }

  /// Ao abrir o app. No primeiro uso do app instalado, leva a escolha (ligado, por padrão) ao
  /// sistema; se o macOS recusar, tenta de novo na próxima abertura. Depois, só lê.
  public func applyAtLaunch() {
    guard isInstalled, !preferences.openAtLoginApplied else { return refresh() }
    let wanted = preferences.openAtLogin
    ask(for: wanted)
    if registrar.status.isRegistered == wanted { preferences.openAtLoginApplied = true }
    refresh()
  }

  /// O interruptor da janela.
  public func setOpenAtLogin(_ value: Bool) {
    guard isInstalled else { return }
    preferences.openAtLoginApplied = true
    ask(for: value)
    refresh()
  }

  /// Relê o sistema, por exemplo quando a pessoa volta de Ajustes do Sistema.
  public func refresh() {
    guard isInstalled else {
      isOn = preferences.openAtLogin
      notice = .developmentBuild
      return
    }
    let status = registrar.status
    // Passado o primeiro uso, a escolha guardada acompanha o sistema.
    if preferences.openAtLoginApplied { preferences.openAtLogin = status.isRegistered }
    isOn = status.isRegistered
    if let failure, failure.wanted == status.isRegistered { self.failure = nil }
    if status == .requiresApproval {
      notice = .requiresApproval
    } else {
      notice = failure.map { .failed($0.message) }
    }
  }

  public func openSystemSettings() { registrar.openSystemSettings() }

  #if DEBUG
    /// O registrador por trás, para os ganchos de depuração agirem só no falso.
    public var debugRegistrar: any LoginItemRegistrar { registrar }
  #endif

  private func ask(for wanted: Bool) {
    failure = nil
    guard registrar.status.isRegistered != wanted else { return }
    do {
      if wanted { try registrar.register() } else { try registrar.unregister() }
    } catch {
      failure = (error.localizedDescription, wanted)
    }
  }
}
