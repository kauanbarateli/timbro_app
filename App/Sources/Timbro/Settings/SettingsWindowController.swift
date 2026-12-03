import AppKit
import SwiftUI
import TimbroKit

/// A janela de Configurações: **Ajustes…** do menu (⌘,), o item da barra de menus e o botão de
/// ajustes do painel abrem esta mesma janela. Cada mudança vai direto para as preferências
/// (`SettingsModel`), então não há botão **Salvar**.
@MainActor
final class SettingsWindowController: NSObject, NSWindowDelegate {
  let model: SettingsModel
  let integrations: IntegrationsModel
  /// **Abrir ao iniciar sessão**, na aba Geral.
  let loginItem: LoginItemSetting
  let navigation = SettingsNavigation()
  /// A prévia da aba Aparência (ticket 17).
  let preview = AppearancePreview()
  private(set) var window: NSWindow?
  #if DEBUG
    /// Para as capturas e os ganchos: força clara ou escura. Sem isso a janela segue o macOS.
    var debugAppearance: NSAppearance? {
      didSet { window?.appearance = debugAppearance }
    }
  #endif

  init(
    preferences: Preferences, integrations: IntegrationsModel, loginItem: LoginItemSetting,
    parakeetModel: ModelInstallation = .parakeet(), claudeCode: ClaudeCodeModel = ClaudeCodeModel(),
    api: APIAccessModel
  ) {
    model = SettingsModel(
      preferences: preferences, parakeetModel: parakeetModel, claudeCode: claudeCode, api: api)
    self.integrations = integrations
    self.loginItem = loginItem
    super.init()
  }

  var isOpen: Bool { window?.isVisible == true }

  func show(tab: SettingsTab? = nil) {
    let window = prepare(tab: tab)
    NSApp.activate()
    window.makeKeyAndOrderFront(nil)
  }

  /// O que a janela faz ao abrir, sem trazê-la para a frente: escolhe a aba e relê o que pode ter
  /// mudado por fora.
  @discardableResult
  func prepare(tab: SettingsTab? = nil) -> NSWindow {
    if let tab { navigation.tab = tab }
    let window = makeWindowIfNeeded()
    integrations.refresh()
    loginItem.refresh()
    // O modelo do Parakeet pode ter sido apagado (ou copiado à mão) desde a última abertura.
    model.parakeetModel.refresh()
    // A chave pode ter sido apagada no Acesso às Chaves. Olhar não a lê.
    model.api.refresh()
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
    let view = SettingsView(
      navigation: navigation, model: model, integrations: integrations, preview: preview,
      loginItem: loginItem, chooseFolder: { [weak self] in self?.chooseFolder() })
    let window = NSWindow(
      contentRect: NSRect(origin: .zero, size: SettingsStyle.windowSize),
      styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
      backing: .buffered, defer: false)
    window.title = "Ajustes do Timbro"
    window.titleVisibility = .hidden
    window.titlebarAppearsTransparent = true
    window.isMovableByWindowBackground = true
    // Sem `appearance`: a janela segue a aparência do macOS, e as cores de `SettingsStyle` mudam
    // junto.
    window.backgroundColor = NSColor(SettingsStyle.background)
    #if DEBUG
      window.appearance = debugAppearance
    #endif
    window.isReleasedWhenClosed = false
    window.delegate = self
    let hosting = NSHostingView(rootView: view)
    // O tamanho da janela é o fixo abaixo, não o que a view pede: com a barra de título
    // transparente, a view ocupa a janela inteira e as abas ficam ao lado do semáforo.
    hosting.sizingOptions = []
    window.contentView = hosting
    window.setFrame(NSRect(origin: .zero, size: SettingsStyle.windowSize), display: false)
    window.center()
    window.setFrameAutosaveName("TimbroAjustes")
    self.window = window
    return window
  }
}
