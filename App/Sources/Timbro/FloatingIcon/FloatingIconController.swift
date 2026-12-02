import AppKit
import SwiftUI
import TimbroKit

/// Dono do ícone flutuante: cria a janela, restaura e guarda a posição.
final class FloatingIconController {
  var onClick: (() -> Void)?
  var onDragBegan: (() -> Void)?

  private let panel: FloatingIconPanel
  private let model = FloatingIconModel()
  private let store: any PlacementStore

  init(store: any PlacementStore = UserDefaultsPlacementStore()) {
    self.store = store
    let side = Metrics.Icon.windowSide
    panel = FloatingIconPanel(size: CGSize(width: side, height: side))

    let hosting = FirstMouseHostingView(rootView: FloatingIconView(model: model))
    hosting.frame = CGRect(x: 0, y: 0, width: side, height: side)
    hosting.sizingOptions = []

    let container = FloatingIconContainerView(content: hosting)
    container.onPressChanged = { [model] pressed in model.isPressed = pressed }
    container.onClick = { [weak self] in self?.onClick?() }
    container.onDragBegan = { [weak self] in self?.onDragBegan?() }
    container.onDragEnd = { [weak self] origin in self?.finishDrag(at: origin) }
    panel.contentView = container

    // O controlador vive até o app encerrar, então o observador nunca precisa ser removido.
    NotificationCenter.default.addObserver(
      forName: NSApplication.didChangeScreenParametersNotification,
      object: nil, queue: .main
    ) { [weak self] _ in
      MainActor.assumeIsolated { self?.keepOnScreen(animated: false) }
    }
  }

  /// Retângulo do círculo (sem a margem da sombra), em coordenadas globais.
  var circleFrame: NSRect {
    panel.frame.insetBy(dx: Metrics.Icon.shadowInset, dy: Metrics.Icon.shadowInset)
  }

  /// O ícone mostra que há uma gravação em andamento (especificação, seção 12).
  func setRecording(_ isRecording: Bool) {
    model.isRecording = isRecording
  }

  func show() {
    panel.setFrameOrigin(resolvedOrigin(for: store.load()))
    panel.orderFrontRegardless()
    Log.ui.info("Ícone flutuante visível")
  }

  // MARK: Posição

  private func finishDrag(at origin: NSPoint) {
    let resolved = resolvedOrigin(for: origin)
    if resolved != origin {
      panel.setFrame(NSRect(origin: resolved, size: panel.frame.size), display: true, animate: true)
    }
    store.save(resolved)
    Log.ui.debug("Posição do ícone salva")
  }

  private func keepOnScreen(animated: Bool) {
    let current = panel.frame.origin
    let resolved = resolvedOrigin(for: current)
    guard resolved != current else { return }
    panel.setFrame(
      NSRect(origin: resolved, size: panel.frame.size), display: true, animate: animated)
  }

  /// Áreas visíveis dos monitores, alargadas pela margem da sombra: o círculo pode encostar na
  /// borda, mas nunca fica debaixo da barra de menus ou do Dock.
  private func resolvedOrigin(for saved: NSPoint?) -> NSPoint {
    let inset = Metrics.Icon.shadowInset
    let screens = NSScreen.screens.map { $0.visibleFrame.insetBy(dx: -inset, dy: -inset) }
    return IconPlacement.resolve(
      saved: saved,
      iconSize: panel.frame.size,
      screens: screens,
      margin: IconPlacement.defaultMargin
    )
  }
}

#if DEBUG
  extension FloatingIconController {
    private func debugSend(_ type: NSEvent.EventType) {
      let local = NSPoint(x: panel.frame.width / 2, y: panel.frame.height / 2)
      guard
        let event = NSEvent.mouseEvent(
          with: type, location: local, modifierFlags: [],
          timestamp: ProcessInfo.processInfo.systemUptime,
          windowNumber: panel.windowNumber, context: nil, eventNumber: 0, clickCount: 1,
          pressure: 1)
      else { return }
      panel.sendEvent(event)
    }

    /// Entrega um clique de mouse ao ícone pelo mesmo caminho do mouse real (`NSWindow.sendEvent`),
    /// sem precisar da permissão de acessibilidade do macOS. Só para verificação em desenvolvimento.
    func debugSimulateClick() {
      debugSend(.leftMouseDown)
      debugSend(.leftMouseUp)
    }

    /// Arrasta o ícone em seis passos, como um mouse faria, e solta.
    func debugSimulateDrag(dx: CGFloat, dy: CGFloat) {
      guard let container = panel.contentView as? FloatingIconContainerView else { return }
      let start = NSPoint(x: panel.frame.midX, y: panel.frame.midY)
      var pointer = start
      container.pointerLocation = { pointer }
      debugSend(.leftMouseDown)
      for step in 1...6 {
        let fraction = CGFloat(step) / 6
        pointer = NSPoint(x: start.x + dx * fraction, y: start.y + dy * fraction)
        debugSend(.leftMouseDragged)
      }
      debugSend(.leftMouseUp)
      container.pointerLocation = { NSEvent.mouseLocation }
    }

    var debugInfo: [String: Any] { panel.debugInfo }
  }
#endif
