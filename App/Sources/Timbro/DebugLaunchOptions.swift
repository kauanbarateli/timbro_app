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
  /// - `--render-controls <arquivo.png> [escala]`: desenha o painel fora da tela num PNG e encerra,
  ///   sem precisar da permissão de gravação de tela.
  /// - Notificações distribuídas, sem permissão de acessibilidade (veja `docs/evidencias/01/`):
  ///   `com.kauanbarateli.timbro.debug.click-icon` simula um clique no ícone;
  ///   `...debug.drag-icon` (userInfo `dx`, `dy`) arrasta o ícone;
  ///   `...debug.session` (userInfo `action`: start, stop, retry ou dismiss) age como o painel;
  ///   `pause` e `resume` exercitam o `collect` da ponte, até a pausa existir (ticket 07);
  ///   `...debug.dump-state` (userInfo `path`) grava o estado das janelas num JSON.
  struct DebugHooks {
    var openControls: Action
    var clickIcon: Action
    var dragIcon: @MainActor (CGFloat, CGFloat) -> Void
    var session: @MainActor (String) -> Void
    var dumpState: @MainActor () -> [String: Any]
  }

  enum DebugLaunchOptions {
    private static let prefix = "com.kauanbarateli.timbro.debug."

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
      if let index = args.firstIndex(of: "--render-controls"), index + 1 < args.count {
        let path = args[index + 1]
        let scale = index + 2 < args.count ? Double(args[index + 2]) ?? 2 : 2
        renderControls(to: path, scale: scale, actions: controlsActions)
        NSApp.terminate(nil)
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
      let screens: [(String, PanelScreen)] = [
        ("01-controles", .controls),
        ("02-gravando", .recording(.fixed(12 * 60 + 48))),
        ("03-preparando", .preparing(step: .transcribing, progress: 0.72)),
        (
          "04-salvo",
          .saved(fileName: "Reunião de 01-12-2026 14h03.md", folder: "Documentos / Reuniões")
        ),
        ("05-permissao", .permission),
        (
          "06-falha",
          .failure(
            title: "Não foi possível transcrever",
            message: "O modelo de fala para pt-BR não está instalado.", canRetry: true)
        ),
      ]
      for (name, screen) in screens {
        render(
          screen: screen, to: folder.appending(path: "\(name).png"), scale: scale, actions: actions)
      }
      // A linha de vínculo do painel de gravação, nos dois estados (ticket 11).
      let recordingScreen = PanelScreen.recording(.fixed(12 * 60 + 48))
      render(
        screen: recordingScreen, to: folder.appending(path: "02b-gravando-vinculado.png"),
        scale: scale, actions: actions, link: linkedLink())
      render(
        screen: recordingScreen, to: folder.appending(path: "02c-gravando-sem-extensao.png"),
        scale: scale, actions: actions, link: TimbroKit.Link())
      let model = FloatingIconModel()
      model.isRecording = true
      write(
        FloatingIconView(model: model).background(Color(hex: 0xD9D9D9)),
        to: folder.appending(path: "07-icone-gravando.png"), scale: scale)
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
      link: TimbroKit.Link? = nil
    ) {
      let presentation = ControlsPresentation()
      presentation.isPresented = true
      presentation.screen = screen
      presentation.link = link
      let view = ControlsPanelView(
        presentation: presentation, actions: actions, microphone: MicrophoneChoice()
      )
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
