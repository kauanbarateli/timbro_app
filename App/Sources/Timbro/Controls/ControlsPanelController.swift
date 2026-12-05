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
      .environment(VoiceSeparation.shared)
      // `TIMBRO_REDUCE_MOTION=1` para o spinner de **Preparando** (desenvolvimento).
      .reduceMotionOverride())
    hosting.sizingOptions = []
    panel.contentView = hosting
    // O Esc é uma ação de teclado, repetida muitas vezes por dia: fecha sem esperar animação.
    panel.onCancel = { [weak self] in self?.close(animated: false) }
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
      panel.hasTextField = extras.showsName
    } else {
      panel.hasTextField = false
    }
    guard isOpen, let anchor, newScreen.size != oldSize else { return }
    place(anchoredTo: anchor)
  }

  /// O ícone mudou de lugar sem a pessoa arrastar (os monitores mudaram): o painel aberto vai atrás
  /// dele e escolhe de novo o lado em que cabe.
  func reanchor(to anchor: NSRect) {
    guard isOpen else { return }
    place(anchoredTo: anchor)
  }

  /// Abre ou fecha a pedido da pessoa: o teclado vem para o painel quando ele abre.
  func toggle(anchoredTo anchor: NSRect) {
    isOpen ? close() : open(anchoredTo: anchor, byPerson: true)
  }

  /// Posiciona a janela junto do ícone, com o tamanho da tela atual.
  private func place(anchoredTo anchor: NSRect) {
    self.anchor = anchor
    let placement = ControlsPlacement.resolve(
      anchor: anchor,
      panelSize: presentation.screen.size,
      visibleFrame: ScreenGeometry.visibleFrame(containing: anchor),
      gap: Metrics.Panel.gapToIcon,
      edgeInset: Metrics.Panel.screenEdgeInset
    )
    presentation.anchor = Self.unitPoint(for: placement)
    panel.setFrame(
      placement.frame.insetBy(dx: -Metrics.Panel.shadowInset, dy: -Metrics.Panel.shadowInset),
      display: true
    )
  }

  /// Abre o painel. `byPerson` é verdadeiro quando a pessoa pediu (clique no ícone, menu, VoiceOver):
  /// o painel vira a janela-chave, sem ativar o app, e o botão principal recebe o foco. Um painel
  /// que abre sozinho não toma o teclado.
  func open(anchoredTo anchor: NSRect, byPerson: Bool = false) {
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
    panel.takesKeyboard = byPerson
    presentation.keyboard.isActive = byPerson
    if byPerson { panel.makeKey() }
    installClickMonitor()
    Log.ui.info("Painel Gravar reunião aberto")

    // O SwiftUI precisa desenhar o primeiro quadro fechado para a entrada animar.
    Task { @MainActor in
      // Um Esc antes deste quadro já fechou o painel, e a próxima abertura precisa partir fechada.
      guard isOpen else { return }
      presentation.isPresented = true
      if byPerson { presentation.keyboard.request += 1 }
    }
  }

  /// Fecha o painel. Sem `animated`, a janela sai na hora.
  func close(animated: Bool = true) {
    guard isOpen else { return }
    isOpen = false
    presentation.keyboard.isActive = false
    panel.takesKeyboard = false
    removeClickMonitor()
    Log.ui.info("Painel Gravar reunião fechado")

    closeGeneration += 1
    guard animated else {
      var transaction = Transaction()
      transaction.disablesAnimations = true
      withTransaction(transaction) { presentation.isPresented = false }
      // O estado fechado é desenhado antes de a janela sair, para a próxima abertura não mostrar
      // por um quadro o painel como estava.
      panel.contentView?.layoutSubtreeIfNeeded()
      panel.orderOut(nil)
      return
    }
    presentation.isPresented = false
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
    #if DEBUG
      if ControlsPanel.isClickThrough { return }
    #endif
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

  private static func unitPoint(for placement: ControlsPlacement) -> UnitPoint {
    switch (placement.vertical, placement.horizontal) {
    case (.below, .trailing): .topTrailing
    case (.below, .leading): .topLeading
    case (.above, .trailing): .bottomTrailing
    case (.above, .leading): .bottomLeading
    }
  }
}

#if DEBUG
  extension ControlsPanelController {
    /// A janela do painel, para o despejo da árvore de acessibilidade (ticket 19).
    var debugWindow: NSWindow { panel }

    var debugInfo: [String: Any] {
      var canReview = false
      var canRetryOrganization = false
      var offersNewRecording = false
      var offersRetranscription = false
      var choices: [String] = []
      switch presentation.screen {
      case .saved(_, _, _, let review, let retry, let new, let again):
        (canReview, canRetryOrganization, offersNewRecording) = (review, retry, new)
        offersRetranscription = again
      case .retranscriptionChoice(let options): choices = options.map(\.accessibilityLabel)
      case .organizationFailed: canRetryOrganization = true
      default: break
      }
      return panel.debugInfo.merging(panel.debugFieldColors) { $1 }.merging([
        "isOpen": isOpen, "screen": "\(presentation.screen.kind)",
        "title": presentation.screen.noticeTitle ?? "",
        "contentSize": NSStringFromSize(presentation.screen.size),
        "canReview": canReview, "canRetryOrganization": canRetryOrganization,
        "offersNewRecording": offersNewRecording,
        "offersRetranscription": offersRetranscription, "retranscriptionChoices": choices,
        "chipMenu": ChipMenuDebug.info,
        "spinner": SpinnerRingView.debugInfo(in: panel.contentView),
      ]) { $1 }
    }
  }
#endif
