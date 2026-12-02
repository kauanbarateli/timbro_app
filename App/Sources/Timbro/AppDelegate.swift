import AppKit
import TimbroKit

final class AppDelegate: NSObject, NSApplicationDelegate {
  private var iconController: FloatingIconController!
  private var controlsController: ControlsPanelController!
  private var statusItemController: StatusItemController!
  private var recording: RecordingController!
  private var meetingAudio: MeetingAudioChoice!
  private var bridge: BridgeController!
  private var settings: SettingsWindowController!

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
    settings = SettingsWindowController(
      preferences: AppPreferences.shared, integrations: IntegrationsModel(link: bridge.link))

    #if DEBUG
      DebugLaunchOptions.apply(
        hooks: DebugHooks(
          openControls: { [weak self] in self?.toggleControls() },
          clickIcon: { [weak self] in self?.iconController.debugSimulateClick() },
          dragIcon: { [weak self] dx, dy in self?.iconController.debugSimulateDrag(dx: dx, dy: dy)
          },
          session: { [weak self] action in self?.debugSessionAction(action) },
          settings: { [weak self] action, value in self?.settings.debugAction(action, value: value)
          },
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
      openSettings: { [weak self] in self?.openSettings() },
      quit: { NSApp.terminate(nil) }
    )
  }

  /// Abre o painel junto do ícone. Se o menu da barra abriu o painel, o ícone continua sendo a
  /// âncora, porque ele é quem fica na tela.
  private func toggleControls() {
    controlsController.toggle(anchoredTo: iconController.circleFrame)
  }

  /// Abre a janela de Configurações. O painel fecha, porque o botão de ajustes está nele.
  private func openSettings() {
    controlsController.close()
    settings.show()
  }

  /// O **X** de uma tela de resultado: fecha o painel e volta a sessão a `ready`.
  private func dismissResult() {
    recording.dismiss()
    controlsController.close()
  }

  // MARK: Sessão

  /// Leva cada mudança de estado da sessão à interface: tela do painel, ícone e barra de menus.
  private func sessionDidChange(_ state: SessionState) {
    let screen = PanelScreen(
      state: state, pauseReason: recording.session.pauseReason,
      voiceNote: recording.session.voiceSeparationNote)
    controlsController.show(screen: screen)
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

    private func debugState() -> [String: Any] {
      [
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
        "settings": settings.debugInfo,
        "fakeWorkFolder": DebugFakes.isEnabled ? DebugFakes.workFolder.path : "",
      ]
    }
  #endif
}
