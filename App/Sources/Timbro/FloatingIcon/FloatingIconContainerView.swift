import AppKit
import SwiftUI
import TimbroKit

/// Vista que recebe o mouse do ícone e separa clique de arraste.
///
/// Um clique chama `onClick`. Um arraste move a janela e, ao soltar, chama `onDragEnd`.
/// O conteúdo SwiftUI fica por baixo e só desenha: quem trata o mouse é esta vista.
final class FloatingIconContainerView: NSView {
  var onPressChanged: ((Bool) -> Void)?
  var onClick: (() -> Void)?
  var onDragBegan: (() -> Void)?
  var onDragEnd: ((NSPoint) -> Void)?
  /// O formato do ícone: só a forma dele responde ao mouse.
  var style: IconStyle = .round
  /// Posição do ponteiro na tela. Os testes de desenvolvimento trocam esta função.
  var pointerLocation: () -> NSPoint = { NSEvent.mouseLocation }
  /// O que o VoiceOver lê do ícone, calculado a cada pergunta: "Timbro, gravando, 12 minutos" muda
  /// com o relógio sem ninguém precisar avisar.
  var spokenLabel: () -> String = { "Timbro" }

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
    setAccessibilityHelp("Abre os controles de gravação.")
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) não é usado") }

  // MARK: Mouse

  override var mouseDownCanMoveWindow: Bool { false }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

  /// Só a forma do ícone responde. A margem da sombra e os cantos de fora dela deixam o clique
  /// passar para a vista de baixo.
  override func hitTest(_ point: NSPoint) -> NSView? {
    let local = convert(point, from: superview)
    let fromCenter = CGPoint(x: local.x - bounds.midX, y: local.y - bounds.midY)
    return style.contains(fromCenter) ? self : nil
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

  override func accessibilityLabel() -> String? { spokenLabel() }

  /// Sem isto, o VoiceOver lê o ícone como botão "esmaecido": uma `NSView` solta não se diz ativa.
  override func isAccessibilityEnabled() -> Bool { true }

  /// O ícone é um botão sem filhos: o desenho de dentro não é lido à parte.
  override func accessibilityChildren() -> [Any]? { [] }

  override func accessibilityPerformPress() -> Bool {
    onClick?()
    return true
  }
}
