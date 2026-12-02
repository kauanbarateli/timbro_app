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
  /// Retângulo do ícone em que o painel está ancorado, enquanto aberto.
  private var anchor: NSRect?
  private let microphone: MicrophoneChoice
  private let meetingAudio: MeetingAudioChoice

  private(set) var isOpen = false

  var screen: PanelScreen { presentation.screen }

  init(actions: ControlsActions, microphone: MicrophoneChoice, meetingAudio: MeetingAudioChoice) {
    self.microphone = microphone
    self.meetingAudio = meetingAudio
    let side = Metrics.Panel.shadowInset * 2
    let size = PanelScreen.controls.size
    panel = ControlsPanel(size: CGSize(width: size.width + side, height: size.height + side))
    let hosting = FirstMouseHostingView(
      rootView: ControlsPanelView(
        presentation: presentation, actions: actions, microphone: microphone
      )
      .environment(meetingAudio)
      .environment(VoiceSeparation.shared))
    hosting.sizingOptions = []
    panel.contentView = hosting
    trackControlsLayout()
  }

  // MARK: Linhas extras dos controles (ticket 09)

  /// O que a tela de controles mostra a mais agora: o campo do nome e a linha do modelo, quando
  /// há um app de reunião escolhido.
  private func currentExtras() -> ControlsExtras {
    VoiceSeparation.shared.controlsExtras(hasMeetingAudio: meetingAudio.selected != nil)
  }

  /// As telas de controles viram `.controlsExtended` quando há linhas extras.
  private func normalized(_ screen: PanelScreen) -> PanelScreen {
    guard screen.kind == .controls else { return screen }
    let extras = currentExtras()
    return extras.isEmpty ? .controls : .controlsExtended(extras)
  }

  /// A escolha do app de reunião e o estado do modelo mudam o tamanho do painel aberto.
  private func trackControlsLayout() {
    withObservationTracking {
      _ = currentExtras()
    } onChange: { [weak self] in
      Task { @MainActor in
        guard let self else { return }
        if self.presentation.screen.kind == .controls { self.show(screen: .controls) }
        self.trackControlsLayout()
      }
    }
  }

  /// O Vínculo que a linha "Meet vinculado" do painel de gravação acompanha.
  func setLink(_ link: TimbroKit.Link) {
    presentation.link = link
  }

  /// Troca a tela mostrada. Se o painel está aberto e a nova tela tem outro tamanho, a janela
  /// acompanha, presa ao ícone.
  func show(screen requested: PanelScreen) {
    let newScreen = normalized(requested)
    let oldSize = presentation.screen.size
    presentation.screen = newScreen
    if case .controlsExtended(let extras) = newScreen {
      panel.allowsKey = extras.showsName
    } else {
      panel.allowsKey = false
    }
    guard isOpen, let anchor, newScreen.size != oldSize else { return }
    place(anchoredTo: anchor)
  }

  func toggle(anchoredTo anchor: NSRect) {
    isOpen ? close() : open(anchoredTo: anchor)
  }

  /// Posiciona a janela junto do ícone, com o tamanho da tela atual.
  private func place(anchoredTo anchor: NSRect) {
    self.anchor = anchor
    let screen = Self.screen(containing: anchor)
    let placement = ControlsPlacement.resolve(
      anchor: anchor,
      panelSize: presentation.screen.size,
      visibleFrame: screen.visibleFrame,
      gap: Metrics.Panel.gapToIcon,
      edgeInset: Metrics.Panel.screenEdgeInset
    )
    presentation.anchor = Self.unitPoint(for: placement)
    panel.setFrame(
      placement.frame.insetBy(dx: -Metrics.Panel.shadowInset, dy: -Metrics.Panel.shadowInset),
      display: true
    )
  }

  func open(anchoredTo anchor: NSRect) {
    guard !isOpen else { return }
    isOpen = true
    closeGeneration += 1
    // Um microfone ligado depois do início do app aparece na lista.
    microphone.refresh()
    meetingAudio.refresh()
    VoiceSeparation.shared.refresh()
    // A tela de controles pode ter ganhado ou perdido linhas desde a última vez.
    if presentation.screen.kind == .controls { show(screen: .controls) }
    place(anchoredTo: anchor)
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
      var canReview = false
      if case .saved(_, _, _, let value) = presentation.screen { canReview = value }
      return panel.debugInfo.merging([
        "isOpen": isOpen, "screen": "\(presentation.screen.kind)",
        "contentSize": NSStringFromSize(presentation.screen.size),
        "canReview": canReview,
      ]) { $1 }
    }
  }
#endif
