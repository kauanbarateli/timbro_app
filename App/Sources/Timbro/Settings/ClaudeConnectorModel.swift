import AppKit
import Foundation
import Observation
import TimbroKit
import os

/// O bloco **Harness** de Configurações › Integrações: o estado do conector no Claude Desktop e no
/// Claude Code e as ações de instalar e remover. O trabalho de verdade é do `ClaudeConnector`.
@MainActor
@Observable
final class ClaudeConnectorModel {
  /// Abre o pacote no Claude Desktop. Falso quando o macOS não conseguiu.
  typealias Opener = (_ package: URL, _ app: URL) async -> Bool

  private(set) var desktop = ClaudeConnector.DesktopStatus.notInstalled
  private(set) var code = ClaudeConnector.CodeStatus.notInstalled
  private(set) var message: IntegrationsModel.Message?
  /// O comando para colar no Terminal, quando o `claude` não foi achado.
  private(set) var manualCommand: String?
  private(set) var isWorking = false

  /// Refeito a cada leitura, para o Claude Desktop instalado depois aparecer.
  @ObservationIgnored private let makeConnector: () -> ClaudeConnector
  @ObservationIgnored private let openPackage: Opener
  @ObservationIgnored private var connector: ClaudeConnector
  /// O estado do Claude Desktop quando o pacote foi aberto lá, até a instalação aparecer.
  @ObservationIgnored private var beforeDesktopInstall: ClaudeConnector.DesktopStatus?

  /// Nada é lido do disco antes de `refresh()`: quem lê a configuração do Claude é a janela, ao
  /// aparecer.
  init(makeConnector: @escaping () -> ClaudeConnector, openPackage: @escaping Opener) {
    self.makeConnector = makeConnector
    self.openPackage = openPackage
    connector = makeConnector()
  }

  /// Relê o que está no disco. A janela chama ao abrir e quando o app volta à frente: a instalação
  /// no Claude Desktop termina lá.
  func refresh() {
    connector = makeConnector()
    desktop = connector.desktopStatus()
    code = connector.codeStatus()
    if let before = beforeDesktopInstall, desktop != before, case .installed = desktop {
      beforeDesktopInstall = nil
      message = IntegrationsModel.Message(
        text: "Conector instalado no Claude Desktop.", isError: false)
    }
  }

  var locations: ClaudeConnector.Locations { connector.locations }

  // MARK: O que a janela mostra

  var canInstallDesktop: Bool { desktop != .appMissing && !isWorking }
  var canInstallCode: Bool { code != .foreign && !isWorking }
  var canRemove: Bool { (desktop.isPresent || code.isPresent) && !isWorking }

  /// A pílula do modo **Harness**.
  var summary: Summary {
    let installed: [Bool] = [
      { if case .installed = desktop { true } else { false } }(),
      { if case .installed = code { true } else { false } }(),
    ]
    let needsAttention: [Bool] = [
      {
        switch desktop {
        case .outdated, .broken: true
        default: false
        }
      }(),
      {
        switch code {
        case .outdated, .broken, .installedElsewhere: true
        default: false
        }
      }(),
    ]
    if needsAttention.contains(true) { return .needsAttention }
    return installed.contains(true) ? .connected : .notInstalled
  }

  enum Summary {
    case connected, needsAttention, notInstalled

    var text: String {
      switch self {
      case .connected: "Conectado"
      case .needsAttention: "Atualizar"
      case .notInstalled: "Não instalado"
      }
    }
  }

  // MARK: Ações

  func installInDesktop() async {
    await work {
      guard let app = connector.locations.desktopApp else {
        throw ClaudeConnector.ConnectorError.desktopMissing
      }
      let connector = connector
      let package = try await Task.detached { try connector.prepareDesktopPackage() }.value
      let opened = await openPackage(package, app)
      if opened { beforeDesktopInstall = desktop }
      return opened
        ? IntegrationsModel.Message(
          text: "O pacote foi aberto no Claude Desktop. Confirme a instalação lá e volte aqui.",
          isError: false)
        : IntegrationsModel.Message(
          text: "Não consegui abrir o pacote no Claude Desktop. Abra-o à mão: "
            + "\(package.path(percentEncoded: false))", isError: true)
    }
  }

  func installInCode() async {
    await work {
      let connector = connector
      try await Task.detached { try connector.installInClaudeCode() }.value
      return IntegrationsModel.Message(
        text: "Conector instalado no Claude Code. Abra uma sessão nova para usá-lo.",
        isError: false)
    }
  }

  func remove() async {
    await work {
      let connector = connector
      let removal = await Task.detached { connector.remove() }.value
      return IntegrationsModel.Message(text: removal.message, isError: removal.isError)
    }
  }

  func copyManualCommand(to pasteboard: NSPasteboard = .general) {
    guard let manualCommand else { return }
    pasteboard.clearContents()
    pasteboard.setString(manualCommand, forType: .string)
    message = IntegrationsModel.Message(
      text: "Comando copiado. Cole no Terminal e volte aqui.", isError: false)
  }

  private func work(_ action: () async throws -> IntegrationsModel.Message) async {
    guard !isWorking else { return }
    beforeDesktopInstall = nil
    refresh()
    isWorking = true
    message = nil
    manualCommand = nil
    do {
      message = try await action()
    } catch let error as ClaudeConnector.ConnectorError {
      if case .commandMissing(let command) = error { manualCommand = command }
      message = IntegrationsModel.Message(text: error.message, isError: true)
    } catch {
      Log.ui.error("Conector: \(error.localizedDescription, privacy: .private)")
      message = IntegrationsModel.Message(
        text: "Não foi possível concluir. Tente de novo.", isError: true)
    }
    isWorking = false
    refresh()
  }
}

extension ClaudeConnectorModel {
  /// O identificador do Claude Desktop no macOS.
  private static let desktopBundleID = "com.anthropic.claudefordesktop"

  /// O conector desta execução: o de verdade, ou, com preferências à parte (`--fake-session`,
  /// `--preferences-suite`), um numa pasta pessoal descartável, que nunca toca na configuração do
  /// Claude de quem usa o Mac.
  static func forThisRun() -> ClaudeConnectorModel {
    #if DEBUG
      if DebugPreferences.defaults != nil { return DebugClaudeConnector.model() }
    #endif
    let version = appVersion
    return ClaudeConnectorModel(
      makeConnector: {
        ClaudeConnector(
          locations: .live(
            desktopApp: NSWorkspace.shared.urlForApplication(
              withBundleIdentifier: desktopBundleID)), version: version)
      },
      openPackage: { package, app in
        do {
          _ = try await NSWorkspace.shared.open(
            [package], withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration())
          return true
        } catch {
          Log.ui.error("Abrir o pacote: \(error.localizedDescription, privacy: .private)")
          return false
        }
      })
  }

  static var appVersion: String {
    Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
  }
}
