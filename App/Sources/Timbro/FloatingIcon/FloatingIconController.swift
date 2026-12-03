import AppKit
import SwiftUI
import TimbroKit

/// Dono do ícone flutuante: cria a janela, restaura e guarda a posição, troca de formato e leva a
/// pose e a amplitude da sessão ao desenho.
@MainActor
final class FloatingIconController {
  var onClick: (() -> Void)?
  var onDragBegan: (() -> Void)?
  /// Há quanto tempo a gravação corre (ou correu, se pausada). O ícone o diz ao VoiceOver.
  var elapsed: (() -> TimeInterval?)?
  /// Os monitores mudaram e o ícone foi reacomodado (ou ficou onde estava): quem está ancorado
  /// nele, como o painel aberto, acompanha.
  var onScreensChanged: (() -> Void)?

  private let panel: FloatingIconPanel
  private let container: FloatingIconContainerView
  private let model = FloatingIconModel()
  private let store: any PlacementStore
  private var doneTask: Task<Void, Never>?

  /// Quanto tempo o ícone fica na pose de "salvo" antes de voltar ao repouso (prancha 10:
  /// "Concluído · volta ao repouso"). O painel de resultado continua aberto.
  static let doneDuration: Duration = .seconds(2.5)

  /// A janela do ícone: o corpo do formato mais a margem da sombra.
  static func windowSize(for style: IconStyle) -> CGSize {
    let inset = Metrics.Icon.shadowInset * 2
    return CGSize(
      width: style.bodySize.width + inset, height: style.bodySize.height + inset)
  }

  init(store: any PlacementStore = UserDefaultsPlacementStore(), style: IconStyle = .default) {
    self.store = store
    let size = Self.windowSize(for: style)
    panel = FloatingIconPanel(size: size)
    model.style = style

    let hosting = FirstMouseHostingView(
      rootView: FloatingIconView(model: model).reduceMotionOverride())
    hosting.frame = CGRect(origin: .zero, size: size)
    hosting.sizingOptions = []

    container = FloatingIconContainerView(content: hosting)
    container.style = style
    container.onPressChanged = { [model] pressed in model.isPressed = pressed }
    container.onClick = { [weak self] in self?.onClick?() }
    container.onDragBegan = { [weak self] in self?.onDragBegan?() }
    container.onDragEnd = { [weak self] origin in self?.finishDrag(at: origin) }
    container.spokenLabel = { [weak self] in
      guard let self else { return "Timbro" }
      return self.model.pose.accessibilityLabel(elapsed: self.elapsed?())
    }
    panel.contentView = container
    #if DEBUG
      // Só quando pedido, como no painel (`ControlsPanel.isClickThrough`).
      if ControlsPanel.isClickThrough { panel.ignoresMouseEvents = true }
    #endif

    // O controlador vive até o app encerrar, então o observador nunca precisa ser removido.
    NotificationCenter.default.addObserver(
      forName: NSApplication.didChangeScreenParametersNotification,
      object: nil, queue: .main
    ) { [weak self] _ in
      MainActor.assumeIsolated { self?.screensChanged() }
    }
  }

  /// O retângulo do ícone (sem a margem da sombra), em coordenadas globais. Âncora do painel.
  var iconFrame: NSRect {
    panel.frame.insetBy(dx: Metrics.Icon.shadowInset, dy: Metrics.Icon.shadowInset)
  }

  var style: IconStyle { model.style }

  /// A pose que o estado da sessão pede. "Salvo" dura um instante e o ícone volta ao repouso.
  func setPose(_ pose: IconPose) {
    doneTask?.cancel()
    doneTask = nil
    guard pose != model.pose else { return }
    model.pose = pose
    if pose == .done {
      doneTask = Task { [weak self] in
        try? await Task.sleep(for: Self.doneDuration)
        guard !Task.isCancelled, let self, self.model.pose == .done else { return }
        self.model.pose = .idle
      }
    }
  }

  /// O RMS linear da captura (`IconAmplitude.level(of:)`), a até 30 Hz. Não redesenha nada por si:
  /// o próximo quadro do glifo o lê e o leva à escala do ícone.
  func setLevel(_ rms: Float) {
    model.amplitude.setRMS(rms)
  }

  /// Troca o formato, mantendo o ícone onde está: a janela muda de tamanho ao redor do centro, a
  /// posição nova fica guardada e o ícone nunca sai da tela.
  func apply(style: IconStyle) {
    guard style != model.style else { return }
    let old = panel.frame
    let size = Self.windowSize(for: style)
    let proposed = NSPoint(x: old.midX - size.width / 2, y: old.midY - size.height / 2)
    let origin = resolvedOrigin(for: proposed, size: size)
    model.style = style
    container.style = style
    panel.setFrame(NSRect(origin: origin, size: size), display: true)
    store.save(origin)
    Log.ui.info("Formato do ícone trocado")
  }

  func show() {
    panel.setFrameOrigin(resolvedOrigin(for: store.load(), size: panel.frame.size))
    panel.orderFrontRegardless()
    Log.ui.info("Ícone flutuante visível")
  }

  // MARK: Posição

  private func finishDrag(at origin: NSPoint) {
    let resolved = resolvedOrigin(for: origin, size: panel.frame.size)
    if resolved != origin {
      panel.setFrame(NSRect(origin: resolved, size: panel.frame.size), display: true, animate: true)
    }
    store.save(resolved)
    Log.ui.debug("Posição do ícone salva")
  }

  /// Um monitor foi ligado, desligado ou reorganizado. A posição que a pessoa escolheu continua
  /// guardada: se o monitor onde ela estava voltar, o ícone volta com ele. Enquanto não volta, ele
  /// fica dentro de um monitor que existe.
  private func screensChanged() {
    let current = panel.frame.origin
    let target = IconPlacement.settle(
      preferred: store.load(), current: current, iconSize: panel.frame.size,
      screens: paddedScreens, margin: IconPlacement.defaultMargin)
    if target != current {
      panel.setFrame(NSRect(origin: target, size: panel.frame.size), display: true)
      Log.ui.info("Ícone reacomodado depois de mudar os monitores")
    }
    onScreensChanged?()
  }

  /// Áreas visíveis dos monitores, alargadas pela margem da sombra: o ícone pode encostar na
  /// borda, mas nunca fica debaixo da barra de menus ou do Dock.
  private func resolvedOrigin(for saved: NSPoint?, size: CGSize) -> NSPoint {
    IconPlacement.resolve(
      saved: saved,
      iconSize: size,
      screens: paddedScreens,
      margin: IconPlacement.defaultMargin
    )
  }

  private var paddedScreens: [CGRect] {
    let inset = Metrics.Icon.shadowInset
    return ScreenGeometry.visibleFrames.map { $0.insetBy(dx: -inset, dy: -inset) }
  }
}

#if DEBUG
  extension FloatingIconController {
    /// A janela do ícone, para o despejo da árvore de acessibilidade (ticket 19).
    var debugWindow: NSWindow { panel }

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

    /// Este ponto, medido do centro do ícone, responde ao mouse?
    func debugHit(atOffsetFromCenter offset: CGPoint) -> Bool {
      let screenPoint = NSPoint(x: panel.frame.midX + offset.x, y: panel.frame.midY + offset.y)
      let windowPoint = panel.convertPoint(fromScreen: screenPoint)
      guard let parent = container.superview else { return false }
      return container.hitTest(parent.convert(windowPoint, from: nil)) != nil
    }

    /// Onde o mouse responde: o centro, o meio da borda, o canto do retângulo e um ponto fora.
    private var debugHits: [String: Bool] {
      let half = CGSize(
        width: model.style.bodySize.width / 2, height: model.style.bodySize.height / 2)
      return [
        "center": debugHit(atOffsetFromCenter: .zero),
        "edge": debugHit(atOffsetFromCenter: CGPoint(x: half.width - 1, y: 0)),
        "corner": debugHit(atOffsetFromCenter: CGPoint(x: half.width - 1, y: half.height - 1)),
        "outside": debugHit(atOffsetFromCenter: CGPoint(x: half.width + 4, y: 0)),
      ]
    }

    var debugInfo: [String: Any] {
      panel.debugInfo.merging([
        "style": model.style.rawValue,
        "pose": String(describing: model.pose),
        "windowSize": NSStringFromSize(panel.frame.size),
        "iconFrame": NSStringFromRect(iconFrame),
        "frames": IconFrameCounter.floating,
        "clockRate": IconMotion.frameRate(
          style: model.style, pose: model.pose, reduceMotion: DebugReduceMotion.isOn) ?? 0,
        "reduceMotion": DebugReduceMotion.isOn,
        "amplitude": [
          "rms": Double(model.amplitude.debugLevels.rms),
          "target": Double(model.amplitude.debugLevels.target),
          "level": Double(model.amplitude.debugLevels.level),
        ],
        "accessibilityLabel": container.accessibilityLabel() ?? "",
        "accessibilityHelp": container.accessibilityHelp() ?? "",
        "hits": debugHits,
      ]) { $1 }
    }

    /// O ícone como está agora, num PNG, sem a permissão de gravação de tela.
    func debugSnapshot(to url: URL, scale: Double) -> Bool {
      guard let view = panel.contentView else { return false }
      view.layoutSubtreeIfNeeded()
      let bounds = view.bounds
      guard
        let rep = NSBitmapImageRep(
          bitmapDataPlanes: nil, pixelsWide: Int(bounds.width * scale),
          pixelsHigh: Int(bounds.height * scale), bitsPerSample: 8, samplesPerPixel: 4,
          hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0,
          bitsPerPixel: 0)
      else { return false }
      rep.size = bounds.size
      view.cacheDisplay(in: bounds, to: rep)
      guard let data = rep.representation(using: .png, properties: [:]) else { return false }
      return (try? data.write(to: url)) != nil
    }
  }
#endif
