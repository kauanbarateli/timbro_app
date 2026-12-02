import AppKit
import TimbroKit

final class AppDelegate: NSObject, NSApplicationDelegate {
  private var iconController: FloatingIconController!
  private var controlsController: ControlsPanelController!
  private var statusItemController: StatusItemController!
  private var recording: RecordingController!
  private var meetingAudio: MeetingAudioChoice!
  private var bridge: BridgeController!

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
        recoverInterrupted: { [recording] in recording?.recover() },
        discardInterrupted: { [recording] in recording?.discard() },
        chooseOtherFolder: { [weak self] in self?.chooseOtherFolder() },
        acknowledgeNotice: { [weak self] in self?.acknowledgeNotice() },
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
    resumePendingSessionsSoon()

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
      startRecording: { [weak self] in self?.startRecording() },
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

  /// **Iniciar gravação**. Com uma gravação interrompida por resolver, não começa outra: mostra o
  /// painel que pede para processar ou descartar a anterior.
  private func startRecording() {
    if case .interrupted = recording.session.state {
      if !controlsController.isOpen { toggleControls() }
      return
    }
    recording.start()
  }

  /// O **X** de uma tela de resultado: fecha o painel e volta a sessão a `ready`.
  private func dismissResult() {
    recording.dismiss()
    controlsController.close()
  }

  // MARK: Sessões pendentes (ticket 08)

  /// Ao abrir o app: limpa as sessões com mais de 7 dias, tenta de novo as exportações pendentes e
  /// oferece a gravação interrompida. Espera um instante, como `--open-controls`, para o ícone
  /// ocupar a posição final antes de o painel se ancorar nele.
  private func resumePendingSessionsSoon() {
    #if DEBUG
      // As verificações que só desenham telas não mexem nas sessões do disco.
      if DebugLaunchOptions.isRenderOnly { return }
    #endif
    Task { @MainActor [weak self] in
      try? await Task.sleep(for: .milliseconds(400))
      guard let self else { return }
      self.recording.session.resumePendingSessions()
      // Sem nada a retomar, o estado não muda; o aviso da retenção, se houver, ainda aparece.
      self.refreshScreen()
    }
  }

  /// **Escolher outro local**: pede a pasta e exporta para ela o documento já processado.
  private func chooseOtherFolder() {
    let panel = NSOpenPanel()
    panel.canChooseFiles = false
    panel.canChooseDirectories = true
    panel.canCreateDirectories = true
    panel.allowsMultipleSelection = false
    panel.message = "Escolha onde salvar a transcrição"
    panel.prompt = "Salvar aqui"
    panel.directoryURL = URL.documentsDirectory
    NSApp.activate(ignoringOtherApps: true)
    panel.begin { [weak self] response in
      guard response == .OK, let folder = panel.url else { return }
      MainActor.assumeIsolated { self?.recording.export(to: folder) }
    }
  }

  /// **Entendi**, no aviso de sessões apagadas pela retenção.
  private func acknowledgeNotice() {
    recording.acknowledgeRetentionNotice()
    refreshScreen()
    controlsController.close()
  }

  // MARK: Sessão

  /// Leva cada mudança de estado da sessão à interface: tela do painel, ícone e barra de menus.
  private func sessionDidChange(_ state: SessionState) {
    let screen = refreshScreen()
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

  /// Mostra no painel a tela que o estado da sessão pede, e a devolve.
  @discardableResult
  private func refreshScreen() -> PanelScreen {
    let session = recording.session
    let screen = PanelScreen(
      state: session.state, pauseReason: session.pauseReason,
      voiceNote: session.voiceSeparationNote, recovery: session.recovery,
      retentionNotice: session.retentionNotice)
    controlsController.show(screen: screen)
    if screen.opensItself, !controlsController.isOpen { toggleControls() }
    return screen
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
      // Do ticket 08: agem como os botões dos painéis de recuperação e de pasta indisponível.
      case "recover": recording.recover()
      case "discard": recording.discard()
      case "acknowledge-notice": acknowledgeNotice()
      case _ where action.hasPrefix("export-to:"):
        // **Escolher outro local**, sem o seletor de pastas do macOS.
        recording.export(to: URL(fileURLWithPath: String(action.dropFirst("export-to:".count))))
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

    /// O que o painel **Gravação interrompida** diz, para a evidência.
    private func recoveryInfo() -> [String: Any] {
      guard let recovery = recording.session.recovery else { return [:] }
      return [
        "sessionID": recovery.sessionID.uuidString.lowercased(),
        "recordedSeconds": recovery.recordedDuration,
        "source": recovery.sourceName ?? "",
        "message": recovery.message(),
      ]
    }

    private func exportPendingInfo() -> [String: Any] {
      guard case .exportPending(let reason) = recording.session.state else { return [:] }
      return [
        "message": reason.message,
        "folder": reason.folder.path,
        "panel": PanelScreen.exportPendingMessage(reason),
      ]
    }

    /// Os nomes das pastas de sessão no disco, para a evidência de retenção e recuperação.
    private func sessionFolderNames() -> [String] {
      guard DebugFakes.isEnabled else { return [] }
      let root = DebugFakes.workFolder.appending(path: "Sessoes", directoryHint: .isDirectory)
      return ((try? FileManager.default.contentsOfDirectory(atPath: root.path)) ?? []).sorted()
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
          "recovery": recoveryInfo(),
          "exportPending": exportPendingInfo(),
          "retentionNotice": recording.session.retentionNotice ?? "",
          "sessionFolders": sessionFolderNames(),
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
