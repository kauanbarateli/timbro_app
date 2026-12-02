import AppKit
import SwiftUI

/// Vista que recebe o mouse do ícone e separa clique de arraste.
///
/// Um clique chama `onClick`. Um arraste move a janela e, ao soltar, chama `onDragEnd`.
/// O conteúdo SwiftUI fica por baixo e só desenha: quem trata o mouse é esta vista.
final class FloatingIconContainerView: NSView {
  var onPressChanged: ((Bool) -> Void)?
  var onClick: (() -> Void)?
  var onDragBegan: (() -> Void)?
  var onDragEnd: ((NSPoint) -> Void)?
  /// Posição do ponteiro na tela. Os testes de desenvolvimento trocam esta função.
  var pointerLocation: () -> NSPoint = { NSEvent.mouseLocation }

  private var mouseDownLocation: NSPoint = .zero
  private var windowOriginAtMouseDown: NSPoint = .zero
  private var isDragging = false

  init(content: NSView) {
    super.init(frame: content.frame)
    content.frame = bounds
    content.autoresizingMask = [.width, .height]
    addSubview(content)
    setAccessibilityElement(true)
    setAccessibilityRole(.button)
    setAccessibilityLabel("Timbro")
    setAccessibilityHelp("Abre os controles de gravação.")
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) não é usado") }

  // MARK: Mouse

  override var mouseDownCanMoveWindow: Bool { false }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

  /// Só o círculo responde. A margem da sombra deixa o clique passar para a vista de baixo.
  override func hitTest(_ point: NSPoint) -> NSView? {
    let local = convert(point, from: superview)
    let center = NSPoint(x: bounds.midX, y: bounds.midY)
    let radius = Metrics.Icon.diameter / 2
    return hypot(local.x - center.x, local.y - center.y) <= radius ? self : nil
  }

  override func mouseDown(with event: NSEvent) {
    guard let window else { return }
    mouseDownLocation = pointerLocation()
    windowOriginAtMouseDown = window.frame.origin
    isDragging = false
    onPressChanged?(true)
  }

  override func mouseDragged(with event: NSEvent) {
    guard let window else { return }
    let current = pointerLocation()
    let dx = current.x - mouseDownLocation.x
    let dy = current.y - mouseDownLocation.y

    if !isDragging {
      guard hypot(dx, dy) > Metrics.Icon.dragThreshold else { return }
      isDragging = true
      onPressChanged?(false)
      onDragBegan?()
    }
    window.setFrameOrigin(
      NSPoint(x: windowOriginAtMouseDown.x + dx, y: windowOriginAtMouseDown.y + dy))
  }

  override func mouseUp(with event: NSEvent) {
    onPressChanged?(false)
    if isDragging {
      isDragging = false
      if let window { onDragEnd?(window.frame.origin) }
    } else {
      onClick?()
    }
  }

  // MARK: Acessibilidade

  override func accessibilityPerformPress() -> Bool {
    onClick?()
    return true
  }
}
