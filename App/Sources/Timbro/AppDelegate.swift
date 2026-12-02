import AppKit
import TimbroKit

final class AppDelegate: NSObject, NSApplicationDelegate {
  private var iconController: FloatingIconController!
  private var controlsController: ControlsPanelController!
  private var statusItemController: StatusItemController!
  private var recording: RecordingController!
  private var bridge: BridgeController!

  func applicationDidFinishLaunching(_ notification: Notification) {
    let microphone = MicrophoneChoice()
    recording = RecordingController(microphone: microphone, configuration: makeConfiguration())
    let actions = makeActions()

    controlsController = ControlsPanelController(
      actions: ControlsActions(
        chooseMeetingAudio: { Log.ui.info("Áudio da reunião: menu de origem ainda não existe") },
        startRecording: actions.startRecording,
        stopRecording: actions.stopRecording,
        retry: { [recording] in recording?.retry() },
        dismiss: { [weak self] in self?.dismissResult() },
        revealDestination: { [weak self] in
          self?.recording.revealDestination()
          self?.controlsController.close()
        },
        openSettings: actions.openSettings,
        openMicrophonePrivacy: { [recording] in recording?.openMicrophonePrivacy() }
      ),
      microphone: microphone)

    iconController = FloatingIconController()
    iconController.onClick = actions.toggleControls
    iconController.onDragBegan = { [weak self] in self?.controlsController.close() }
    iconController.show()

    statusItemController = StatusItemController(actions: actions)
    MainMenu.install(actions: actions)

    recording.session.onStateChange = { [weak self] state in self?.sessionDidChange(state) }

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
      chooseMeetingAudio: { Log.ui.info("Áudio da reunião: menu de origem ainda não existe") },
      startRecording: { [weak self] in self?.recording.start() },
      stopRecording: { [weak self] in self?.recording.stop() },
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

  // MARK: Sessão

  /// Leva cada mudança de estado da sessão à interface: tela do painel, ícone e barra de menus.
  private func sessionDidChange(_ state: SessionState) {
    let screen = PanelScreen(state: state)
    controlsController.show(screen: screen)
    iconController.setRecording(state.kind == "recording")
    statusItemController.update(state: state)
    // Fim, falha e falta de permissão aparecem sozinhos: a pessoa pode estar em outro app.
    if screen.opensItself, !controlsController.isOpen { toggleControls() }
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
      case "stop": recording.stop()
      case "retry": recording.retry()
      case "dismiss": dismissResult()
      // A pausa é do ticket 07. Até lá estes dois exercitam o `collect` da ponte.
      case "pause": bridge.link.pause()
      case "resume": bridge.link.resume()
      default: Log.ui.error("Ação de depuração desconhecida")
      }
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
          "usingFakes": DebugFakes.isEnabled,
        ],
        "bridge": [
          "presence": String(describing: bridge.link.presence),
          "signals": bridge.link.signals.count,
          "panelLine": LinkRow.text(for: bridge.link.presence).line,
        ],
        "fakeWorkFolder": DebugFakes.isEnabled ? DebugFakes.workFolder.path : "",
      ]
    }
  #endif
}
