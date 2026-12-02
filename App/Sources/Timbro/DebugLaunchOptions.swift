#if DEBUG
  import AppKit
  import SwiftUI

  /// Opções de linha de comando só para desenvolvimento e evidências. Não existem no Release.
  ///
  /// - `--open-controls`: abre o painel assim que o app inicia.
  /// - `--render-controls <arquivo.png> [escala]`: desenha o painel fora da tela num PNG e encerra,
  ///   sem precisar da permissão de gravação de tela.
  /// - Notificações distribuídas, sem permissão de acessibilidade (veja `docs/evidencias/01/`):
  ///   `com.kauanbarateli.timbro.debug.click-icon` simula um clique no ícone;
  ///   `...debug.drag-icon` (userInfo `dx`, `dy`) arrasta o ícone;
  ///   `...debug.dump-state` (userInfo `path`) grava o estado das janelas num JSON.
  struct DebugHooks {
    var openControls: Action
    var clickIcon: Action
    var dragIcon: @MainActor (CGFloat, CGFloat) -> Void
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
      if let index = args.firstIndex(of: "--render-controls"), index + 1 < args.count {
        let path = args[index + 1]
        let scale = index + 2 < args.count ? Double(args[index + 2]) ?? 2 : 2
        renderControls(to: path, scale: scale, actions: controlsActions)
        NSApp.terminate(nil)
      }
    }

    private static func renderControls(to path: String, scale: Double, actions: ControlsActions) {
      let presentation = ControlsPresentation()
      presentation.isPresented = true
      let view = ControlsPanelView(presentation: presentation, actions: actions)
        .background(Color(hex: 0xD9D9D9))  // cinza do quadro, para comparar a sombra
      let renderer = ImageRenderer(content: view)
      renderer.scale = scale
      guard
        let image = renderer.cgImage,
        let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
      else {
        Log.ui.error("Não consegui desenhar o painel")
        return
      }
      do {
        try data.write(to: URL(fileURLWithPath: path))
        Log.ui.info("Painel desenhado em arquivo")
      } catch {
        Log.ui.error("Falha ao gravar o PNG: \(error.localizedDescription, privacy: .private)")
      }
    }
  }
#endif
