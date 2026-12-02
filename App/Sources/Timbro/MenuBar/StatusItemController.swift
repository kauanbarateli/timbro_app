import AppKit
import TimbroKit

/// Item na barra de menus, para quando o ícone flutuante estiver encoberto. Mostra o estado da
/// gravação, e o menu oferece a ação que cabe nele.
final class StatusItemController: NSObject {
  fileprivate let statusItem: NSStatusItem
  private let actions: AppActions
  private var state: SessionState = .ready

  init(actions: AppActions) {
    self.actions = actions
    statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    super.init()

    update(state: .ready)
  }

  /// Acompanha o estado da sessão: o ícone ganha um ponto enquanto grava, e o menu troca a ação.
  func update(state: SessionState) {
    self.state = state
    let isRecording = state.kind == "recording"
    if let button = statusItem.button {
      button.image = Self.makeGlyph(recording: isRecording)
      let label =
        switch state.kind {
        case "recording": "Timbro, gravando"
        case "paused": "Timbro, gravação pausada"
        default: "Timbro"
        }
      button.setAccessibilityLabel(label)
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
    switch state {
    case .recording:
      menu.addItem(item("Pausar gravação", #selector(pauseRecording)))
      menu.addItem(item("Encerrar gravação", #selector(stopRecording)))
    case .paused:
      menu.addItem(item("Continuar gravação", #selector(resumeRecording)))
      menu.addItem(item("Encerrar gravação", #selector(stopRecording)))
    case .interrupted:
      // Há uma gravação a resolver antes de começar outra: o painel a mostra.
      menu.addItem(item("Resolver gravação interrompida…", #selector(toggleControls)))
    case .processing:
      let preparing = item("Preparando transcrição…", #selector(toggleControls))
      preparing.isEnabled = false
      menu.addItem(preparing)
    default:
      menu.addItem(item("Iniciar gravação", #selector(startRecording)))
    }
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
  @objc private func stopRecording() { actions.stopRecording() }
  @objc private func pauseRecording() { actions.pauseRecording() }
  @objc private func resumeRecording() { actions.resumeRecording() }
  @objc private func openSettings() { actions.openSettings() }
  @objc private func quit() { actions.quit() }

  /// Onda sonora do ícone Redondo como imagem de modelo: o macOS pinta de acordo com a barra.
  private static func makeGlyph(recording: Bool = false) -> NSImage {
    let heights: [CGFloat] = [5, 12, 18, 8, 13.5, 5]
    let scale: CGFloat = 0.7
    let width: CGFloat = 2 * scale
    let pitch: CGFloat = 3.6 * scale
    let waveWidth = pitch * CGFloat(heights.count - 1) + width + 2
    // Durante a gravação, um ponto à direita da onda, no mesmo estilo de imagem de modelo.
    let size = NSSize(width: waveWidth + (recording ? 6 : 0), height: 18)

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
      if recording {
        NSBezierPath(ovalIn: NSRect(x: waveWidth + 0.5, y: rect.midY + 1.5, width: 4, height: 4))
          .fill()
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
