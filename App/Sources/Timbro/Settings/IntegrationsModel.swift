import Foundation
import Observation
import TimbroKit

/// Configurações › Integrações. Aqui, o bloco **Extensão do navegador**: o estado da ponte e as
/// ações **Instalar ponte**, **Testar** e **Remover**. O trabalho de verdade é do
/// `BridgeInstaller`, que o ticket 11 deixou nos scripts e o 18 trouxe para dentro do app. O bloco
/// **Harness** é do `ClaudeConnectorModel` (ticket 22).
@MainActor
@Observable
final class IntegrationsModel {
  struct Message: Equatable {
    var text: String
    var isError: Bool
  }

  let link: TimbroKit.Link
  let claude: ClaudeConnectorModel
  @ObservationIgnored private let installer: BridgeInstaller

  /// A ponte em cada navegador do contrato.
  private(set) var browsers: [BridgeInstaller.BrowserBridge]
  /// O resultado do último **Testar**, ou vazio se ainda não houve.
  private(set) var checks: [BridgeInstaller.Check] = []
  private(set) var message: Message?
  private(set) var isTesting = false

  init(
    link: TimbroKit.Link, claude: ClaudeConnectorModel,
    installer: BridgeInstaller = BridgeInstaller()
  ) {
    self.link = link
    self.claude = claude
    self.installer = installer
    browsers = installer.browsers()
  }

  /// Relê os manifestos. A janela chama ao abrir, porque o `make install-host`, o Finder ou um
  /// navegador recém-instalado podem ter mudado o que está no disco.
  func refresh() {
    browsers = installer.browsers()
  }

  // MARK: O que a janela mostra

  /// O estado no Firefox, o navegador que o Timbro sempre registra.
  var status: BridgeInstaller.Status {
    browsers.first { $0.browser == .firefox }?.status ?? .notInstalled
  }

  /// Os navegadores que **Instalar ponte** e **Testar** alcançam.
  private var targets: [BridgeInstaller.BrowserBridge] { browsers.filter(\.isTarget) }

  /// Só há manifesto do Timbro para remover, ou algo quebrado dele.
  var canRemove: Bool {
    browsers.contains {
      switch $0.status {
      case .notInstalled, .foreign: false
      default: true
      }
    }
  }

  /// Instalar não pode trocar uma ponte que já funciona em outro lugar, nem sobrescrever um
  /// manifesto de outra origem: com todos os navegadores assim, não há o que instalar. Numa cópia
  /// isolada pelo macOS também não: o lugar some quando o app fecha.
  var canInstall: Bool {
    guard installer.appPlace != .isolatedByMacOS else { return false }
    let elsewhere = targets.contains {
      if case .installedElsewhere = $0.status { true } else { false }
    }
    let free = targets.contains {
      if case .foreign = $0.status { false } else { true }
    }
    return !elsewhere && free
  }

  /// Com o app fora de Aplicativos, o que fazer antes de instalar a ponte; `nil` dentro dela.
  var placeAdvice: String? { installer.appPlace.advice }

  var canTest: Bool { browsers.contains { $0.status != .notInstalled } && !isTesting }

  /// A linha da extensão: se há uma conectada à ponte, e qual navegador.
  var extensionLine: String {
    switch link.connection {
    case .none: "Não conectada"
    case .connected(let browser): "Conectada · \(browser?.displayName ?? "navegador")"
    }
  }

  var extensionIsConnected: Bool {
    if case .connected = link.connection { return true }
    return false
  }

  /// A linha do vínculo, com as mesmas palavras do painel de gravação.
  var linkLine: String {
    switch link.presence {
    case .none: "Nenhuma aba vinculada"
    case .linked: LinkRow.text(for: link.presence).line
    }
  }

  var installedPath: String? {
    targets.lazy.compactMap {
      switch $0.status {
      case .installed(let path), .installedElsewhere(let path), .developmentCopy(let path): path
      default: nil
      }
    }.first
  }

  // MARK: Ações

  func install() {
    checks = []
    let wasDevelopmentCopy = browsers.contains {
      if case .developmentCopy = $0.status { true } else { false }
    }
    do {
      browsers = try installer.install()
      let done =
        wasDevelopmentCopy
        ? "Ponte instalada em /Applications. A cópia de desenvolvimento foi removida."
        : "Ponte instalada. A extensão já pode se conectar."
      let kept = foreignBrowsers
      message = Message(
        text: kept.isEmpty ? done : "\(done) \(Self.keptNotice(kept))", isError: !kept.isEmpty)
    } catch let error as BridgeInstaller.InstallError {
      refresh()
      message = Message(text: error.message, isError: true)
    } catch {
      refresh()
      message = Message(text: "Não foi possível instalar a ponte.", isError: true)
    }
  }

  func remove() {
    checks = []
    do {
      switch try installer.remove() {
      case .removed:
        let kept = installer.browsers().filter {
          if case .foreign = $0.status { true } else { false }
        }.map(\.browser)
        let done = "Ponte removida. A extensão não consegue mais se conectar."
        message = Message(
          text: kept.isEmpty ? done : "\(done) \(Self.keptNotice(kept))", isError: false)
      case .nothingToRemove:
        message = Message(text: "Não havia ponte do Timbro para remover.", isError: false)
      case .keptForeign(let description):
        message = Message(
          text: "O manifesto é de outra origem (\(description)) e foi mantido.", isError: true)
      }
    } catch let error as BridgeInstaller.InstallError {
      message = Message(text: error.message, isError: true)
    } catch {
      message = Message(text: "Não foi possível remover a ponte.", isError: true)
    }
    refresh()
  }

  /// Confere o manifesto, o executável e o socket. O socket é do próprio app, então a conferência
  /// roda fora da thread principal.
  func test() async {
    isTesting = true
    message = nil
    let installer = installer
    let results = await Task.detached { installer.test() }.value
    checks = results
    isTesting = false
    refresh()
    let allPassed = results.allSatisfy { $0.passed }
    let tested = targets.map(\.browser)
    let verb = tested.count > 1 ? "encontram" : "encontra"
    message =
      allPassed
      ? Message(
        text: "Tudo certo: \(tested.spoken) \(verb) a ponte e o app atende nela.", isError: false)
      : Message(text: "Há algo a corrigir na ponte.", isError: true)
  }

  private var foreignBrowsers: [BrowserKind] {
    browsers.filter { if case .foreign = $0.status { true } else { false } }.map(\.browser)
  }

  /// "O manifesto de outra origem no Chrome foi mantido."
  private static func keptNotice(_ browsers: [BrowserKind]) -> String {
    let names = browsers.map { "no \($0.displayName)" }.joined(separator: " e ")
    return browsers.count > 1
      ? "Os manifestos de outra origem \(names) foram mantidos."
      : "O manifesto de outra origem \(names) foi mantido."
  }
}
