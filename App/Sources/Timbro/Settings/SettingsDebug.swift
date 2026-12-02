#if DEBUG
  import AppKit
  import SwiftUI
  import TimbroKit

  /// Ganchos de desenvolvimento da janela de Configurações (ticket 18). Não existem no Release.
  ///
  /// - Notificação `com.kauanbarateli.timbro.debug.settings` (userInfo `action` e `value`):
  ///   `open` (value: aparencia, arquivos, integracoes ou instrucoes), `close`,
  ///   `set-destination` (value: caminho, sem o NSOpenPanel), `reset-destination`, `keep-audio`
  ///   (on/off), `language`, `own-name`, `terms`, `timestamps` (on/off), `bridge-install`,
  ///   `bridge-test`, `bridge-remove` e `snapshot` (value: arquivo.png, a janela de verdade).
  ///   Do ticket 17 (Aparência): `preview-style` (value: round, pill, square, orb ou timbro, o
  ///   cartão marcado), `apply-style` (**Usar este formato**), `simulate` (on/off, **Simular
  ///   gravação**) e `freeze-preview` (value: nível de 0 a 1, ou vazio para soltar; fixa um quadro
  ///   da prévia para o PNG sair igual), `miniaturize` e `deminiaturize` (a janela vai ao Dock e
  ///   volta; a prévia para e retoma).
  ///   Do ticket 23 (motor de transcrição): `engine` (value: apple ou parakeet, age como o clique na
  ///   linha; o Parakeet é recusado sem o modelo), `parakeet-install` (**Baixar**),
  ///   `parakeet-refresh` (o que a abertura da janela faz) e `snapshot-tall` (value: arquivo.png, a
  ///   aba inteira numa janela alta, para mostrar também **Licenças**). Com `--fake-session`,
  ///   `timbro-debug.swift session parakeet-model-present|parakeet-model-missing|parakeet-download-fail|
  ///   parakeet-download-ok` mexem no modelo falso.
  /// - `--render-settings <pasta> [escala]`: desenha as quatro abas, com dados de exemplo e uma
  ///   pasta pessoal descartável para a ponte, e encerra.
  extension SettingsWindowController {
    func debugAction(_ action: String, value: String) {
      switch action {
      case "open": show(tab: SettingsTab.named(value))
      case "close": close()
      case "set-destination":
        model.destinationFolder = URL(fileURLWithPath: value, isDirectory: true)
      case "reset-destination": model.restoreDefaultDestination()
      case "keep-audio": model.keepAudio = (value == "on")
      case "language": model.language = value
      case "own-name": model.ownName = value
      case "terms": model.termsText = value
      case "timestamps": model.timestamps = (value == "on")
      case "bridge-install": integrations.install()
      case "bridge-test": Task { await integrations.test() }
      case "bridge-remove": integrations.remove()
      case "preview-style":
        if let style = IconStyle(rawValue: value) { model.previewStyle = style }
      case "apply-style": model.applyPreviewStyle()
      case "simulate": preview.setSimulating(value == "on")
      case "freeze-preview": freezePreview(level: Float(value))
      case "miniaturize": window?.miniaturize(nil)
      case "deminiaturize": window?.deminiaturize(nil)
      case "snapshot": _ = snapshot(to: URL(fileURLWithPath: value), scale: 2)
      case "snapshot-tall": _ = snapshot(to: URL(fileURLWithPath: value), scale: 2, height: 1_150)
      case "engine":
        if let engine = TranscriptionEngine(rawValue: value) { model.chooseEngine(engine) }
      case "parakeet-install": model.parakeetModel.install()
      case "parakeet-refresh": model.parakeetModel.refresh()
      default: Log.ui.error("Ação de Ajustes desconhecida")
      }
    }

    /// Fixa o quadro da prévia num nível (ou solta, com `nil`). Só para os PNGs de evidência.
    func freezePreview(level: Float?) {
      guard let level else {
        preview.source.debugFrozen = nil
        return
      }
      let trail: [Float] = [1, 0.7, 0.9, 0.5, 0.75, 0.35].map { $0 * level }
      preview.source.debugFrozen = AmplitudeSource.Frame(time: 0.6, level: level, trail: trail)
    }

    var debugInfo: [String: Any] {
      let stored = AppPreferences.shared
      let storedInstructions = stored.instructions
      return [
        "isOpen": isOpen,
        "tab": navigation.tab.rawValue,
        "appearance": [
          "iconStyle": model.iconStyle.rawValue,
          "previewStyle": model.previewStyle.rawValue,
          "canApply": model.canApplyPreviewStyle,
          "simulating": preview.isSimulating,
          "previewVisible": preview.isVisible,
          "previewFrames": IconFrameCounter.previews,
        ],
        "model": [
          "destinationFolder": model.destinationFolder?.path ?? "",
          "effectiveDestination": model.effectiveDestination.path,
          "destinationLabel": model.destinationLabel,
          "keepAudio": model.keepAudio,
          "language": model.language,
          "ownName": model.ownName,
          "termsText": model.termsText,
          "timestamps": model.timestamps,
          "languages": model.languages.map(\.identifier),
          "engine": model.engine.rawValue,
          "engineFallsBackToApple": model.engineFallsBackToApple,
          "canChooseParakeet": model.canChoose(.parakeet),
          "parakeetModel": Self.describe(model.parakeetModel.state),
        ],
        // Relido do `UserDefaults`: o que a próxima abertura do app vai encontrar.
        "stored": [
          "destinationFolder": stored.destinationFolder?.path ?? "",
          "keepAudio": stored.keepAudio,
          "iconStyle": stored.iconStyle.rawValue,
          "language": storedInstructions.language,
          "ownName": storedInstructions.ownName,
          "terms": storedInstructions.terms,
          "timestamps": storedInstructions.format.timestamps,
          "engine": storedInstructions.engine.rawValue,
        ],
        "integrations": [
          "status": integrations.status.summary,
          "statusDetail": String(describing: integrations.status),
          "extension": integrations.extensionLine,
          "link": integrations.linkLine,
          "message": integrations.message?.text ?? "",
          "messageIsError": integrations.message?.isError ?? false,
          "isTesting": integrations.isTesting,
          "checks": integrations.checks.map {
            ["name": $0.name, "passed": $0.passed, "detail": $0.detail] as [String: Any]
          },
          "canInstall": integrations.canInstall,
          "canRemove": integrations.canRemove,
        ],
      ]
    }

    static func describe(_ state: ModelInstallation.State) -> String {
      switch state {
      case .missing: "missing"
      case .installing(let progress): "installing:\(String(format: "%.2f", progress))"
      case .failed(let message): "failed:\(message)"
      case .installed: "installed"
      }
    }

    /// A janela de verdade, desenhada como está agora, sem a permissão de gravação de tela. Com
    /// `height`, a mesma janela numa altura maior, fora da tela: mostra o que a rolagem esconde.
    @discardableResult
    func snapshot(to url: URL, scale: Double, height: CGFloat? = nil) -> Bool {
      let tall: NSWindow?
      if let height {
        let window = NSWindow(
          contentRect: NSRect(x: 0, y: 0, width: SettingsStyle.windowSize.width, height: height),
          styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: .darkAqua)
        window.backgroundColor = NSColor(Palette.panel)
        window.isReleasedWhenClosed = false
        let hosting = NSHostingView(
          rootView: SettingsView(
            navigation: navigation, model: model, integrations: integrations, preview: preview,
            chooseFolder: {}))
        hosting.sizingOptions = []
        window.contentView = hosting
        window.setFrame(
          NSRect(x: 0, y: 0, width: SettingsStyle.windowSize.width, height: height), display: false)
        tall = window
      } else {
        tall = nil
      }
      guard let view = (tall ?? makeWindowIfNeeded()).contentView else { return false }
      view.layoutSubtreeIfNeeded()
      let bounds = view.bounds
      guard
        let rep = NSBitmapImageRep(
          bitmapDataPlanes: nil, pixelsWide: Int(bounds.width * scale),
          pixelsHigh: Int(bounds.height * scale), bitsPerSample: 8, samplesPerPixel: 4,
          hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0,
          bitsPerPixel: 0)
      else { return false }
      rep.size = bounds.size
      view.cacheDisplay(in: bounds, to: rep)
      guard let data = rep.representation(using: .png, properties: [:]) else { return false }
      do {
        try data.write(to: url)
        Log.ui.info("Janela de Ajustes desenhada em arquivo")
        return true
      } catch {
        Log.ui.error("Falha ao gravar o PNG: \(error.localizedDescription, privacy: .private)")
        return false
      }
    }
  }

  extension SettingsTab {
    static func named(_ value: String) -> SettingsTab? {
      switch value {
      case "aparencia": .appearance
      case "arquivos": .files
      case "integracoes": .integrations
      case "instrucoes": .instructions
      default: nil
      }
    }
  }

  /// Um interruptor que o instalador falso do `--render-settings` lê de outra thread.
  private nonisolated final class RenderFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var current: Bool
    init(_ value: Bool) { current = value }
    var value: Bool {
      get { lock.withLock { current } }
      set { lock.withLock { current = newValue } }
    }
  }

  /// `--render-settings`: cada aba da janela, desenhada fora da tela.
  @MainActor
  enum DebugSettingsRender {
    static func run(into directory: String, scale: Double, linkedLink: () -> TimbroKit.Link) async {
      let folder = URL(fileURLWithPath: directory, isDirectory: true)
      try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

      let suite =
        "com.kauanbarateli.timbro.render-settings-\(ProcessInfo.processInfo.processIdentifier)"
      defer { UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite) }
      // `/tmp` curto, para os caminhos da ponte caberem na captura como num Mac de verdade.
      let root = URL(
        fileURLWithPath: "/tmp/TimbroSettings-\(ProcessInfo.processInfo.processIdentifier)",
        isDirectory: true)
      defer { try? FileManager.default.removeItem(at: root) }

      func make(
        link: TimbroKit.Link = TimbroKit.Link(), home: String = "home",
        parakeetModel: ModelInstallation = ModelInstallation(
          isInstalled: { false }, installer: { _ in })
      ) -> SettingsWindowController {
        UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite)
        let preferences = Preferences(defaults: UserDefaults(suiteName: suite)!)
        let homeURL = root.appending(path: home, directoryHint: .isDirectory)
        // Um `timbro-bridge` de mentira, num app fora de /Applications: a instalação copia.
        let app = root.appending(path: "\(home)-app/Timbro.app", directoryHint: .isDirectory)
        let bundled = app.appending(path: "Contents/Helpers/timbro-bridge")
        try? FileManager.default.createDirectory(
          at: bundled.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? Data("#!/bin/sh\nexit 0\n".utf8).write(to: bundled)
        chmod(bundled.path(percentEncoded: false), 0o755)
        let installer = BridgeInstaller(
          locations: .init(
            home: homeURL, bundledBridge: bundled, appBundle: app,
            socket: root.appending(path: "ponte.sock")))
        return SettingsWindowController(
          preferences: preferences,
          integrations: IntegrationsModel(link: link, installer: installer),
          parakeetModel: parakeetModel)
      }

      func capture(
        _ name: String, _ tab: SettingsTab, _ controller: SettingsWindowController,
        height: CGFloat? = nil
      ) async {
        controller.navigation.tab = tab
        await controller.model.loadLanguages()
        controller.snapshot(to: folder.appending(path: "\(name).png"), scale: scale, height: height)
        controller.window?.orderOut(nil)
      }

      // Uma captura por formato, em repouso e gravando com um quadro fixo da amplitude simulada.
      for style in IconStyle.allCases {
        let controller = make()
        controller.model.previewStyle = style
        await capture("01-aparencia-\(style.rawValue)", .appearance, controller)
      }
      let simulated = make()
      simulated.model.previewStyle = .orb
      simulated.preview.setSimulating(true)
      simulated.freezePreview(level: 0.85)
      await capture("01b-aparencia-orbe-gravando", .appearance, simulated)
      let applied = make()
      applied.model.previewStyle = .timbro
      applied.model.applyPreviewStyle()
      applied.model.previewStyle = .pill
      await capture("01c-aparencia-timbro-em-uso-pilula-marcada", .appearance, applied)
      await capture("02-arquivos", .files, make())

      let chosen = make()
      chosen.model.destinationFolder = FileManager.default.homeDirectoryForCurrentUser
        .appending(path: "Documents/Projetos/Reuniões", directoryHint: .isDirectory)
      chosen.model.keepAudio = true
      await capture("02b-arquivos-pasta-escolhida", .files, chosen)

      await capture("03-integracoes-sem-ponte", .integrations, make())

      let linked = make(link: linkedLink(), home: "home-instalada")
      linked.integrations.install()
      await capture("03b-integracoes-instalada-e-vinculada", .integrations, linked)

      let broken = make(link: linkedLink(), home: "home-quebrada")
      broken.integrations.install()
      if let path = broken.integrations.installedPath {
        try? FileManager.default.removeItem(atPath: path)
      }
      await broken.integrations.test()
      await capture("03c-integracoes-com-falha", .integrations, broken)

      await capture("04-instrucoes", .instructions, make())

      let filled = make()
      filled.model.ownName = "Kauan"
      filled.model.termsText = "Bernardo Almeida\nTimbro\nAcme Ltda"
      filled.model.timestamps = false
      await capture("04b-instrucoes-preenchidas", .instructions, filled)

      // O motor de transcrição (ticket 23), na janela alta: mostra a escolha e as Licenças.
      let tall: CGFloat = 1_150
      await capture("05-motor-sem-modelo", .instructions, make(), height: tall)

      // Baixando: um instalador que anda até 42% e espera. O progresso chega à janela pelo main actor.
      let downloading = make(
        parakeetModel: ModelInstallation(
          isInstalled: { false },
          installer: { progress in
            progress(0.42)
            try await Task.sleep(for: .seconds(120))
          }))
      let download = downloading.model.parakeetModel.install()
      for _ in 0..<200 where downloading.model.parakeetModel.state != .installing(progress: 0.42) {
        try? await Task.sleep(for: .milliseconds(10))
      }
      await capture("05b-motor-baixando", .instructions, downloading, height: tall)
      download?.cancel()

      struct RenderFailure: Error {}
      let failing = make(
        parakeetModel: ModelInstallation(
          isInstalled: { false }, installer: { _ in throw RenderFailure() }))
      await failing.model.parakeetModel.install()?.value
      await capture("05c-motor-falha-no-download", .instructions, failing, height: tall)

      let installed = make(
        parakeetModel: ModelInstallation(isInstalled: { true }, installer: { _ in }))
      await capture("05d-motor-baixado-apple-em-uso", .instructions, installed, height: tall)

      let parakeetChosen = make(
        parakeetModel: ModelInstallation(isInstalled: { true }, installer: { _ in }))
      parakeetChosen.model.chooseEngine(.parakeet)
      await capture("05e-motor-parakeet-escolhido", .instructions, parakeetChosen, height: tall)

      // O Parakeet foi escolhido e o modelo sumiu do disco.
      let present = RenderFlag(true)
      let vanished = make(
        parakeetModel: ModelInstallation(isInstalled: { present.value }, installer: { _ in }))
      vanished.model.chooseEngine(.parakeet)
      present.value = false
      vanished.model.parakeetModel.refresh()
      await capture("05f-motor-modelo-sumiu", .instructions, vanished, height: tall)
    }
  }
#endif
