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

  /// Verdadeiro só quando o painel tem o campo do nome da outra pessoa (ticket 09). Com
  /// `becomesKeyOnlyIfNeeded`, a janela vira a chave só ao clicar no campo, e continua sem ativar o
  /// app: o Firefox segue sendo o app da frente.
  var allowsKey = false

  override var canBecomeKey: Bool { allowsKey }
  override var canBecomeMain: Bool { false }
}
