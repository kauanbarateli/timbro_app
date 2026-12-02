import AppKit
import SwiftUI
import TimbroKit

/// A janela **Revisar falantes** (especificação, seção 10). Uma janela comum, com botão de fechar
/// e redimensionável, no tema escuro do painel. Fechá-la pelo botão vermelho ou por ⌘W equivale a
/// **Sair sem revisar**: com correções por salvar, a janela pergunta antes.
@MainActor
final class ReviewWindowController: NSObject, NSWindowDelegate {
  static let defaultSize = CGSize(width: 820, height: 560)
  static let minimumSize = CGSize(width: 700, height: 460)

  let model: ReviewModel
  private(set) var window: NSWindow?

  init(model: ReviewModel) {
    self.model = model
    super.init()
  }

  var isOpen: Bool { window?.isVisible ?? false }

  /// Mostra a janela e traz o Timbro para a frente: a revisão pede teclado, ao contrário do painel.
  func show() {
    let window = prepareWindow()
    NSApp.activate()
    window.makeKeyAndOrderFront(nil)
    Log.ui.info("Janela de revisão aberta")
  }

  /// Fecha sem passar por `windowShouldClose`: quem chama já decidiu (salvou ou saiu).
  func close() {
    window?.close()
    window = nil
    Log.ui.info("Janela de revisão fechada")
  }

  /// A janela, criada na primeira vez. Separada de `show()` para as capturas de depuração
  /// desenharem o conteúdo sem mostrá-la.
  func prepareWindow() -> NSWindow {
    if let window { return window }
    let window = makeWindow()
    self.window = window
    return window
  }

  private func makeWindow() -> NSWindow {
    let window = NSWindow(
      contentRect: CGRect(origin: .zero, size: Self.defaultSize),
      styleMask: [.titled, .closable, .miniaturizable, .resizable],
      backing: .buffered, defer: false)
    window.title = "Revisar falantes"
    window.appearance = NSAppearance(named: .darkAqua)
    window.backgroundColor = NSColor(Palette.panel)
    window.titlebarAppearsTransparent = true
    window.isReleasedWhenClosed = false
    window.contentMinSize = Self.minimumSize
    window.delegate = self
    let hosting = NSHostingView(rootView: ReviewView(model: model))
    hosting.sizingOptions = []
    window.contentView = hosting
    window.center()
    return window
  }

  // MARK: NSWindowDelegate

  func windowShouldClose(_ sender: NSWindow) -> Bool {
    model.requestLeave()
    return false
  }
}
