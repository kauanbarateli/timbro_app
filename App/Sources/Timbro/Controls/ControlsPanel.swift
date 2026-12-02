import AppKit

/// Janela do painel **Gravar reunião**. Não ativa o app e não vira janela principal, então o
/// Firefox continua sendo o app da frente e a janela do Meet continua com o foco.
final class ControlsPanel: NSPanel {
  init(size: CGSize) {
    super.init(
      contentRect: CGRect(origin: .zero, size: size),
      styleMask: [.borderless, .nonactivatingPanel],
      backing: .buffered,
      defer: false
    )
    isFloatingPanel = true
    level = .floating
    collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
    hidesOnDeactivate = false
    becomesKeyOnlyIfNeeded = true
    isOpaque = false
    backgroundColor = .clear
    hasShadow = false  // a sombra é desenhada pelo SwiftUI, com a medida do quadro
    isMovable = false
    isReleasedWhenClosed = false
    animationBehavior = .none
    setAccessibilityLabel("Gravar reunião")
  }

  override var canBecomeKey: Bool { false }
  override var canBecomeMain: Bool { false }
}
