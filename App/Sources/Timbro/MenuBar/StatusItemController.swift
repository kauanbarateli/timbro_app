import AppKit

/// Item na barra de menus, para quando o ícone flutuante estiver encoberto.
final class StatusItemController: NSObject {
  fileprivate let statusItem: NSStatusItem
  private let actions: AppActions

  init(actions: AppActions) {
    self.actions = actions
    statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    super.init()

    if let button = statusItem.button {
      button.image = Self.makeGlyph()
      button.setAccessibilityLabel("Timbro")
    }
    statusItem.menu = makeMenu()
  }

  /// Retângulo do botão na tela, usado como âncora quando o painel abre a partir do menu.
  var buttonFrame: NSRect? {
    guard let button = statusItem.button, let window = button.window else { return nil }
    return window.convertToScreen(button.convert(button.bounds, to: nil))
  }

  private func makeMenu() -> NSMenu {
    let menu = NSMenu(title: "Timbro")
    menu.addItem(item("Abrir controles", #selector(toggleControls)))
    menu.addItem(item("Iniciar gravação", #selector(startRecording)))
    menu.addItem(.separator())
    menu.addItem(item("Ajustes…", #selector(openSettings), key: ","))
    menu.addItem(.separator())
    menu.addItem(item("Encerrar Timbro", #selector(quit), key: "q"))
    return menu
  }

  private func item(_ title: String, _ action: Selector, key: String = "") -> NSMenuItem {
    let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
    item.target = self
    return item
  }

  @objc private func toggleControls() { actions.toggleControls() }
  @objc private func startRecording() { actions.startRecording() }
  @objc private func openSettings() { actions.openSettings() }
  @objc private func quit() { actions.quit() }

  /// Onda sonora do ícone Redondo como imagem de modelo: o macOS pinta de acordo com a barra.
  private static func makeGlyph() -> NSImage {
    let heights: [CGFloat] = [5, 12, 18, 8, 13.5, 5]
    let scale: CGFloat = 0.7
    let width: CGFloat = 2 * scale
    let pitch: CGFloat = 3.6 * scale
    let size = NSSize(width: pitch * CGFloat(heights.count - 1) + width + 2, height: 18)

    let image = NSImage(size: size, flipped: false) { rect in
      NSColor.black.setFill()
      for (index, height) in heights.enumerated() {
        let h = height * scale
        let bar = NSRect(
          x: 1 + CGFloat(index) * pitch,
          y: rect.midY - h / 2,
          width: width,
          height: h
        )
        NSBezierPath(roundedRect: bar, xRadius: width / 2, yRadius: width / 2).fill()
      }
      return true
    }
    image.isTemplate = true
    return image
  }
}

#if DEBUG
  extension StatusItemController {
    var debugInfo: [String: Any] {
      [
        "isVisible": statusItem.isVisible,
        "hasImage": statusItem.button?.image != nil,
        "buttonFrame": buttonFrame.map(NSStringFromRect) ?? "indisponível",
        "menuItems": statusItem.menu?.items.map { $0.isSeparatorItem ? "—" : $0.title } ?? [],
      ]
    }
  }
#endif
