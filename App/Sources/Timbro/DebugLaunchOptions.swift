#if DEBUG
  import AppKit
  import SwiftUI
  import TimbroKit

  /// Opções de linha de comando só para desenvolvimento e evidências. Não existem no Release.
  ///
  /// - `--open-controls`: abre o painel assim que o app inicia.
  /// - `--fake-session`: microfone, permissão, transcrição e pastas falsos (`DebugFakes`), para
  ///   exercitar o fluxo todo sem permissões do macOS.
  /// - `--render-states <pasta> [escala]`: desenha cada tela do painel e o ícone em gravação em
  ///   PNGs fora da tela e encerra.
  /// - `--render-icons <pasta> [escala]`: desenha os cinco formatos do ícone em cada pose, com e sem
  ///   Reduzir Movimento, e uma folha de contato da amplitude simulada por formato (ticket 17), e a
  ///   reunião barulhenta de mentira nos cinco formatos, com os números ao lado (ticket 27).
  /// - `--render-review <pasta>`: desenha a janela **Revisar falantes** com uma reunião inventada,
  ///   em PNGs, e encerra (ticket 10). `07-alternativa` é o grupo com uma alternativa (ticket 14)
  ///   e `09-trocas-dos-termos`, o de uma fala com o **ouvido como** (ticket 37).
  ///   Com `--review-session <pasta da sessão>`, desenha também cada grupo do `documento.json` dessa
  ///   pasta, com os participantes do `sinais.jsonl`: a revisão do que o fluxo falso gravou.
  /// - `--render-settings <pasta> [escala]`: desenha cada seção da janela de Configurações
  ///   (tickets 18 e 35) em PNGs fora da tela, em claro e escuro, e encerra.
  /// - `--preferences-suite <nome>`: guarda as preferências num `UserDefaults(suiteName:)`, para o
  ///   teste não tocar nas de verdade e para reabrir o app encontrando o que ficou.
  /// - `--render-controls <arquivo.png> [escala]`: desenha o painel fora da tela num PNG e encerra,
  ///   sem precisar da permissão de gravação de tela.
  /// - Notificações distribuídas, sem permissão de acessibilidade (veja `docs/evidencias/01/`):
  ///   `com.kauanbarateli.timbro.debug.click-icon` simula um clique no ícone;
  ///   `...debug.drag-icon` (userInfo `dx`, `dy`) arrasta o ícone;
  ///   `...debug.session` (userInfo `action`: start, stop, retry, dismiss, start-mic-only,
  ///   choose-firefox, choose-app:<bundle ID>, deny-system-audio, grant-system-audio,
  ///   remote-silent, remote-drop ou remote-sound) age como o painel e muda o cenário falso;
  ///   `pause` e `resume` pausam e retomam a sessão (e o `collect` da ponte);
  ///   `mic-drop`, `mic-sound`, `sleep`, `disk-full` e `disk-ok` mudam o cenário falso da pausa,
  ///   da queda do microfone, do repouso do Mac e do disco (ticket 07);
  ///   `meet-signals` entrega ao `Link` de verdade os sinais de uma reunião do Meet inventada, com a
  ///   sessão gravando (ticket 14, `DebugMeetScript.swift`);
  ///   `recover` e `discard` agem como os botões do painel **Gravação interrompida**,
  ///   `export-to:<pasta>` como **Escolher outro local**, `acknowledge-notice` como **Entendi**, e
  ///   `destination-gone` e `destination-back` tiram e devolvem a pasta de destino (ticket 08);
  ///   `TIMBRO_FAKE_FOLDER=/pasta` (variável de ambiente) fixa a pasta do modo falso entre
  ///   execuções, e `TIMBRO_FAKE_KEEP_AUDIO=1` liga **Manter áudio**;
  ///   `review`, `review-next`, `review-previous`, `review-confirm`, `review-name:<nome>`,
  ///   `review-select:<id>`, `review-move-first:<id>`, `review-play`, `review-save`,
  ///   `review-leave`, `review-leave-confirm` e `review-leave-cancel` percorrem a janela de revisão
  ///   (ticket 10);
  ///   `...debug.settings` (userInfo `action`, `value`) age na janela de Configurações, veja
  ///   `SettingsDebug.swift`;
  ///   `...debug.dump-state` (userInfo `path`) grava o estado das janelas num JSON.
  struct DebugHooks {
    var openControls: Action
    var clickIcon: Action
    var dragIcon: @MainActor (CGFloat, CGFloat) -> Void
    var session: @MainActor (String) -> Void
    var settings: @MainActor (String, String) -> Void
    var dumpState: @MainActor () -> [String: Any]
  }

  enum DebugLaunchOptions {
    private static let prefix = "com.kauanbarateli.timbro.debug."

    /// Verdadeiro nas execuções que só desenham telas e encerram: elas não retomam sessões do disco.
    static var isRenderOnly: Bool {
      let args = CommandLine.arguments
      return ["--render-states", "--render-controls", "--render-icons"].contains(
        where: args.contains)
    }

    static func apply(hooks: DebugHooks, controlsActions: ControlsActions) {
      let center = DistributedNotificationCenter.default()
      center.addObserver(forName: .init(prefix + "click-icon"), object: nil, queue: .main) { _ in
        MainActor.assumeIsolated { hooks.clickIcon() }
      }
      center.addObserver(forName: .init(prefix + "drag-icon"), object: nil, queue: .main) { note in
        let dx = (note.userInfo?["dx"] as? Double) ?? 0
        let dy = (note.userInfo?["dy"] as? Double) ?? 0
        MainActor.assumeIsolated { hooks.dragIcon(dx, dy) }
      }
      center.addObserver(forName: .init(prefix + "session"), object: nil, queue: .main) { note in
        guard let action = note.userInfo?["action"] as? String else { return }
        MainActor.assumeIsolated { hooks.session(action) }
      }
      center.addObserver(forName: .init(prefix + "settings"), object: nil, queue: .main) { note in
        guard let action = note.userInfo?["action"] as? String else { return }
        let value = (note.userInfo?["value"] as? String) ?? ""
        MainActor.assumeIsolated { hooks.settings(action, value) }
      }
      center.addObserver(forName: .init(prefix + "dump-state"), object: nil, queue: .main) { note in
        guard let path = note.userInfo?["path"] as? String else { return }
        MainActor.assumeIsolated {
          let state = hooks.dumpState()
          if let data = try? JSONSerialization.data(
            withJSONObject: state, options: [.prettyPrinted, .sortedKeys])
          {
            try? data.write(to: URL(fileURLWithPath: path))
          }
        }
      }
      let openControls = hooks.openControls

      let args = CommandLine.arguments
      if args.contains("--open-controls") {
        // Dá um instante para o ícone ocupar a posição final antes de ancorar o painel nele.
        Task {
          try? await Task.sleep(for: .milliseconds(300))
          openControls()
        }
      }
      if let index = args.firstIndex(of: "--render-states"), index + 1 < args.count {
        let scale = index + 2 < args.count ? Double(args[index + 2]) ?? 2 : 2
        renderStates(into: args[index + 1], scale: scale)
        NSApp.terminate(nil)
      }
      if let index = args.firstIndex(of: "--render-icons"), index + 1 < args.count {
        let scale = index + 2 < args.count ? Double(args[index + 2]) ?? 2 : 2
        IconDebugRender.run(into: args[index + 1], scale: scale)
        NSApp.terminate(nil)
      }
      if let index = args.firstIndex(of: "--render-review"), index + 1 < args.count {
        let session = args.firstIndex(of: "--review-session").flatMap {
          $0 + 1 < args.count ? args[$0 + 1] : nil
        }
        renderReview(into: args[index + 1], sessionFolder: session)
        NSApp.terminate(nil)
      }
      if let index = args.firstIndex(of: "--render-settings"), index + 1 < args.count {
        let scale = index + 2 < args.count ? Double(args[index + 2]) ?? 2 : 2
        let directory = args[index + 1]
        Task { @MainActor in
          await DebugSettingsRender.run(into: directory, scale: scale, linkedLink: linkedLink)
          NSApp.terminate(nil)
        }
      }
      if let index = args.firstIndex(of: "--render-controls"), index + 1 < args.count {
        let path = args[index + 1]
        let scale = index + 2 < args.count ? Double(args[index + 2]) ?? 2 : 2
        renderControls(to: path, scale: scale, actions: controlsActions)
        NSApp.terminate(nil)
      }
    }

    /// A janela **Revisar falantes** com uma reunião inventada (`ReviewFixture`), em PNGs. O
    /// próprio AppKit desenha o conteúdo da janela, com o `Menu`, o campo de nome e o foco de
    /// verdade, sem mostrar nada e sem a permissão de gravação de tela.
    private static func renderReview(into directory: String, sessionFolder: String?) {
      let folder = URL(fileURLWithPath: directory, isDirectory: true)
      try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
      func capture(
        _ name: String, context: ReviewContext = ReviewFixture.context(),
        prepare: (ReviewModel) -> Void = { _ in }
      ) {
        let model = ReviewModel(
          context: context, player: SilentClipPlayer(), onSave: { _ in }, onLeave: {})
        prepare(model)
        let controller = ReviewWindowController(model: model)
        guard let data = controller.debugSnapshotPNG() else {
          Log.ui.error("Não consegui desenhar a janela de revisão")
          return
        }
        try? data.write(to: folder.appending(path: "\(name).png"))
      }
      capture("01-grupo-com-sugestao") { $0.select("voz-2") }
      capture("02-falas-para-conferir") { $0.select("voz-3") }
      capture("03-digitando-um-nome") {
        $0.select("voz-1")
        $0.nameDraft = "Ca"
      }
      capture("04-sem-a-faixa-de-audio", context: ReviewFixture.context(withTrack: false)) {
        $0.select("voz-3")
      }
      capture("05-depois-de-confirmar") {
        $0.select("voz-2")
        $0.confirmSelected()
      }
      capture("06-tocando-o-trecho") {
        $0.select("voz-3")
        $0.togglePlayback()
      }
      // Do ticket 43: a escolha do motor por cima da revisão.
      capture("08-transcrever-de-novo") { $0.askRetranscription() }
      capture("07-alternativa", context: ReviewFixture.context(withAlternative: true)) {
        $0.select("voz-1")
      }
      capture("09-trocas-dos-termos", context: ReviewFixture.context(withReplacements: true)) {
        $0.select("voz-2")
      }
      if let sessionFolder { renderSessionReview(sessionFolder: sessionFolder, capture: capture) }
    }

    /// A revisão do que uma sessão do modo falso gravou: o `documento.json` e os participantes do
    /// `sinais.jsonl` da pasta, um PNG por grupo de voz.
    private static func renderSessionReview(
      sessionFolder: String,
      capture: (String, ReviewContext, (ReviewModel) -> Void) -> Void
    ) {
      let folder = URL(fileURLWithPath: sessionFolder, isDirectory: true)
      // Como a `Session` lê o `documento.json`: datas em ISO 8601.
      let decoder = JSONDecoder()
      decoder.dateDecodingStrategy = .iso8601
      guard let data = try? Data(contentsOf: folder.appending(path: "documento.json")),
        let document = try? decoder.decode(SessionDocument.self, from: data)
      else {
        Log.ui.error("Não consegui ler o documento da sessão")
        return
      }
      let context = ReviewContext.load(
        document: document, remoteTrack: nil,
        signalLog: folder.appending(path: SignalLog.fileName))
      for group in Review.groups(in: document) {
        capture("sessao-grupo-\(group.number)", context) { $0.select(group.id) }
      }
    }

    private static func renderControls(to path: String, scale: Double, actions: ControlsActions) {
      render(screen: .controls, to: URL(fileURLWithPath: path), scale: scale, actions: actions)
    }

    /// Cada tela do painel e o ícone em gravação, como a janela os mostra, sobre o cinza das
    /// pranchas. Serve para comparar com os quadros medindo pixels.
    private static func renderStates(into directory: String, scale: Double) {
      let folder = URL(fileURLWithPath: directory, isDirectory: true)
      try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
      let actions = ControlsActions()
      let firefox = DebugFakes.sourceApp
      let none = MeetingAudioChoice(selected: nil)
      let chosen = MeetingAudioChoice(selected: firefox)
      let bothActive = MeetingAudioChoice(selected: firefox, activeApp: firefox)
      let silent = MeetingAudioChoice(
        selected: firefox, activeApp: firefox,
        warning: .meetingAudioSilent(appName: firefox.name))
      let recordingNow = PanelScreen.recording(.fixed(12 * 60 + 48))
      let micStalled = MeetingAudioChoice(
        selected: firefox, activeApp: firefox, warning: .microphoneStalled)
      let meetingStalled = MeetingAudioChoice(
        selected: firefox, activeApp: firefox,
        warning: .meetingAudioStalled(appName: firefox.name))
      let micSwitched = MeetingAudioChoice(
        selected: firefox, activeApp: firefox,
        warning: .microphoneSwitched(deviceName: "MacBook Pro Microphone"))
      let screens: [(String, PanelScreen, MeetingAudioChoice)] =
        [
          ("01-controles", .controls, none),
          ("02-controles-com-origem", .controls, chosen),
          ("03-gravando-so-microfone", recordingNow, none),
          ("04-gravando-duas-fontes", recordingNow, bothActive),
          ("05-gravando-reuniao-muda", recordingNow, silent),
          ("05b-gravando-microfone-sem-sinal", recordingNow, micStalled),
          ("05c-gravando-reuniao-sem-sinal", recordingNow, meetingStalled),
          ("05d-gravando-microfone-trocado", recordingNow, micSwitched),
          ("05e-pausado-so-microfone", .paused(elapsed: 12 * 60 + 48, reason: .user), none),
          ("05f-pausado-duas-fontes", .paused(elapsed: 12 * 60 + 48, reason: .user), bothActive),
          ("05g-pausado-repouso", .paused(elapsed: 12 * 60 + 48, reason: .systemSleep), bothActive),
          ("06-preparando", .preparing(step: .transcribing, progress: 0.72), none),
          (
            "07-salvo",
            .saved(fileName: "Reunião de 01-12-2026 14h03.md", folder: "Documentos / Reuniões"),
            none
          ),
          (
            "07b-salvo-com-revisao",
            .saved(
              fileName: "Reunião de 01-12-2026 14h03.md", folder: "Documentos / Reuniões",
              canReview: true),
            none
          ),
          ("08-permissao-microfone", .permission(missing: [.microphone]), none),
          ("09-permissao-audio-do-sistema", .permission(missing: [.systemAudio]), none),
          (
            "10-permissao-microfone-e-audio", .permission(missing: [.microphone, .systemAudio]),
            none
          ),
          ("11-permissao-gravacao-de-tela", .permission(missing: [.screenRecording]), none),
          (
            "12-falha",
            .failure(
              title: "Não foi possível gravar",
              message: "Não foi possível capturar o áudio do Firefox. Criar o tap de áudio falhou.",
              canRetry: false), none
          ),
        ] + recoveryScreens(none: none) + organizationScreens(none: none) + cloudScreens(none: none)
        + cleanupScreens(none: none) + retranscriptionScreens(none: none)
      for (name, screen, meetingAudio) in screens {
        render(
          screen: screen, to: folder.appending(path: "\(name).png"), scale: scale,
          actions: actions, meetingAudio: meetingAudio)
      }
      renderVoiceStates(into: folder, scale: scale, actions: actions, meetingAudio: chosen)
      // A linha de vínculo do painel de gravação, nos dois estados (ticket 11).
      let recordingScreen = PanelScreen.recording(.fixed(12 * 60 + 48))
      render(
        screen: recordingScreen, to: folder.appending(path: "02b-gravando-vinculado.png"),
        scale: scale, actions: actions, link: linkedLink())
      render(
        screen: recordingScreen, to: folder.appending(path: "02c-gravando-sem-extensao.png"),
        scale: scale, actions: actions, link: TimbroKit.Link())
      write(
        IconComposite(style: .round, pose: .recording) {
          StaticGlyph(
            style: .round, input: IconDebugRender.input(for: .recording, reduceMotion: false))
        }
        .padding(Metrics.Icon.shadowInset)
        .background(Color(hex: 0xD9D9D9)),
        to: folder.appending(path: "13-icone-gravando.png"), scale: scale)
    }

    /// As telas do ticket 08: gravação interrompida, pasta indisponível (por volume removido e por
    /// falta de permissão) e o aviso das sessões apagadas. O texto vem das mesmas funções que o
    /// app usa.
    private static func recoveryScreens(none: MeetingAudioChoice) -> [(
      String, PanelScreen, MeetingAudioChoice
    )] {
      let saoPaulo = TimeZone(identifier: "America/Sao_Paulo")!
      let summary = RecoverySummary(
        sessionID: UUID(), startedAt: Date(timeIntervalSince1970: 1_796_144_602),
        recordedDuration: 12 * 60 + 40, sourceName: DebugFakes.sourceApp.name)
      let folder = URL.documentsDirectory.appending(path: "Reuniões").path
      return [
        ("20-interrompida", .interrupted(message: summary.message(timeZone: saoPaulo)), none),
        (
          "21-pasta-indisponivel",
          .exportPending(
            message: PanelScreen.exportPendingMessage(.folderUnavailable(path: folder))), none
        ),
        (
          "21b-pasta-sem-permissao",
          .exportPending(message: PanelScreen.exportPendingMessage(.writeFailed(path: folder))),
          none
        ),
        (
          "22-aviso-retencao",
          .notice(
            title: "Gravações antigas apagadas", message: RetentionNotice.message(removed: 2)),
          none
        ),
      ]
    }

    /// As telas da organização pelo Claude (ticket 24): o arquivo salvo organizando e com a falha,
    /// o caso mais alto (falha, revisão e vozes não separadas) e o aviso do painel pronto.
    private static func organizationScreens(none: MeetingAudioChoice) -> [(
      String, PanelScreen, MeetingAudioChoice
    )] {
      let file = "Reunião de 01-12-2026 14h03.md"
      let folder = "Documentos / Reuniões"
      let failed = OrganizationStatus.failed(.planLimit).note ?? ""
      let voices = "As vozes não foram separadas: o modelo ainda não foi baixado."
      return [
        (
          "23-salvo-organizando",
          .saved(
            fileName: file, folder: folder, note: OrganizationStatus.organizing.note,
            offersNewRecording: true), none
        ),
        (
          "23b-salvo-organizacao-falhou",
          .saved(
            fileName: file, folder: folder, note: failed, canRetryOrganization: true,
            offersNewRecording: true), none
        ),
        (
          "23c-salvo-falha-revisao-e-vozes",
          .saved(
            fileName: file, folder: folder, note: "\(failed)\n\(voices)", canReview: true,
            canRetryOrganization: true, offersNewRecording: true), none
        ),
        (
          "24-aviso-organizacao",
          .organizationFailed(
            message: "Não organizei “Planejamento trimestral do time de produto”: "
              + "\(OrganizationFailure.planLimit.reason). A transcrição está salva."), none
        ),
        // O modo API (ticket 21), com o motivo mais comprido dele.
        (
          "24b-aviso-organizacao-api",
          .organizationFailed(
            message: "Não organizei “Planejamento trimestral do time de produto”: "
              + "\(OrganizationFailure.api(.forbidden).reason). A transcrição está salva."), none
        ),
        (
          "23d-salvo-organizacao-api-falhou",
          .saved(
            fileName: file, folder: folder,
            note: OrganizationStatus.failed(.api(.missingKey)).note, canRetryOrganization: true,
            offersNewRecording: true),
          none
        ),
        // O caso mais alto com **Nova gravação** (ticket 26): a falha desta e notícias das
        // anteriores.
        (
          "23e-salvo-com-anteriores",
          .saved(
            fileName: file, folder: folder,
            note: "\(failed)\nA reunião anterior foi organizada.\n"
              + "2 reuniões anteriores não foram organizadas.\n\(voices)", canReview: true,
            canRetryOrganization: true, offersNewRecording: true), none
        ),
      ]
    }

    /// As telas da transcrição na nuvem (ticket 34): a etapa do envio e o arquivo salvo quando a
    /// nuvem não respondeu, sozinho e no caso mais alto.
    private static func cloudScreens(none: MeetingAudioChoice) -> [(
      String, PanelScreen, MeetingAudioChoice
    )] {
      let file = "Reunião de 01-12-2026 14h03.md"
      let folder = "Documentos / Reuniões"
      let cloud = "A nuvem não respondeu; a transcrição saiu do motor local. "
      let voices = "As vozes não foram separadas: o modelo ainda não foi baixado."
      let failed = OrganizationStatus.failed(.planLimit).note ?? ""
      return [
        ("25-preparando-na-nuvem", .preparing(step: .transcribingInCloud, progress: 0.5), none),
        (
          "25b-salvo-nuvem-nao-respondeu",
          .saved(
            fileName: file, folder: folder, note: cloud + CloudError.unauthorized.message), none
        ),
        (
          "25c-salvo-nuvem-falha-e-vozes",
          .saved(
            fileName: file, folder: folder,
            note: "\(failed)\n\(cloud + CloudError.insufficientFunds.message)\n\(voices)",
            canReview: true, canRetryOrganization: true, offersNewRecording: true), none
        ),
      ]
    }

    /// As telas da limpeza no Mac (ticket 42): o arquivo salvo limpando, limpo, sem mudança e sem o
    /// modelo, este junto com a revisão e as vozes não separadas.
    private static func cleanupScreens(none: MeetingAudioChoice) -> [(
      String, PanelScreen, MeetingAudioChoice
    )] {
      let file = "Reunião de 01-12-2026 14h03.md"
      let folder = "Documentos / Reuniões"
      let voices = "As vozes não foram separadas: o modelo ainda não foi baixado."
      let off = CleanupStatus.failed(.unavailable(.intelligenceOff)).note ?? ""
      return [
        (
          "26-salvo-limpando",
          .saved(
            fileName: file, folder: folder, note: CleanupStatus.cleaning(percent: 40).note,
            offersNewRecording: true), none
        ),
        (
          "26b-salvo-limpa",
          .saved(
            fileName: file, folder: folder, note: CleanupStatus.cleaned(kept: 3).note,
            offersNewRecording: true), none
        ),
        (
          "26c-salvo-limpeza-sem-mudanca",
          .saved(
            fileName: file, folder: folder, note: CleanupStatus.unchanged.note,
            offersNewRecording: true), none
        ),
        (
          "26d-salvo-nao-limpou-e-vozes",
          .saved(
            fileName: file, folder: folder, note: "\(off)\n\(voices)", canReview: true,
            offersNewRecording: true), none
        ),
      ]
    }

    /// As telas de **Transcrever de novo** (ticket 43): a ação no arquivo salvo, a escolha do
    /// motor, o andamento com **Cancelar**, a queda no meio e o desfecho.
    private static func retranscriptionScreens(none: MeetingAudioChoice) -> [(
      String, PanelScreen, MeetingAudioChoice
    )] {
      let file = "Reunião de 01-12-2026 14h03.md"
      let folder = "Documentos / Reuniões"
      let summary = RecoverySummary(
        sessionID: UUID(), startedAt: Date(timeIntervalSince1970: 1_796_144_602),
        recordedDuration: 12 * 60 + 40, sourceName: DebugFakes.sourceApp.name,
        retranscription: "Parakeet Ultra")
      let done = "Transcrito de novo com o Parakeet Ultra."
      let refused =
        "Não transcrevi de novo na nuvem: \(CloudError.insufficientFunds.message) "
        + "A anterior continua salva."
      let organizing = OrganizationStatus.organizing.note ?? ""
      let saoPaulo = TimeZone(identifier: "America/Sao_Paulo")!
      return [
        (
          "27-salvo-com-transcrever-de-novo",
          .saved(fileName: file, folder: folder, canReview: true, offersRetranscription: true), none
        ),
        ("27b-escolha-do-motor", .retranscriptionChoice(options: ReviewFixture.engines), none),
        (
          "27c-escolha-so-apple",
          .retranscriptionChoice(options: Array(ReviewFixture.engines.prefix(1))), none
        ),
        (
          "27d-transcrevendo-de-novo",
          .preparing(step: .transcribing, progress: 0.4, retranscribingWith: "Parakeet Ultra"), none
        ),
        (
          "27e-transcrevendo-de-novo-na-nuvem",
          .preparing(
            step: .transcribingInCloud, progress: 0.6, retranscribingWith: "Nuvem (AssemblyAI)"),
          none
        ),
        (
          "27f-salvando-a-nova-versao",
          .preparing(step: .writingMarkdown, progress: 0, retranscribingWith: "Parakeet Ultra"),
          none
        ),
        (
          "27g-transcricao-interrompida",
          .retranscriptionInterrupted(message: summary.message(timeZone: saoPaulo)), none
        ),
        (
          "27h-salvo-transcrito-de-novo",
          .saved(
            fileName: file, folder: folder, note: "\(organizing)\n\(done)", canReview: true,
            offersNewRecording: true, offersRetranscription: true), none
        ),
        (
          "27i-salvo-nao-transcreveu",
          .saved(fileName: file, folder: folder, note: refused, offersRetranscription: true), none
        ),
      ]
    }

    /// As telas da separação de vozes (ticket 09): o campo do nome da outra pessoa, a linha do
    /// modelo nos quatro estados, a etapa de separar vozes e a nota do arquivo salvo.
    private static func renderVoiceStates(
      into folder: URL, scale: Double, actions: ControlsActions, meetingAudio: MeetingAudioChoice
    ) {
      let empty = VoiceSeparation.standIn(isInstalled: { true }, installer: { _ in })
      let named = VoiceSeparation.standIn(isInstalled: { true }, installer: { _ in })
      named.otherPersonName = "Bernardo"
      let states: [(String, PanelScreen, VoiceSeparation)] = [
        (
          "14-controles-nome-e-modelo",
          .controlsExtended(ControlsExtras(showsName: true, model: .missing)), empty
        ),
        (
          "15-controles-baixando-modelo",
          .controlsExtended(ControlsExtras(showsName: true, model: .installing(0.42))), empty
        ),
        (
          "16-controles-falha-no-download",
          .controlsExtended(ControlsExtras(showsName: true, model: .failed("sem conexão"))), empty
        ),
        (
          "17-controles-com-nome",
          .controlsExtended(ControlsExtras(showsName: true, model: nil)), named
        ),
        ("18-preparando-separando-vozes", .preparing(step: .separatingVoices, progress: 0), empty),
        (
          "19-salvo-vozes-nao-separadas",
          .saved(
            fileName: "Reunião de 01-12-2026 14h03.md", folder: "Documentos / Reuniões",
            note: "As vozes não foram separadas: o modelo ainda não foi baixado."), empty
        ),
      ]
      for (name, screen, voices) in states {
        render(
          screen: screen, to: folder.appending(path: "\(name).png"), scale: scale,
          actions: actions, meetingAudio: meetingAudio, voices: voices)
      }
    }

    /// Um Vínculo de verdade, vinculado pelas mesmas mensagens que a extensão manda.
    private static func linkedLink() -> TimbroKit.Link {
      let link = TimbroKit.Link()
      link.sessionDidChange(to: .recording(startedAt: Date()), sessionID: UUID())
      link.receive(
        Data(#"{"v":1,"type":"hello","browser":"firefox","extensionVersion":"0.1.0"}"#.utf8),
        from: 1)
      link.receive(
        Data(
          #"{"v":1,"type":"link.request","linkId":"6f1d2c3a-8b4e-4f5a-9c7d-0e1f2a3b4c5d","tabId":1,"meetingCode":"abc-defg-hij","observedAt":1}"#
            .utf8), from: 1)
      return link
    }

    private static func render(
      screen: PanelScreen, to url: URL, scale: Double, actions: ControlsActions,
      meetingAudio: MeetingAudioChoice = MeetingAudioChoice(selected: nil),
      link: TimbroKit.Link? = nil,
      voices: VoiceSeparation = VoiceSeparation.standIn(isInstalled: { true }, installer: { _ in })
    ) {
      let presentation = ControlsPresentation()
      presentation.isPresented = true
      presentation.screen = screen
      presentation.link = link
      let view = ControlsPanelView(
        presentation: presentation, actions: actions, microphone: MicrophoneChoice()
      )
      .environment(meetingAudio)
      .environment(voices)
      .environment(\.isOffscreenRender, true)
      .background(Color(hex: 0xD9D9D9))  // cinza do quadro, para comparar a sombra
      write(view, to: url, scale: scale)
    }

    private static func write(_ view: some View, to url: URL, scale: Double) {
      let renderer = ImageRenderer(content: view)
      renderer.scale = scale
      guard
        let image = renderer.cgImage,
        let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
      else {
        Log.ui.error("Não consegui desenhar a tela")
        return
      }
      do {
        try data.write(to: url)
        Log.ui.info("Tela desenhada em arquivo")
      } catch {
        Log.ui.error("Falha ao gravar o PNG: \(error.localizedDescription, privacy: .private)")
      }
    }
  }
#endif
