import AppKit
import TimbroKit

final class AppDelegate: NSObject, NSApplicationDelegate {
  private var iconController: FloatingIconController!
  private var controlsController: ControlsPanelController!
  private var statusItemController: StatusItemController!
  private var recording: RecordingController!
  private var meetingAudio: MeetingAudioChoice!
  private var bridge: BridgeController!
  /// A janela **Revisar falantes**, enquanto a sessão está em revisão (ticket 10).
  private var reviewWindow: ReviewWindowController?
  private var clipPlayer: (any ReviewAudioPlayer)?

  func applicationDidFinishLaunching(_ notification: Notification) {
    let microphone = MicrophoneChoice()
    meetingAudio = makeMeetingAudioChoice()
    recording = RecordingController(
      microphone: microphone, meetingAudio: meetingAudio, configuration: makeConfiguration())
    let actions = makeActions()

    controlsController = ControlsPanelController(
      actions: ControlsActions(
        startRecording: actions.startRecording,
        stopRecording: actions.stopRecording,
        pauseRecording: actions.pauseRecording,
        resumeRecording: actions.resumeRecording,
        retry: { [recording] in recording?.retry() },
        dismiss: { [weak self] in self?.dismissResult() },
        revealDestination: { [weak self] in
          self?.recording.revealDestination()
          self?.controlsController.close()
        },
        reviewSpeakers: { [weak self] in self?.openReview() },
        openSettings: actions.openSettings,
        openPrivacy: { [recording] in recording?.openPrivacy($0) }
      ),
      microphone: microphone, meetingAudio: meetingAudio)

    iconController = FloatingIconController()
    iconController.onClick = actions.toggleControls
    iconController.onDragBegan = { [weak self] in self?.controlsController.close() }
    iconController.show()

    statusItemController = StatusItemController(actions: actions)
    MainMenu.install(actions: actions)

    recording.session.onStateChange = { [weak self] state in self?.sessionDidChange(state) }
    recording.session.onWarningChange = { [meetingAudio] warning in
      meetingAudio?.warning = warning
    }

    bridge = BridgeController(session: recording.session)
    controlsController.setLink(bridge.link)
    if BridgeController.shouldServe { bridge.start() }

    #if DEBUG
      DebugLaunchOptions.apply(
        hooks: DebugHooks(
          openControls: { [weak self] in self?.toggleControls() },
          clickIcon: { [weak self] in self?.iconController.debugSimulateClick() },
          dragIcon: { [weak self] dx, dy in self?.iconController.debugSimulateDrag(dx: dx, dy: dy)
          },
          session: { [weak self] action in self?.debugSessionAction(action) },
          dumpState: { [weak self] in self?.debugState() ?? [:] }),
        controlsActions: ControlsActions())
    #endif
  }

  func applicationWillTerminate(_ notification: Notification) {
    bridge?.stop()
  }

  /// Clique no ícone do Dock: mostra o painel, como o clique no ícone flutuante.
  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool
  {
    if !controlsController.isOpen { toggleControls() }
    return false
  }

  // MARK: Ações

  private func makeActions() -> AppActions {
    AppActions(
      toggleControls: { [weak self] in self?.toggleControls() },
      chooseMicrophone: { Log.ui.info("Microfone: use o chip no painel") },
      chooseMeetingAudio: { [weak self] in
        // A origem se escolhe no chip do painel, que o item da barra de menus abre.
        if self?.controlsController.isOpen == false { self?.toggleControls() }
      },
      startRecording: { [weak self] in self?.recording.start() },
      stopRecording: { [weak self] in self?.recording.stop() },
      pauseRecording: { [weak self] in self?.recording.pause() },
      resumeRecording: { [weak self] in self?.recording.resume() },
      openSettings: { Log.ui.info("Ajustes: ainda sem janela (ticket 18)") },
      quit: { NSApp.terminate(nil) }
    )
  }

  /// Abre o painel junto do ícone. Se o menu da barra abriu o painel, o ícone continua sendo a
  /// âncora, porque ele é quem fica na tela.
  private func toggleControls() {
    controlsController.toggle(anchoredTo: iconController.circleFrame)
  }

  /// O **X** de uma tela de resultado: fecha o painel e volta a sessão a `ready`.
  private func dismissResult() {
    recording.dismiss()
    controlsController.close()
  }

  // MARK: Revisão de falantes

  /// **Revisar falantes**: a sessão passa a `reviewing` e a janela de revisão abre. Salvar grava a
  /// próxima versão do arquivo; sair mantém o arquivo como está. Nos dois casos a janela fecha e o
  /// painel mostra o resultado.
  private func openReview() {
    guard reviewWindow == nil, let context = recording.session.beginReview() else { return }
    controlsController.close()
    let player = makeClipPlayer()
    clipPlayer = player
    let model = ReviewModel(
      context: context, player: player,
      onSave: { [weak self] draft in
        self?.closeReviewWindow()
        self?.recording.session.saveReview(draft)
      },
      onLeave: { [weak self] in
        self?.closeReviewWindow()
        self?.recording.session.leaveReview()
      })
    let controller = ReviewWindowController(model: model)
    reviewWindow = controller
    controller.show()
  }

  private func closeReviewWindow() {
    guard let controller = reviewWindow else { return }
    reviewWindow = nil
    clipPlayer = nil
    controller.close()
    // O botão que chamou isto ainda está na pilha: a janela só é solta no próximo ciclo.
    Task { @MainActor in withExtendedLifetime(controller) {} }
  }

  private func makeClipPlayer() -> any ReviewAudioPlayer {
    #if DEBUG
      // O modo falso grava tons: tocar o trecho de verdade só faria barulho.
      if DebugFakes.isEnabled { return SilentClipPlayer() }
    #endif
    return ClipPlayer()
  }

  // MARK: Sessão

  /// Leva cada mudança de estado da sessão à interface: tela do painel, ícone e barra de menus.
  private func sessionDidChange(_ state: SessionState) {
    let screen = PanelScreen(
      state: state, pauseReason: recording.session.pauseReason,
      voiceNote: recording.session.voiceSeparationNote)
    controlsController.show(screen: screen)
    // A revisão tem janela própria: o painel sai da frente.
    if state.kind == "reviewing" { controlsController.close() }
    // O nome da outra pessoa vale para uma gravação só.
    if state.kind == "ready" { VoiceSeparation.shared.otherPersonName = "" }
    iconController.setRecording(state.kind == "recording")
    // Os painéis Gravando e Pausado dizem de quais fontes a gravação vem.
    let isOngoing = state.kind == "recording" || state.kind == "paused"
    meetingAudio.activeApp = isOngoing ? recording.session.sourceApp : nil
    statusItemController.update(state: state)
    // Fim, falha e falta de permissão aparecem sozinhos: a pessoa pode estar em outro app.
    if screen.opensItself, !controlsController.isOpen { toggleControls() }
  }

  private func makeMeetingAudioChoice() -> MeetingAudioChoice {
    #if DEBUG
      // Sem gravar nas preferências do Timbro de verdade: o modo falso já escolhe o Firefox.
      if DebugFakes.isEnabled { return MeetingAudioChoice(selected: DebugFakes.sourceApp) }
    #endif
    return MeetingAudioChoice()
  }

  private func makeConfiguration() -> SessionConfiguration? {
    #if DEBUG
      if DebugFakes.isEnabled { return DebugFakes.configuration() }
    #endif
    return nil
  }

  #if DEBUG
    private func debugSessionAction(_ action: String) {
      switch action {
      case "start": recording.start()
      case "start-mic-only":
        meetingAudio.selected = nil
        recording.start()
      case "choose-firefox": meetingAudio.selected = DebugFakes.sourceApp
      case "stop": recording.stop()
      case "retry": recording.retry()
      case "dismiss": dismissResult()
      // Pausam e retomam a sessão de verdade (ticket 07), que avisa o vínculo: o `collect` da
      // ponte sai por aqui, como no e2e do ticket 11.
      case "pause": recording.pause()
      case "resume": recording.resume()
      // A janela de revisão (ticket 10): cada ação chama o método que a tecla correspondente
      // chama em `ReviewModel`, para percorrer a revisão sem teclado nem acessibilidade.
      case "review": openReview()
      case "review-next": reviewWindow?.model.selectNext()
      case "review-previous": reviewWindow?.model.selectPrevious()
      case "review-confirm": reviewWindow?.model.confirmSelected()
      case "review-play": reviewWindow?.model.togglePlayback()
      case "review-save": reviewWindow?.model.save()
      case "review-leave": reviewWindow?.model.requestLeave()
      case "review-leave-confirm": reviewWindow?.model.confirmLeave()
      case "review-leave-cancel": reviewWindow?.model.cancelLeave()
      case _ where action.hasPrefix("review-name:"):
        reviewWindow?.model.nameDraft = String(action.dropFirst("review-name:".count))
      case _ where action.hasPrefix("review-select:"):
        reviewWindow?.model.select(SpeakerID(String(action.dropFirst("review-select:".count))))
      case _ where action.hasPrefix("review-move-first:"):
        // Move a primeira fala do grupo escolhido para o falante indicado.
        if let model = reviewWindow?.model, let first = model.selectedUtterances.first {
          model.move(first.id, to: SpeakerID(String(action.dropFirst("review-move-first:".count))))
        }
      default:
        if !DebugFakes.apply(scenarioAction: action) {
          Log.ui.error("Ação de depuração desconhecida")
        }
      }
    }

    private func processingStep() -> String {
      if case .processing(let step, _) = recording.session.state { return step.rawValue }
      return ""
    }

    private func missingPermissions() -> [String] {
      if case .needsPermission(let missing) = recording.session.state {
        return missing.map(\.rawValue).sorted()
      }
      return []
    }

    /// A janela de revisão e o modelo dela: o que a pessoa veria e o que as teclas fizeram.
    private func reviewDebugInfo() -> [String: Any] {
      guard let controller = reviewWindow else { return ["open": false] }
      let model = controller.model
      var info: [String: Any] = [
        "open": controller.isOpen,
        "windowTitle": controller.window?.title ?? "",
        "isKey": controller.window?.isKeyWindow ?? false,
        "frame": controller.window.map { NSStringFromRect($0.frame) } ?? "",
        "selectedGroup": model.selectedGroup?.displayName ?? "",
        "selectedGroupID": model.selectedGroupID?.rawValue ?? "",
        "nameDraft": model.nameDraft,
        "nameOptions": model.nameOptions,
        "hasChanges": model.hasChanges,
        "isPlaying": model.isPlaying,
        "canPlay": model.canPlay,
        "playbackError": model.playbackError ?? "",
        "announcement": model.announcement ?? "",
        "isConfirmingLeave": model.isConfirmingLeave,
        "groups": model.groups.map { group in
          [
            "id": group.id.rawValue, "displayName": group.displayName,
            "utterances": group.utteranceCount, "flagged": group.flaggedCount,
            "confirmed": group.isConfirmed, "label": group.accessibilityLabel,
          ] as [String: Any]
        },
      ]
      if let player = clipPlayer as? SilentClipPlayer {
        info["clips"] = player.clips.map { "\($0.start)–\($0.end)" }
      }
      return info
    }

    private func savedVersion() -> Int {
      if case .saved(_, let version, _) = recording.session.state { return version }
      return 0
    }

    private func debugState() -> [String: Any] {
      [
        "review": reviewDebugInfo(),
        "activationPolicy": NSApp.activationPolicy() == .regular ? "regular" : "outro",
        "appIsActive": NSApp.isActive,
        "icon": iconController.debugInfo,
        "controls": controlsController.debugInfo,
        "statusItem": statusItemController.debugInfo,
        "mainMenuTitles": NSApp.mainMenu?.items.compactMap { $0.submenu?.title } ?? [],
        "session": [
          "state": recording.session.state.kind,
          "pauseReason": recording.session.pauseReason?.rawValue ?? "",
          "stopReason": recording.session.stopReason?.rawValue ?? "",
          "levels": [
            "microphone": Double(recording.session.levels.microphone),
            "remote": Double(recording.session.levels.remote),
          ],
          "step": processingStep(),
          "savedVersion": savedVersion(),
          "usingFakes": DebugFakes.isEnabled,
          "missingPermissions": missingPermissions(),
          "meetingAudio": [
            "selected": meetingAudio.selected?.name ?? "",
            "active": meetingAudio.activeApp?.name ?? "",
            "warning": meetingAudio.warning?.message ?? "",
            "subtitle": RecordingSourcesSummary(
              sourceApp: meetingAudio.activeApp, warning: meetingAudio.warning
            ).subtitle,
          ],
        ],
        "bridge": [
          "presence": String(describing: bridge.link.presence),
          "signals": bridge.link.signals.count,
          "panelLine": LinkRow.text(for: bridge.link.presence).line,
        ],
        "voices": [
          "model": String(describing: VoiceSeparation.shared.modelState),
          "otherPersonName": VoiceSeparation.shared.otherPersonName,
          "note": recording.session.voiceSeparationNote ?? "",
          "controlsHeight": controlsController.screen.size.height,
        ],
        "fakeWorkFolder": DebugFakes.isEnabled ? DebugFakes.workFolder.path : "",
      ]
    }
  #endif
}
