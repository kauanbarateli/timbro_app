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
  /// A pessoa pediu **Nova gravação** no painel salvo: os controles passam na frente do aviso de
  /// uma reunião anterior, até a gravação começar ou o painel ser aberto de novo (ticket 26).
  private var showsControlsOverNotice = false
  /// O painel salvo mostra a escolha do motor de **Transcrever de novo…** (ticket 43).
  private var isChoosingEngine = false
  /// A nova transcrição pedida na revisão: o painel abre quando ela começar.
  private var showsNextProcessing = false
  private var settings: SettingsWindowController!
  /// Diz ao VoiceOver cada transição de estado (ticket 19).
  private let announcer = AccessibilityAnnouncer()

  /// Os pesos do Parakeet: os de verdade, ou os de mentira do `--fake-session` (sem rede), para o
  /// mesmo fluxo ser percorrido sem baixar nada.
  static var parakeetModels: ParakeetModels {
    #if DEBUG
      if DebugFakes.isEnabled { return DebugFakes.parakeetModels }
    #endif
    return ParakeetModels()
  }

  /// O modelo do Parakeet que Configurações mostra.
  static var parakeetModel: ModelInstallation {
    #if DEBUG
      if DebugFakes.isEnabled { return DebugFakes.parakeetModel }
    #endif
    return .parakeet(models: parakeetModels)
  }

  /// O Claude Code que Configurações mostra: o do Mac, ou o do `--fake-session`.
  static var claudeCode: ClaudeCodeModel {
    #if DEBUG
      if DebugFakes.isEnabled { return DebugClaude.model }
    #endif
    return ClaudeCodeModel()
  }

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
        retryOrganization: { [weak self] in self?.retryOrganization() },
        newRecording: { [weak self] in self?.newRecording() },
        dismiss: { [weak self] in self?.dismissResult() },
        revealDestination: { [weak self] in
          self?.recording.revealDestination()
          self?.controlsController.close()
        },
        reviewSpeakers: { [weak self] in self?.openReview() },
        askRetranscription: { [weak self] in self?.setChoosingEngine(true) },
        retranscribe: { [weak self] choice in self?.retranscribe(with: choice) },
        leaveRetranscriptionChoice: { [weak self] in self?.setChoosingEngine(false) },
        cancelRetranscription: { [weak self] in self?.recording.session.cancelRetranscription() },
        openSettings: actions.openSettings,
        openPrivacy: { [recording] in recording?.openPrivacy($0) }
      ),
      microphone: microphone, meetingAudio: meetingAudio)

    iconController = FloatingIconController(
      store: AppPreferences.shared.placementStore, style: AppPreferences.shared.iconStyle)
    iconController.onClick = actions.toggleControls
    iconController.elapsed = { [weak self] in self?.recordingElapsed }
    iconController.onDragBegan = { [weak self] in self?.controlsController.close() }
    iconController.onScreensChanged = { [weak self] in
      guard let self else { return }
      controlsController.reanchor(to: iconController.iconFrame)
    }
    iconController.show()

    statusItemController = StatusItemController(actions: actions)
    MainMenu.install(actions: actions)

    recording.session.onStateChange = { [weak self] state in self?.sessionDidChange(state) }
    recording.session.onWarningChange = { [meetingAudio] warning in
      meetingAudio?.warning = warning
    }
    recording.session.onOrganizationChange = { [weak self] in self?.organizationDidChange() }
    recording.session.onCleanupChange = { [weak self] in self?.cleanupDidChange() }

    bridge = BridgeController(session: recording.session)
    controlsController.setLink(bridge.link)
    if BridgeController.shouldServe { bridge.start() }
    // No primeiro uso do Timbro instalado, liga **Abrir ao iniciar sessão**; os builds de
    // desenvolvimento não se registram.
    let loginItem = LoginItemSetting.forThisApp()
    loginItem.applyAtLaunch()
    settings = SettingsWindowController(
      preferences: AppPreferences.shared,
      integrations: IntegrationsModel(link: bridge.link, claude: .forThisRun()),
      loginItem: loginItem, parakeetModel: Self.parakeetModel, claudeCode: Self.claudeCode,
      api: AppAPI.access(), cloud: AppCloud.access())
    // O formato escolhido em Configurações › Aparência vale na hora, sem reabrir o app.
    settings.model.onIconStyleApplied = { [weak self] style in
      self?.iconController.apply(style: style)
    }
    trackLevels()
    resumePendingSessionsSoon()
    // Com o Ultra carregado, a pasta do v3 sai quando nenhuma gravação pendente precisa dela
    // (ticket 31).
    let parakeet = Self.parakeetModels
    Task.detached(priority: .utility) { parakeet.removeV3IfUnused() }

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
      ScreenGeometryDebug.install()
      AccessibilityDebug.install(windows: { [weak self] in
        guard let self else { return [] }
        let named: [(String, NSWindow?)] = [
          ("icon", iconController.debugWindow), ("controls", controlsController.debugWindow),
          ("review", reviewWindow?.window), ("settings", settings.window),
        ]
        return named.compactMap { name, window in window.map { (name: name, window: $0) } }
      })
    #endif
  }

  func applicationWillTerminate(_ notification: Notification) {
    // Encerra o `claude` em andamento; a organização e a limpeza no Mac ficam pendentes para a
    // próxima abertura.
    recording?.session.cancelOrganizations()
    recording?.session.cancelCleanups()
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
      openSettings: { [weak self] in self?.openSettings() },
      quit: { NSApp.terminate(nil) }
    )
  }

  /// Abre o painel junto do ícone. Se o menu da barra abriu o painel, o ícone continua sendo a
  /// âncora, porque ele é quem fica na tela.
  private func toggleControls() {
    if !controlsController.isOpen {
      bringNoticeBack()
      // Reaberto, o painel volta ao arquivo salvo, não à escolha do motor.
      if isChoosingEngine { setChoosingEngine(false) }
    }
    controlsController.toggle(anchoredTo: iconController.iconFrame)
  }

  // MARK: Transcrever de novo (ticket 43)

  private func setChoosingEngine(_ value: Bool) {
    isChoosingEngine = value
    refreshScreen(opening: false)
  }

  private func retranscribe(with choice: RetranscriptionChoice) {
    isChoosingEngine = false
    recording.retranscribe(with: choice)
  }

  /// Ao abrir o painel de novo, o aviso que **Nova gravação** deixou para depois volta.
  private func bringNoticeBack() {
    guard showsControlsOverNotice else { return }
    showsControlsOverNotice = false
    refreshScreen(opening: false)
  }

  /// Há quanto tempo a gravação corre, ou correu até a pausa. `nil` fora da gravação.
  private var recordingElapsed: TimeInterval? {
    switch recording.session.state {
    case .recording(let startedAt): Date().timeIntervalSince(startedAt)
    case .paused(let elapsed): elapsed
    default: nil
    }
  }

  /// Abre o painel sozinho, porque a pessoa precisa saber (arquivo salvo, falha, permissão). Ao
  /// contrário de `toggleControls`, não toma o teclado: quem digita em outro app não pode apertar
  /// um botão sem querer.
  private func openControlsForAttention() {
    controlsController.open(anchoredTo: iconController.iconFrame, byPerson: false)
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

  /// Abre a janela de Configurações. O painel fecha, porque o botão de ajustes está nele.
  private func openSettings() {
    controlsController.close()
    settings.show()
  }

  /// O **X** de uma tela de resultado: volta a sessão a `ready` e fecha o painel. Saindo do arquivo
  /// salvo com uma reunião anterior sem organizar, o painel fica e mostra o aviso dela. A falha da
  /// própria reunião da tela, que o painel já mostrava, fica para a próxima vez que ele abrir.
  private func dismissResult() {
    let hadEarlierProblem =
      recording.session.state.kind == "saved" && recording.session.organizationProblem != nil
    recording.dismiss()
    if hadEarlierProblem, recording.session.state == .ready,
      recording.session.organizationProblem != nil
    {
      return
    }
    controlsController.close()
  }

  /// **Nova gravação**, no painel de arquivo salvo: o painel segue aberto, nos controles, mesmo com
  /// um aviso de reunião anterior por ler, que fica para depois da gravação ou da próxima abertura.
  private func newRecording() {
    showsControlsOverNotice = true
    recording.session.prepareNewRecording()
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

  /// **Entendi**, no aviso de sessões apagadas pela retenção ou no de uma organização que falhou.
  private func acknowledgeNotice() {
    if recording.session.retentionNotice != nil {
      recording.acknowledgeRetentionNotice()
    } else {
      recording.session.dismissOrganizationProblem()
    }
    refreshScreen()
    controlsController.close()
  }

  /// **Tentar de novo** na organização pelo Claude que falhou (ticket 24). No painel de arquivo
  /// salvo, ele segue aberto e mostra o andamento. No aviso do painel pronto, fecha, como o
  /// **Entendi**: se falhar de novo, o aviso volta sozinho.
  private func retryOrganization() {
    let isFromNotice = recording.session.state.kind == "ready"
    recording.session.retryOrganization()
    guard isFromNotice else { return }
    if let announcement = StateAnnouncement.organization(.organizing) {
      announcer.announce(announcement)
    }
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
      },
      onRetranscribe: { [weak self] choice, draft in
        guard let self else { return }
        closeReviewWindow()
        showsNextProcessing = true
        recording.retranscribe(with: choice, keeping: draft)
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
    if state.kind != "ready" { showsControlsOverNotice = false }
    if state.kind != "saved" { isChoosingEngine = false }
    let screen = refreshScreen()
    // A revisão tem janela própria: o painel sai da frente.
    if state.kind == "reviewing" { controlsController.close() }
    // O nome da outra pessoa vale para uma gravação só.
    if state.kind == "ready" { VoiceSeparation.shared.otherPersonName = "" }
    iconController.setPose(IconPose(state: state))
    if let announcement = StateAnnouncement(
      state: state, pauseReason: recording.session.pauseReason,
      retranscription: recording.session.retranscription)
    {
      announcer.announce(announcement)
    }
    // Os painéis Gravando e Pausado dizem de quais fontes a gravação vem.
    let isOngoing = state.kind == "recording" || state.kind == "paused"
    meetingAudio.activeApp = isOngoing ? recording.session.sourceApp : nil
    statusItemController.update(state: state)
    // Fim, falha e falta de permissão aparecem sozinhos: a pessoa pode estar em outro app. Também o
    // andamento de uma nova transcrição pedida na janela de revisão, que acabou de fechar.
    let followsReview = showsNextProcessing && state.kind == "processing"
    if followsReview { showsNextProcessing = false }
    if screen.opensItself || followsReview, !controlsController.isOpen {
      openControlsForAttention()
    }
  }

  /// Leva o nível do áudio da sessão ao ícone, a cada mudança (até 30 vezes por segundo). Só
  /// guarda um número: quem redesenha é o glifo, no próprio relógio.
  private func trackLevels() {
    let session = recording.session
    let levels = withObservationTracking {
      session.levels
    } onChange: { [weak self] in
      Task { @MainActor in self?.trackLevels() }
    }
    iconController.setLevel(IconAmplitude.level(of: levels))
  }

  /// Mostra no painel a tela que o estado da sessão pede, e a devolve.
  @discardableResult
  private func refreshScreen(opening: Bool = true) -> PanelScreen {
    let session = recording.session
    // A revisão tem os próprios motores; o painel só os mostra com o arquivo salvo.
    let options = session.state.kind == "saved" ? session.retranscriptionOptions() : []
    if options.isEmpty { isChoosingEngine = false }
    let screen = PanelScreen(
      state: session.state, pauseReason: session.pauseReason,
      savedNote: session.savedNote, recovery: session.recovery,
      retentionNotice: session.retentionNotice, organization: session.organization,
      cleanup: session.cleanup, hasEarlierNotes: session.hasEarlierNotes,
      organizationProblem: showsControlsOverNotice ? nil : session.organizationProblem?.message,
      retranscription: session.retranscription, retranscriptionOptions: options,
      choosingEngine: isChoosingEngine)
    controlsController.show(screen: screen)
    if let title = screen.noticeTitle { announcer.announce(.notice(title: title)) }
    if opening, screen.opensItself, !controlsController.isOpen { openControlsForAttention() }
    return screen
  }

  /// A organização pelo Claude avançou sem a sessão mudar de estado. Só a falha pede atenção; o
  /// resto atualiza o painel sem abri-lo.
  private func organizationDidChange() {
    let session = recording.session
    var failed = session.state.kind == "ready" && session.organizationProblem != nil
    if case .failed = session.organization { failed = true }
    refreshScreen(opening: failed)
    if let announcement = StateAnnouncement.organization(session.organization) {
      announcer.announce(announcement)
    }
  }

  /// A limpeza no Mac avançou sem a sessão mudar de estado. É um aviso discreto: o painel se
  /// atualiza, sem abrir.
  private func cleanupDidChange() {
    refreshScreen(opening: false)
    if let announcement = StateAnnouncement.cleanup(recording.session.cleanup) {
      announcer.announce(announcement)
    }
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
      // Qualquer app aberto como origem, pelo bundle ID: testar a captura real com um tocador
      // próprio quando o Firefox de quem usa a máquina está tocando outra coisa.
      case _ where action.hasPrefix("choose-app:"):
        let bundleID = String(action.dropFirst("choose-app:".count))
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
        meetingAudio.selected = SourceApp(
          bundleID: bundleID, name: running.first?.localizedName ?? bundleID)
      case "stop": recording.stop()
      case "retry": recording.retry()
      case "dismiss": dismissResult()
      // Pausam e retomam a sessão de verdade (ticket 07), que avisa o vínculo: o `collect` da
      // ponte sai por aqui, como no e2e do ticket 11.
      case "pause": recording.pause()
      case "resume": recording.resume()
      // Do ticket 14: sinais do Meet inventados, entregues ao `Link` de verdade durante a gravação.
      case "meet-signals": injectMeetSignals()
      // Do ticket 08: agem como os botões dos painéis de recuperação e de pasta indisponível.
      case "recover": recording.recover()
      case "discard": recording.discard()
      case "acknowledge-notice": acknowledgeNotice()
      // Do ticket 24: age como o **Tentar de novo** do painel.
      case "organize-retry": retryOrganization()
      // Do ticket 26: age como o **Nova gravação** do painel de arquivo salvo.
      case "new-recording": newRecording()
      // Fecha e reabre o painel como o clique no ícone, sem tomar o teclado de quem usa o Mac.
      case "reopen-panel":
        controlsController.close(animated: false)
        bringNoticeBack()
        openControlsForAttention()
      // Do ticket 17: o ícone flutuante como está agora, num PNG, sem gravação de tela.
      case _ where action.hasPrefix("icon-snapshot:"):
        _ = iconController.debugSnapshot(
          to: URL(fileURLWithPath: String(action.dropFirst("icon-snapshot:".count))), scale: 4)
      case _ where action.hasPrefix("export-to:"):
        // **Escolher outro local**, sem o seletor de pastas do macOS.
        recording.export(to: URL(fileURLWithPath: String(action.dropFirst("export-to:".count))))
      // A janela de revisão (ticket 10): cada ação chama o método que a tecla correspondente
      // chama em `ReviewModel`, para percorrer a revisão sem teclado nem acessibilidade.
      case "review": openReview()
      case "review-next": reviewWindow?.model.selectNext()
      case "review-previous": reviewWindow?.model.selectPrevious()
      case "review-confirm": reviewWindow?.model.confirmSelected()
      case "review-play": reviewWindow?.model.togglePlayback()
      // Do ticket 43: **Transcrever de novo…** e a escolha do motor, na revisão aberta ou no
      // painel salvo, pelos mesmos métodos dos botões.
      case "retranscribe-choose":
        if let model = reviewWindow?.model {
          model.askRetranscription()
        } else {
          if !controlsController.isOpen { openControlsForAttention() }
          setChoosingEngine(true)
        }
      case "retranscribe-back":
        if let model = reviewWindow?.model {
          model.cancelRetranscription()
        } else {
          setChoosingEngine(false)
        }
      case "retranscribe-cancel": recording.session.cancelRetranscription()
      case _ where action.hasPrefix("retranscribe:"):
        guard
          let choice = RetranscriptionChoice(
            rawValue: String(action.dropFirst("retranscribe:".count)))
        else {
          Log.ui.error("Motor desconhecido na ação de depuração")
          return
        }
        if let model = reviewWindow?.model {
          model.retranscribe(with: choice)
        } else {
          retranscribe(with: choice)
        }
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

    /// `session meet-signals`: a extensão "vincula" a aba do Meet e manda os sinais de
    /// `DebugMeetScript` pelo `Link`, que os aceita pelas regras do contrato e a `Session` grava no
    /// `sinais.jsonl`. Só com o modo falso e com a sessão gravando.
    private func injectMeetSignals() {
      guard DebugFakes.isEnabled, case .recording(let startedAt) = recording.session.state,
        let sessionID = DebugMeetInjector.recordingSessionID(
          in: DebugFakes.workFolder.appending(path: "Sessoes", directoryHint: .isDirectory))
      else {
        Log.ui.error("meet-signals só vale com --fake-session e a sessão gravando")
        return
      }
      let link = bridge.link
      Task {
        await DebugMeetInjector.run(on: link, startedAt: startedAt, sessionID: sessionID)
      }
    }

    /// Tickets 24 e 21: o andamento, o aviso e o que o Claude e a API falsos receberam.
    private func organizationDebugInfo() -> [String: Any] {
      let session = recording.session
      var status = "off"
      var failure = ""
      switch session.organization {
      case .off: break
      case .organizing: status = "organizing"
      case .organized: status = "organized"
      case .failed(let reason):
        status = "failed"
        failure = reason.logCode
      }
      var info: [String: Any] = [
        "status": status, "failure": failure, "note": session.organization.note ?? "",
        "problem": session.organizationProblem?.message ?? "",
      ]
      if DebugFakes.isEnabled { info["claude"] = DebugClaude.shared?.debugInfo ?? ["mode": "off"] }
      if let api = DebugAPI.shared { info["api"] = api.debugInfo }
      return info
    }

    /// Ticket 42: o andamento da limpeza no Mac e o que o modelo falso recebeu. Sem texto.
    private func cleanupDebugInfo() -> [String: Any] {
      var status = "off"
      var failure = ""
      var percent = 0
      var kept = 0
      switch recording.session.cleanup {
      case .off: break
      case .cleaning(let done):
        status = "cleaning"
        percent = done
      case .cleaned(let rejected):
        status = "cleaned"
        kept = rejected
      case .unchanged: status = "unchanged"
      case .failed(let reason):
        status = "failed"
        failure = reason.logCode
      }
      var info: [String: Any] = [
        "status": status, "failure": failure, "percent": percent, "kept": kept,
        "note": recording.session.cleanup.note ?? "",
      ]
      if DebugFakes.isEnabled { info["fake"] = DebugCleanup.shared.debugInfo }
      return info
    }

    /// Ticket 34: o aviso da nuvem no painel, o que a nuvem falsa recebeu e o que ficou na pasta.
    /// Nunca a chave nem texto.
    private func cloudDebugInfo() -> [String: Any] {
      var info: [String: Any] = [
        "note": recording.session.cloudNote ?? "",
        "enabled": AppPreferences.shared.transcribesInCloud,
        "confirmed": AppPreferences.shared.cloudPrivacyConfirmed,
        "hasKey": AppCloud.vault.hasKey(),
      ]
      if let fake = DebugCloud.shared { info["fake"] = fake.debugInfo }
      return info
    }

    /// Ticket 43: os motores oferecidos, o andamento e o desfecho de **Transcrever de novo**.
    private func retranscriptionDebugInfo() -> [String: Any] {
      let session = recording.session
      var status = "none"
      var engine = ""
      var note = ""
      var failed = false
      switch session.retranscription {
      case .none: break
      case .running(let name): (status, engine) = ("running", name)
      case .interrupted: status = "interrupted"
      case .finished(let text, let didFail): (status, note, failed) = ("finished", text, didFail)
      }
      return [
        "status": status, "engine": engine, "note": note, "failed": failed,
        "choosing": isChoosingEngine,
        "options": session.retranscriptionOptions().map { option in
          [
            "choice": option.choice.rawValue, "name": option.name, "detail": option.detail,
            "label": option.accessibilityLabel,
          ]
        },
      ]
    }

    private func preparationDebugInfo() -> [String: Any] {
      [
        "filter": AppPreferences.shared.audioPrepFilter,
        "silenceCut": AppPreferences.shared.audioPrepSilenceCut,
        "echoCancel": AppPreferences.shared.audioPrepEchoCancel,
        "echoModel": DebugFakes.isEnabled && DebugFakes.hasEchoModel,
        "echoLeak": DebugFakes.isEnabled && DebugFakes.hasEchoLeak,
        "tracks": DebugFakes.preparations.entries,
      ]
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
        "isChoosingEngine": model.isChoosingEngine,
        "retranscriptionChoices": model.retranscriptionOptions.map(\.accessibilityLabel),
        // O **ouvido como** (ticket 37): o rodapé e, por fala trocada, o que a linha mostra.
        "replacementsNote": model.document.replacementsNote ?? "",
        "replacements": model.document.utterances.filter { !$0.replacements.isEmpty }.map {
          "\($0.replacements.summary)"
        },
        "groups": model.groups.map { group in
          [
            "id": group.id.rawValue, "displayName": group.displayName,
            "utterances": group.utteranceCount, "flagged": group.flaggedCount,
            "confirmed": group.isConfirmed, "label": group.accessibilityLabel,
            // Do ticket 14: o texto da sugestão ("Sugestão: …" ou "Alternativa: …") e se
            // Confirmar a aceitaria.
            "suggestion": group.suggestionDescription ?? "",
            "isAlternative": group.suggestion?.isAlternative ?? false,
            "confirmable": group.hasConfirmableSuggestion,
          ] as [String: Any]
        },
      ]
      if let player = clipPlayer as? SilentClipPlayer {
        info["clips"] = player.clips.map { "\($0.start)–\($0.end)" }
      }
      info.merge(controller.window?.debugFieldColors ?? [:]) { $1 }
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
        "frontmostApp": NSWorkspace.shared.frontmostApplication?.localizedName ?? "",
        "screens": [
          "simulated": ScreenGeometry.simulated != nil,
          "visibleFrames": ScreenGeometry.visibleFrames.map { NSStringFromRect($0) },
        ],
        "icon": iconController.debugInfo,
        "announcements": announcer.history.map {
          ["text": $0.text, "priority": $0.priority == .high ? "high" : "normal", "key": $0.key]
        },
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
          "savedVersion": savedVersion(),
          "retranscription": retranscriptionDebugInfo(),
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
          // `session meet-signals` (ticket 14): quantos sinais agendou e quantos já entregou.
          "fakeSignals": [
            "scheduled": DebugMeetInjector.scheduled, "sent": DebugMeetInjector.sent,
          ],
        ],
        "voices": [
          "model": String(describing: VoiceSeparation.shared.modelState),
          "otherPersonName": VoiceSeparation.shared.otherPersonName,
          "note": recording.session.voiceSeparationNote ?? "",
          "savedNote": recording.session.savedNote ?? "",
          "engineNote": recording.session.engineNote ?? "",
          "controlsHeight": controlsController.screen.size.height,
          // As vozes durante a gravação (ticket 33), só com o separador falso.
          "fake": [
            "windowRequests": DebugFakes.voiceModel.windowRequests,
            "wholeTrackRequests": DebugFakes.voiceModel.wholeTrackRequests,
            "savedWindows": DebugFakes.isEnabled ? DebugFakes.savedVoiceWindows : [],
          ] as [String: Any],
        ],
        "settings": settings.debugInfo,
        "organization": organizationDebugInfo(),
        "cleanup": cleanupDebugInfo(),
        "cloud": cloudDebugInfo(),
        // O preparo da cópia que vai ao motor (ticket 40): o ligado e o que o modo falso preparou.
        "preparation": preparationDebugInfo(),
        "fakeWorkFolder": DebugFakes.isEnabled ? DebugFakes.workFolder.path : "",
      ]
    }
  #endif
}
