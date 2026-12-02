import AppKit
import SwiftUI
import TimbroKit

/// Abre e fecha o painel **Gravar reunião** junto do ícone.
final class ControlsPanelController {
  private let panel: ControlsPanel
  private let presentation = ControlsPresentation()
  private var clickMonitor: Any?
  /// Evita que o fim de uma animação de saída esconda um painel reaberto no meio dela.
  private var closeGeneration = 0

  private(set) var isOpen = false

  init(actions: ControlsActions) {
    let side = Metrics.Panel.shadowInset * 2
    panel = ControlsPanel(
      size: CGSize(
        width: Metrics.Panel.width + side,
        height: Metrics.Panel.height + side
      ))
    let hosting = FirstMouseHostingView(
      rootView: ControlsPanelView(presentation: presentation, actions: actions))
    hosting.sizingOptions = []
    panel.contentView = hosting
  }

  func toggle(anchoredTo anchor: NSRect) {
    isOpen ? close() : open(anchoredTo: anchor)
  }

  func open(anchoredTo anchor: NSRect) {
    guard !isOpen else { return }
    isOpen = true
    closeGeneration += 1

    let screen = Self.screen(containing: anchor)
    let placement = ControlsPlacement.resolve(
      anchor: anchor,
      panelSize: CGSize(width: Metrics.Panel.width, height: Metrics.Panel.height),
      visibleFrame: screen.visibleFrame,
      gap: Metrics.Panel.gapToIcon,
      edgeInset: Metrics.Panel.screenEdgeInset
    )
    presentation.anchor = Self.unitPoint(for: placement)
    panel.setFrame(
      placement.frame.insetBy(dx: -Metrics.Panel.shadowInset, dy: -Metrics.Panel.shadowInset),
      display: false
    )
    // `orderFrontRegardless` mostra a janela sem ativar o app, sem tirar o foco do app da frente.
    panel.orderFrontRegardless()
    installClickMonitor()
    Log.ui.info("Painel Gravar reunião aberto")

    // O SwiftUI precisa desenhar o primeiro quadro fechado para a entrada animar.
    Task { @MainActor in presentation.isPresented = true }
  }

  func close() {
    guard isOpen else { return }
    isOpen = false
    presentation.isPresented = false
    removeClickMonitor()
    Log.ui.info("Painel Gravar reunião fechado")

    closeGeneration += 1
    let generation = closeGeneration
    Task { @MainActor in
      try? await Task.sleep(for: .milliseconds(140))
      if generation == closeGeneration, !isOpen { panel.orderOut(nil) }
    }
  }

  // MARK: Fechar ao clicar fora

  /// Clique em qualquer outro app fecha o painel. Cliques nas janelas do próprio Timbro não
  /// passam por este monitor. Monitorar o mouse de outros apps não exige permissão.
  private func installClickMonitor() {
    removeClickMonitor()
    clickMonitor = NSEvent.addGlobalMonitorForEvents(
      matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]
    ) { [weak self] _ in
      MainActor.assumeIsolated { self?.close() }
    }
  }

  private func removeClickMonitor() {
    if let clickMonitor { NSEvent.removeMonitor(clickMonitor) }
    clickMonitor = nil
  }

  // MARK: Geometria

  private static func screen(containing rect: NSRect) -> NSScreen {
    let best = NSScreen.screens.max {
      $0.frame.intersection(rect).area < $1.frame.intersection(rect).area
    }
    return best ?? NSScreen.main ?? NSScreen.screens[0]
  }

  private static func unitPoint(for placement: ControlsPlacement) -> UnitPoint {
    switch (placement.vertical, placement.horizontal) {
    case (.below, .trailing): .topTrailing
    case (.below, .leading): .topLeading
    case (.above, .trailing): .bottomTrailing
    case (.above, .leading): .bottomLeading
    }
  }
}

extension NSRect {
  fileprivate var area: CGFloat { isNull ? 0 : width * height }
}

#if DEBUG
  extension ControlsPanelController {
    var debugInfo: [String: Any] {
      panel.debugInfo.merging(["isOpen": isOpen]) { $1 }
    }
  }
#endif
