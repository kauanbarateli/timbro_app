import AppKit
import SwiftUI
import TimbroKit

/// A janela de Configurações: **Ajustes…** do menu (⌘,), o item da barra de menus e o botão de
/// ajustes do painel abrem esta mesma janela. Como nos Ajustes do Sistema, as seções ficam numa
/// barra lateral e o título da janela é o da seção aberta; o conteúdo leva a identidade das pranchas
/// (ticket 35). Cada mudança vai direto para as preferências (`SettingsModel`), então não há botão
/// **Salvar**.
@MainActor
final class SettingsWindowController: NSObject, NSWindowDelegate, NSToolbarDelegate {
  let model: SettingsModel
  let integrations: IntegrationsModel
  /// **Abrir ao iniciar sessão**, na seção Geral.
  let loginItem: LoginItemSetting
  let navigation = SettingsNavigation()
  /// A prévia da seção Ícone (ticket 17).
  let preview = AppearancePreview()
  private(set) var window: NSWindow?
  private(set) var split: SettingsSplitViewController?
  #if DEBUG
    /// Para as capturas e os ganchos: força clara ou escura. Sem isso a janela segue o macOS.
    var debugAppearance: NSAppearance? {
      didSet { window?.appearance = debugAppearance }
    }
    /// Para o `--render-settings`: uma janela fora da tela que se desenha como a ativa.
    var debugRendersOffscreen = false
    /// A janela foi aberta pelo nome antigo `instrucoes`, e as ações seguintes levam à seção em que
    /// o controle delas mora agora.
    var debugFollowsControls = false
  #endif

  init(
    preferences: Preferences, integrations: IntegrationsModel, loginItem: LoginItemSetting,
    parakeetModel: ModelInstallation = .parakeet(), claudeCode: ClaudeCodeModel = ClaudeCodeModel(),
    api: APIAccessModel, cloud: CloudAccessModel,
    cleanupModel: any CleanupModel = AppCleanup.model
  ) {
    model = SettingsModel(
      preferences: preferences, parakeetModel: parakeetModel, claudeCode: claudeCode, api: api,
      cloud: cloud, cleanupModel: cleanupModel)
    self.integrations = integrations
    self.loginItem = loginItem
    super.init()
    navigation.onPaneChange = { [weak self] pane in self?.window?.title = pane.title }
  }

  var isOpen: Bool { window?.isVisible == true }

  func show(pane: SettingsPane? = nil) {
    let window = prepare(pane: pane)
    NSApp.activate()
    window.makeKeyAndOrderFront(nil)
    // Setas trocam de seção logo ao abrir; um campo que a pessoa deixou em edição fica com o
    // teclado.
    if window.firstResponder === window { split?.focusSidebar() }
  }

  /// O que a janela faz ao abrir, sem trazê-la para a frente: escolhe a seção e relê o que pode ter
  /// mudado por fora.
  @discardableResult
  func prepare(pane: SettingsPane? = nil) -> NSWindow {
    if let pane { navigation.pane = pane }
    let window = makeWindowIfNeeded()
    integrations.refresh()
    loginItem.refresh()
    // O modelo do Parakeet pode ter sido apagado (ou copiado à mão) desde a última abertura.
    model.parakeetModel.refresh()
    // A chave pode ter sido apagada no Acesso às Chaves. Olhar não a lê.
    model.api.refresh()
    model.cloud.refresh()
    // O Apple Intelligence pode ter sido ligado em Ajustes do Sistema.
    model.refreshCleanupAvailability()
    // O login do Claude Code pode ter mudado no Terminal. Conferir não gasta o plano.
    Task { [claude = model.claudeCode] in await claude.refresh() }
    return window
  }

  func close() {
    window?.close()
  }

  /// A pessoa pode estar voltando de Ajustes do Sistema, onde liga e desliga os itens de início.
  func windowDidBecomeKey(_ notification: Notification) {
    loginItem.refresh()
  }

  /// O seletor de pastas do macOS. Só abre depois de um clique em **Escolher…**.
  func chooseFolder() {
    let panel = NSOpenPanel()
    panel.canChooseDirectories = true
    panel.canChooseFiles = false
    panel.canCreateDirectories = true
    panel.allowsMultipleSelection = false
    panel.prompt = "Escolher"
    panel.message = "Escolha a pasta onde o Timbro salva os arquivos."
    panel.directoryURL = existingAncestor(of: model.effectiveDestination)
    let completion: (NSApplication.ModalResponse) -> Void = { [model] response in
      guard response == .OK, let url = panel.url else { return }
      model.destinationFolder = url
    }
    if let window {
      panel.beginSheetModal(for: window, completionHandler: completion)
    } else {
      panel.begin(completionHandler: completion)
    }
  }

  /// A pasta mais próxima que já existe, para o seletor abrir num lugar útil.
  private func existingAncestor(of url: URL) -> URL {
    var folder = url
    while folder.pathComponents.count > 1,
      !FileManager.default.fileExists(atPath: folder.path(percentEncoded: false))
    {
      folder.deleteLastPathComponent()
    }
    return folder
  }

  func makeWindowIfNeeded() -> NSWindow {
    if let window { return window }
    let split = makeSplit()
    let window = newWindow()
    install(split, in: window, size: SettingsStyle.defaultSize)
    // Sem `appearance`: a janela segue a aparência do macOS.
    #if DEBUG
      window.appearance = debugAppearance
    #endif
    window.delegate = self
    window.center()
    var remembersFrame = true
    #if DEBUG
      remembersFrame = !debugRendersOffscreen
    #endif
    // O nome mudou com a janela: o quadro guardado pela antiga, de tamanho fixo, não vale aqui.
    if remembersFrame { window.setFrameAutosaveName("TimbroAjustes.barra") }
    self.window = window
    self.split = split
    return window
  }

  private static let styleMask: NSWindow.StyleMask = [
    .titled, .closable, .miniaturizable, .resizable, .fullSizeContentView,
  ]

  private func newWindow() -> NSWindow {
    let frame = NSRect(origin: .zero, size: SettingsStyle.defaultSize)
    #if DEBUG
      if debugRendersOffscreen {
        return SettingsRenderWindow(
          contentRect: frame, styleMask: Self.styleMask, backing: .buffered, defer: false)
      }
    #endif
    return SettingsWindow(
      contentRect: frame, styleMask: Self.styleMask, backing: .buffered, defer: false)
  }

  #if DEBUG
    /// Outra janela igual, fora da tela, para desenhar a seção inteira.
    func makeOffscreenCopy(size: CGSize) -> SettingsRenderWindow {
      let copy = SettingsRenderWindow(
        contentRect: NSRect(origin: .zero, size: size), styleMask: Self.styleMask,
        backing: .buffered, defer: false)
      install(makeSplit(), in: copy, size: size)
      return copy
    }
  #endif

  /// A barra lateral e o conteúdo destes ajustes. As capturas altas montam outra.
  func makeSplit() -> SettingsSplitViewController {
    SettingsSplitViewController(
      navigation: navigation, model: model, integrations: integrations, preview: preview,
      loginItem: loginItem, chooseFolder: { [weak self] in self?.chooseFolder() })
  }

  /// O que faz uma janela ser a de Ajustes: o conteúdo, a barra de ferramentas que alinha o título
  /// ao conteúdo, o título da seção e os limites de tamanho.
  func install(_ split: SettingsSplitViewController, in window: NSWindow, size: CGSize) {
    window.contentViewController = split
    let toolbar = NSToolbar(identifier: "TimbroAjustes")
    toolbar.delegate = self
    toolbar.displayMode = .iconOnly
    toolbar.allowsUserCustomization = false
    window.toolbar = toolbar
    window.toolbarStyle = .unified
    // O título grande de cada seção está no conteúdo (pranchas); o da janela fica para o menu
    // Janela e o VoiceOver.
    window.titleVisibility = .hidden
    window.title = navigation.pane.title
    window.contentMinSize = SettingsStyle.minimumSize
    window.contentMaxSize = NSSize(
      width: SettingsStyle.maximumWidth, height: CGFloat.greatestFiniteMagnitude)
    window.setContentSize(size)
    window.isReleasedWhenClosed = false
    window.autorecalculatesKeyViewLoop = true
  }

  // MARK: Barra de ferramentas

  func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
    [.sidebarTrackingSeparator]
  }

  func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
    [.sidebarTrackingSeparator]
  }
}

/// A janela de Ajustes, com o Tab percorrendo a barra lateral e o conteúdo. A lista do SwiftUI na
/// barra engole a tecla, e as caixas de texto de várias linhas a escreveriam: nos dois casos ela
/// leva ao próximo controle, e o Shift-Tab ao anterior. Opção-Tab continua escrevendo a tabulação.
class SettingsWindow: NSWindow {
  override func sendEvent(_ event: NSEvent) {
    if event.type == .keyDown, event.keyCode == 48,
      event.modifierFlags.isDisjoint(with: [.command, .option, .control]),
      tabMovesFocus(from: firstResponder)
    {
      if event.modifierFlags.contains(.shift) {
        selectPreviousKeyView(nil)
      } else {
        selectNextKeyView(nil)
      }
      return
    }
    super.sendEvent(event)
  }

  private func tabMovesFocus(from responder: NSResponder?) -> Bool {
    // O editor de um campo de uma linha já passa o foco adiante.
    if let text = responder as? NSTextView, !text.isFieldEditor { return !text.hasMarkedText() }
    return (contentViewController as? SettingsSplitViewController)?.isInSidebar(responder) ?? false
  }
}
