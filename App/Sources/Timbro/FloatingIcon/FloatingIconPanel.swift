import AppKit

/// Janela do ícone: um `NSPanel` que nunca ativa o app nem vira janela principal.
/// Fica acima das janelas comuns, em todos os Spaces e sobre apps em tela cheia.
final class FloatingIconPanel: NSPanel {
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
    hasShadow = false
    isMovable = false  // o arraste é feito por FloatingIconContainerView
    isReleasedWhenClosed = false
    animationBehavior = .none
    setAccessibilityLabel("Timbro")
  }

  override var canBecomeKey: Bool { false }
  override var canBecomeMain: Bool { false }
}
