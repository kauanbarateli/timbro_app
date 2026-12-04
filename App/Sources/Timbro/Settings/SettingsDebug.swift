#if DEBUG
  import AppKit
  import SwiftUI
  import TimbroKit

  /// Ganchos de desenvolvimento da janela de Configurações (ticket 18). Não existem no Release.
  ///
  /// - Notificação `com.kauanbarateli.timbro.debug.settings` (userInfo `action` e `value`):
  ///   `open` (value: geral, aparencia, arquivos, integracoes ou instrucoes), `close`,
  ///   `set-destination` (value: caminho, sem o NSOpenPanel), `reset-destination`, `keep-audio`
  ///   (on/off), `language`, `own-name`, `terms`, `timestamps` (on/off), `bridge-install`,
  ///   `bridge-test`, `bridge-remove` e `snapshot` (value: arquivo.png, a janela de verdade).
  ///   Do ticket 17 (Aparência): `preview-style` (value: round, pill, square, orb ou timbro, o
  ///   cartão marcado), `apply-style` (**Usar este formato**), `simulate` (on/off, **Simular
  ///   gravação**) e `freeze-preview` (value: nível de 0 a 1, ou vazio para soltar; fixa um quadro
  ///   da prévia para o PNG sair igual), `miniaturize` e `deminiaturize` (a janela vai ao Dock e
  ///   volta; a prévia para e retoma).
  ///   Do ticket 22 (conector para o Claude): `claude-refresh` (o que a janela faz ao aparecer),
  ///   `claude-desktop-install`, `claude-code-install` e `claude-remove`. Só agem com a pasta
  ///   pessoal descartável do modo falso (`DebugClaudeConnector`): nunca na configuração de verdade.
  ///   Do ticket 24 (Organizar com o Claude): `organize` (on/off, o interruptor) e `organize-refresh`
  ///   (relê o estado do Claude Code, como a abertura da janela).
  ///   Do ticket 21 (modo API): `organize-provider` (value: claude-code ou api, a escolha de quem
  ///   organiza), `api-key` (value: uma chave **de teste**, como **Salvar**) e `api-key-remove`,
  ///   `api-model` e `api-url` (value: o texto do campo) e `api-test` (**Testar conexão**). Os de
  ///   chave só agem com o cofre em memória, e o teste, só com a API falsa: nunca no Keychain nem
  ///   na rede de quem usa o Mac. `snapshot` e `snapshot-tall` desenham a janela como está.
  ///   Do ticket 23 (motor de transcrição): `engine` (value: apple ou parakeet, age como o clique na
  ///   linha; o Parakeet é recusado sem o modelo), `parakeet-install` (**Baixar**),
  ///   `parakeet-refresh` (o que a abertura da janela faz) e `snapshot-tall` (value: arquivo.png, a
  ///   aba inteira numa janela alta, para mostrar também **Licenças**). Com `--fake-session`,
  ///   `timbro-debug.swift session parakeet-model-present|parakeet-v3-present|parakeet-model-missing|
  ///   parakeet-download-fail|parakeet-download-ok` mexem nos modelos falsos (tickets 23 e 31).
  ///   Tema e início de sessão: `appearance` (value: claro, escuro ou sistema, força a aparência da
  ///   janela), `open-at-login` (on/off, o interruptor **Abrir ao iniciar sessão**),
  ///   `login-item` (value: approval, allow, removed ou fail, muda o registrador falso como o macOS
  ///   mudaria o de verdade) e `login-item-settings` (**Abrir Ajustes do Mac**). Os três últimos só
  ///   agem com o registrador falso (`--fake-session` ou `--preferences-suite`): nunca no macOS.
  ///   Do ticket 25 (distribuição): `tab` (value: como em `open`) escolhe a aba e relê o estado sem
  ///   mostrar a janela nem ativar o app, para um teste não tomar o teclado de quem usa o Mac.
  ///   Do ticket 29 (orientações para o Claude), os campos de **Organização pelo Claude** em
  ///   Instruções: `guidance` (value: o texto das orientações; `\n` escrito vira quebra de linha),
  ///   `section-add` (value: o nome, como o clique numa sugestão), `section-draft` (o que se digita
  ///   no campo), `section-submit` (Return no campo, ou **Adicionar**) e `section-remove` (value: o
  ///   nome, o botão **Tirar**).
  /// - `--render-settings <pasta> [escala]`: desenha as abas, com dados de exemplo e uma pasta
  ///   pessoal descartável para a ponte, em `<pasta>/claro` e `<pasta>/escuro`, e encerra.
  extension SettingsWindowController {
    func debugAction(_ action: String, value: String) {
      switch action {
      case "open": show(tab: SettingsTab.named(value))
      case "tab": prepare(tab: SettingsTab.named(value))
      case "close": close()
      case "set-destination":
        model.destinationFolder = URL(fileURLWithPath: value, isDirectory: true)
      case "reset-destination": model.restoreDefaultDestination()
      case "keep-audio": model.keepAudio = (value == "on")
      case "organize": model.organizeWithClaude = (value == "on")
      case "organize-refresh": Task { await model.claudeCode.refresh() }
      case "organize-provider":
        if let provider = OrganizationProvider(rawValue: value) {
          model.organizationProvider = provider
        }
      case "api-key": withMemoryVault { model.api.saveKey(value) }
      case "api-key-remove": withMemoryVault { model.api.removeKey() }
      case "api-model": model.apiModelText = value
      case "api-url": model.apiBaseURLText = value
      case "api-test":
        guard DebugAPI.shared != nil else {
          return Log.ui.error("API: o teste só vale com a falsa")
        }
        Task { await model.api.testConnection() }
      case "language": model.language = value
      case "own-name": model.ownName = value
      case "terms": model.termsText = value
      case "timestamps": model.timestamps = (value == "on")
      case "guidance": model.guidanceText = value.replacingOccurrences(of: "\\n", with: "\n")
      case "section-add": model.addSection(value)
      case "section-draft": model.sectionDraft = value
      case "section-submit": model.addDraftSection()
      case "section-remove": model.removeSection(value)
      case "bridge-install": integrations.install()
      case "bridge-test": Task { await integrations.test() }
      case "bridge-remove": integrations.remove()
      case "claude-refresh": withThrowawayConnector { $0.refresh() }
      case "claude-desktop-install":
        withThrowawayConnector { claude in Task { await claude.installInDesktop() } }
      case "claude-code-install":
        withThrowawayConnector { claude in Task { await claude.installInCode() } }
      case "claude-remove": withThrowawayConnector { claude in Task { await claude.remove() } }
      case "preview-style":
        if let style = IconStyle(rawValue: value) { model.previewStyle = style }
      case "apply-style": model.applyPreviewStyle()
      case "simulate": preview.setSimulating(value == "on")
      case "freeze-preview": freezePreview(level: Float(value))
      case "miniaturize": window?.miniaturize(nil)
      case "deminiaturize": window?.deminiaturize(nil)
      case "snapshot": _ = snapshot(to: URL(fileURLWithPath: value), scale: 2)
      case "snapshot-tall":
        _ = snapshot(
          to: URL(fileURLWithPath: value), scale: 2,
          height: navigation.tab == .instructions ? Self.instructionsHeight : 1_150)
      case "engine":
        if let engine = TranscriptionEngine(rawValue: value) { model.chooseEngine(engine) }
      case "parakeet-install": model.parakeetModel.install()
      case "parakeet-refresh": model.parakeetModel.refresh()
      case "appearance": debugAppearance = Self.appearance(named: value)
      case "open-at-login": withFakeLoginItem { _ in loginItem.setOpenAtLogin(value == "on") }
      case "login-item": withFakeLoginItem { Self.apply(loginItemScenario: value, to: $0) }
      case "login-item-settings": withFakeLoginItem { _ in loginItem.openSystemSettings() }
      default: Log.ui.error("Ação de Ajustes desconhecida")
      }
    }

    /// Um teste nunca guarda nem remove uma chave no Keychain de quem usa o Mac: sem o cofre em
    /// memória, a ação é recusada.
    private func withMemoryVault(_ body: () -> Void) {
      guard AppAPI.vault is MemoryAPIKeyVault else {
        return Log.ui.error("API: a chave só muda com o cofre em memória")
      }
      body()
    }

    /// Um teste nunca registra, remove nem abre Ajustes pelo Timbro de verdade: sem o registrador
    /// falso, a ação é recusada.
    private func withFakeLoginItem(_ body: (FakeLoginItem) -> Void) {
      guard let fake = loginItem.debugRegistrar as? FakeLoginItem else {
        return Log.ui.error("Início de sessão: a ação só vale com o registrador falso")
      }
      body(fake)
      loginItem.refresh()
    }

    /// Um teste nunca instala nem remove o conector de verdade: sem a pasta descartável, a ação é
    /// recusada.
    private func withThrowawayConnector(_ body: (ClaudeConnectorModel) -> Void) {
      guard DebugClaudeConnector.isThrowaway(integrations.claude.locations.home) else {
        return Log.ui.error("Conector: a ação só vale com a pasta pessoal descartável")
      }
      body(integrations.claude)
    }

    private var claudeInfo: [String: Any] {
      let claude = integrations.claude
      return [
        "home": claude.locations.home.path,
        "throwaway": DebugClaudeConnector.isThrowaway(claude.locations.home),
        "harness": claude.summary.text,
        "desktop": claude.desktop.summary,
        "desktopDetail": String(describing: claude.desktop),
        "code": claude.code.summary,
        "codeDetail": String(describing: claude.code),
        "message": claude.message?.text ?? "",
        "messageIsError": claude.message?.isError ?? false,
        "manualCommand": claude.manualCommand ?? "",
        "openedPackages": DebugClaudeConnector.opened.map(\.path),
        "canInstallDesktop": claude.canInstallDesktop,
        "canInstallCode": claude.canInstallCode,
        "canRemove": claude.canRemove,
        "isWorking": claude.isWorking,
      ]
    }

    /// O que o macOS faria por fora do app.
    static func apply(loginItemScenario scenario: String, to fake: FakeLoginItem) {
      switch scenario {
      case "approval": fake.status = .requiresApproval
      case "allow": fake.status = .enabled
      case "removed": fake.status = .notRegistered
      case "fail": fake.failsNextRegister = true
      default: Log.ui.error("Cenário de início de sessão desconhecido")
      }
    }

    static func appearance(named value: String) -> NSAppearance? {
      switch value {
      case "claro": NSAppearance(named: .aqua)
      case "escuro": NSAppearance(named: .darkAqua)
      default: nil
      }
    }

    private var loginItemInfo: [String: Any] {
      let fake = loginItem.debugRegistrar as? FakeLoginItem
      let notice: String =
        switch loginItem.notice {
        case .developmentBuild: "developmentBuild"
        case .requiresApproval: "requiresApproval"
        case .failed(let message): "failed:\(message)"
        case nil: ""
        }
      return [
        "isOn": loginItem.isOn,
        "canChange": loginItem.canChange,
        "notice": notice,
        "registrar": fake == nil ? "sistema" : "falso",
        "status": loginItem.debugRegistrar.status.rawValue,
        "calls": fake?.calls ?? [],
      ]
    }

    private var windowAppearanceName: String {
      guard let window else { return "" }
      return window.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        ? "escuro" : "claro"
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

    /// A altura em que a aba Instruções inteira cabe, com a organização preenchida.
    static let instructionsHeight: CGFloat = 2_350

    var debugInfo: [String: Any] {
      let stored = AppPreferences.shared
      let storedInstructions = stored.instructions
      return [
        "isOpen": isOpen,
        "tab": navigation.tab.rawValue,
        "loginItem": loginItemInfo,
        "theme": [
          "window": windowAppearanceName,
          "forced": window?.appearance != nil,
        ],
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
          "organizeWithClaude": model.organizeWithClaude,
          "organizationProvider": model.organizationProvider.rawValue,
          "organizationDetail": model.organizationDetail,
          "claudeCode": model.claudeCode.statusText,
          "language": model.language,
          "ownName": model.ownName,
          "termsText": model.termsText,
          "timestamps": model.timestamps,
          "guidance": model.guidanceText,
          "guidanceCount": model.guidanceCountText,
          "guidanceWarning": model.guidanceWarning ?? "",
          "extraSections": model.extraSections,
          "sectionDraft": model.sectionDraft,
          "sectionProblem": model.sectionProblem?.message ?? "",
          "suggestedSections": model.suggestedSections,
          "organizedPreview": model.organizedPreview,
          "languages": model.languages.map(\.identifier),
          "engine": model.engine.rawValue,
          "engineFallsBackToApple": model.engineFallsBackToApple,
          "canChooseParakeet": model.canChoose(.parakeet),
          "parakeetModel": Self.describe(model.parakeetModel.state),
          "parakeetUsesV3": model.parakeetModel.usesPrevious,
          "termsReachEngine": model.termsReachEngine,
        ],
        // A API (ticket 21): o que vale e se há chave, nunca a chave nem o texto cru dos campos.
        "api": model.api.snapshot.merging([
          "model": AppPreferences.shared.effectiveAPIModel,
          "baseURL": AppPreferences.shared.effectiveAPIBaseURL,
          "urlWarning": model.apiURLWarning ?? "",
          "fieldWarning": model.apiFieldWarning ?? "",
          "vault": AppAPI.vault is MemoryAPIKeyVault ? "memória" : "keychain",
        ]) { $1 },
        // Relido do `UserDefaults`: o que a próxima abertura do app vai encontrar.
        "stored": [
          "destinationFolder": stored.destinationFolder?.path ?? "",
          "keepAudio": stored.keepAudio,
          "organizeWithClaude": stored.organizeWithClaude,
          "organizationProvider": stored.organizationProvider.rawValue,
          "apiModel": stored.apiModel,
          "apiBaseURL": stored.apiBaseURL,
          "iconStyle": stored.iconStyle.rawValue,
          "openAtLogin": stored.openAtLogin,
          "openAtLoginApplied": stored.openAtLoginApplied,
          "language": storedInstructions.language,
          "ownName": storedInstructions.ownName,
          "terms": storedInstructions.terms,
          "timestamps": storedInstructions.format.timestamps,
          "guidance": storedInstructions.guidance,
          "extraSections": storedInstructions.extraSections,
          "engine": storedInstructions.engine.rawValue,
        ],
        "integrations": [
          // O Firefox, como antes do Chrome; `browsers` tem os três.
          "status": integrations.status.summary,
          "statusDetail": String(describing: integrations.status),
          "browsers": integrations.browsers.map {
            [
              "browser": $0.browser.rawValue, "present": $0.isPresent, "target": $0.isTarget,
              "summary": $0.summary, "statusDetail": String(describing: $0.status),
            ] as [String: Any]
          },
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
          "placeAdvice": integrations.placeAdvice ?? "",
          "claude": claudeInfo,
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
        window.appearance = self.window?.appearance ?? debugAppearance
        window.backgroundColor = NSColor(SettingsStyle.background)
        window.isReleasedWhenClosed = false
        let hosting = NSHostingView(
          rootView: SettingsView(
            navigation: navigation, model: model, integrations: integrations, preview: preview,
            loginItem: loginItem, chooseFolder: {}))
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
      case "geral": .general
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

  /// `--render-settings`: cada aba da janela, desenhada fora da tela, nos dois temas.
  @MainActor
  enum DebugSettingsRender {
    static func run(into directory: String, scale: Double, linkedLink: () -> TimbroKit.Link) async {
      for theme in ["claro", "escuro"] {
        let folder = URL(fileURLWithPath: directory, isDirectory: true)
          .appending(path: theme, directoryHint: .isDirectory)
        await run(
          into: folder, appearance: SettingsWindowController.appearance(named: theme),
          scale: scale, linkedLink: linkedLink)
      }
    }

    private static func run(
      into folder: URL, appearance: NSAppearance?, scale: Double, linkedLink: () -> TimbroKit.Link
    ) async {
      try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

      let suite =
        "com.kauanbarateli.timbro.render-settings-\(ProcessInfo.processInfo.processIdentifier)"
      defer { UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite) }
      // `/tmp` curto, para os caminhos da ponte caberem na captura como num Mac de verdade.
      let root = URL(
        fileURLWithPath: "/tmp/TimbroSettings-\(ProcessInfo.processInfo.processIdentifier)",
        isDirectory: true)
      defer { try? FileManager.default.removeItem(at: root) }

      /// O conector numa pasta pessoal descartável, com um `timbro-mcp` e um `claude` de mentira:
      /// nenhuma captura olha para o Claude de verdade.
      func claudeModel(home: String, desktop: Bool = true, command: Bool = true)
        -> ClaudeConnectorModel
      {
        let homeURL = root.appending(path: home, directoryHint: .isDirectory)
        let app = root.appending(path: "\(home)-app/Timbro.app", directoryHint: .isDirectory)
        var scripts = [
          app.appending(path: "Contents/Helpers/\(ClaudeConnector.executableName)"):
            "#!/bin/sh\nexit 0\n"
        ]
        if command {
          scripts[homeURL.appending(path: ".local/bin/claude")] =
            #"""
            #!/bin/sh
            [ "$2" = add ] && printf '{"mcpServers":{"timbro":{"command":"%s"}}}' "$7" > "$HOME/.claude.json"
            [ "$2" = remove ] && printf '{}' > "$HOME/.claude.json"
            exit 0
            """#
        }
        for (file, text) in scripts {
          try? FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
          try? Data(text.utf8).write(to: file)
          chmod(file.path(percentEncoded: false), 0o755)
        }
        if desktop {
          try? FileManager.default.createDirectory(
            at: homeURL.appending(path: "Applications/Claude.app"),
            withIntermediateDirectories: true)
        }
        let model = DebugClaudeConnector.model(home: homeURL, bundle: app)
        model.refresh()
        return model
      }

      func make(
        link: TimbroKit.Link = TimbroKit.Link(), home: String = "home",
        parakeetModel: ModelInstallation = ModelInstallation(
          isInstalled: { false }, installer: { _ in }),
        loginItem: FakeLoginItem = FakeLoginItem(), isInstalled: Bool = true,
        connector: ClaudeConnectorModel? = nil, claude: ClaudeStatus = .ready,
        appBundle: URL? = nil, apiKey: String? = nil, apiFailure: APIFailure? = nil,
        browsers: [String] = []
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
        // Chrome e Chromium "neste Mac" só quando a captura pede: apps vazios na pasta pessoal.
        for browser in browsers {
          try? FileManager.default.createDirectory(
            at: homeURL.appending(path: "Applications/\(browser).app"),
            withIntermediateDirectories: true)
        }
        let installer = BridgeInstaller(
          locations: .init(
            home: homeURL, bundledBridge: bundled, appBundle: appBundle ?? app,
            socket: root.appending(path: "ponte.sock")))
        let setting = LoginItemSetting(
          preferences: preferences, registrar: loginItem, isInstalled: isInstalled)
        setting.applyAtLaunch()
        let controller = SettingsWindowController(
          preferences: preferences,
          integrations: IntegrationsModel(
            link: link, claude: connector ?? claudeModel(home: "\(home)-claude"),
            installer: installer),
          loginItem: setting, parakeetModel: parakeetModel,
          claudeCode: ClaudeCodeModel(check: { claude }),
          // Sem Keychain nem rede: a chave inventada fica na memória, e o teste responde o que a
          // captura pedir.
          api: APIAccessModel(
            preferences: preferences, vault: MemoryAPIKeyVault(apiKey),
            check: { _ in if let apiFailure { throw OrganizationFailure.api(apiFailure) } }))
        controller.debugAppearance = appearance
        return controller
      }

      func capture(
        _ name: String, _ tab: SettingsTab, _ controller: SettingsWindowController,
        height: CGFloat? = nil
      ) async {
        controller.navigation.tab = tab
        await controller.model.loadLanguages()
        await controller.model.claudeCode.refresh()
        controller.snapshot(to: folder.appending(path: "\(name).png"), scale: scale, height: height)
        controller.window?.orderOut(nil)
      }

      // Geral: o interruptor no primeiro uso, desligado, bloqueado, recusado e num build de
      // desenvolvimento. Registrador falso em todos.
      await capture("00-geral", .general, make())
      let off = make()
      off.loginItem.setOpenAtLogin(false)
      await capture("00b-geral-desligado", .general, off)
      await capture(
        "00c-geral-bloqueado-pelo-macos", .general,
        make(loginItem: FakeLoginItem(status: .requiresApproval)))
      let refusing = FakeLoginItem()
      refusing.failsNextRegister = true
      await capture("00d-geral-recusado", .general, make(loginItem: refusing))
      await capture("00e-geral-build-de-desenvolvimento", .general, make(isInstalled: false))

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

      // **Organizar com o Claude** (ticket 24): sem login, sem o Claude Code, e desligado (o
      // padrão desde a D20, que as outras capturas de Arquivos mostram).
      let organizeOn = make(claude: .loggedOut)
      organizeOn.model.organizeWithClaude = true
      await capture("02c-arquivos-claude-sem-login", .files, organizeOn)
      let organizeOff = make(claude: .notFound)
      organizeOff.model.organizeWithClaude = false
      await capture("02d-arquivos-sem-claude-desligado", .files, organizeOff)
      await capture("02e-arquivos-inteira", .files, make(), height: 840)

      // O modo API (ticket 21), na janela alta: sem chave; com a chave testada; e o teste que
      // falha, com as opções avançadas abertas por causa de uma URL própria.
      let apiHeight: CGFloat = 1_040
      let noKey = make()
      noKey.model.organizationProvider = .api
      noKey.model.organizeWithClaude = true
      await capture("02f-arquivos-api-sem-chave", .files, noKey, height: apiHeight)
      let tested = make(apiKey: "chave-inventada")
      tested.model.organizationProvider = .api
      tested.model.organizeWithClaude = true
      await tested.model.api.testConnection()
      await capture("02g-arquivos-api-testada", .files, tested, height: apiHeight)
      let refused = make(apiKey: "chave-inventada", apiFailure: .unauthorized)
      refused.model.organizationProvider = .api
      refused.model.apiBaseURLText = "https://ia.empresa-inventada.com.br"
      await refused.model.api.testConnection()
      await capture("02h-arquivos-api-falha-avancadas", .files, refused, height: apiHeight)
      // Integrações, na janela alta: o conector e a ponte cabem juntos.
      let integrationsHeight: CGFloat = 1_000
      await capture(
        "03-integracoes-sem-ponte", .integrations, make(), height: integrationsHeight)

      let linked = make(link: linkedLink(), home: "home-instalada")
      linked.integrations.install()
      await capture(
        "03b-integracoes-instalada-e-vinculada", .integrations, linked,
        height: integrationsHeight)

      let broken = make(link: linkedLink(), home: "home-quebrada")
      broken.integrations.install()
      if let path = broken.integrations.installedPath {
        try? FileManager.default.removeItem(atPath: path)
      }
      await broken.integrations.test()
      await capture(
        "03c-integracoes-com-falha", .integrations, broken, height: integrationsHeight)

      // De onde o app foi aberto (ticket 25): as capturas acima são de um app fora de /Applications.
      await capture(
        "03h-integracoes-em-aplicativos", .integrations,
        make(home: "home-aplicativos", appBundle: URL(filePath: "/Applications/Timbro.app")),
        height: integrationsHeight)
      await capture(
        "03i-integracoes-copia-isolada", .integrations,
        make(
          home: "home-isolada",
          appBundle: URL(
            filePath: "/private/var/folders/x/T/AppTranslocation/0/d/Timbro.app")),
        height: integrationsHeight)

      // A ponte no Chrome e no Chromium (ticket 20): os dois neste Mac, sem ponte; instalada em
      // todos; e um manifesto de outra origem no Chrome, com os outros registrados.
      let chromes = ["Google Chrome", "Chromium"]
      await capture(
        "03j-integracoes-chrome-sem-ponte", .integrations,
        make(home: "home-chrome", browsers: chromes), height: integrationsHeight)
      let everywhere = make(link: linkedLink(), home: "home-chrome-instalada", browsers: chromes)
      everywhere.integrations.install()
      // Um socket atendendo, para a captura mostrar o **Testar** que passa nos três.
      let server = BridgeServer(socketURL: root.appending(path: "ponte.sock"))
      try? server.start()
      await everywhere.integrations.test()
      server.stop()
      await capture(
        "03k-integracoes-chrome-instalada", .integrations, everywhere, height: integrationsHeight)
      let foreignHome = root.appending(path: "home-chrome-alheio", directoryHint: .isDirectory)
      let foreignFolder = foreignHome.appending(
        path: "Library/Application Support/Google/Chrome/NativeMessagingHosts")
      try? FileManager.default.createDirectory(at: foreignFolder, withIntermediateDirectories: true)
      try? Data(#"{"name":"com.kauanbarateli.timbro","description":"Outra ponte"}"#.utf8).write(
        to: foreignFolder.appending(path: "com.kauanbarateli.timbro.json"))
      let partial = make(home: "home-chrome-alheio", browsers: ["Google Chrome"])
      partial.integrations.install()
      await capture(
        "03l-integracoes-chrome-com-manifesto-alheio", .integrations, partial,
        height: integrationsHeight)

      // O conector (ticket 22): sem o Claude Desktop, sem o comando claude e instalado nos dois.
      await capture(
        "03d-conector-sem-claude-desktop", .integrations,
        make(connector: claudeModel(home: "conector-sem-desktop", desktop: false)),
        height: integrationsHeight)
      let noCommand = claudeModel(home: "conector-sem-comando", command: false)
      await noCommand.installInCode()
      await capture(
        "03e-conector-sem-comando-claude", .integrations, make(connector: noCommand),
        height: integrationsHeight)
      let connected = claudeModel(home: "conector-instalado")
      await connected.installInCode()
      await connected.installInDesktop()
      // O que o Claude Desktop faria depois de a pessoa confirmar: extrair o pacote na pasta dele.
      if let package = DebugClaudeConnector.opened.last {
        let extracted = connected.locations.home.appending(
          path: "Library/Application Support/Claude/Claude Extensions/local.mcpb.timbro.timbro")
        try? FileManager.default.createDirectory(at: extracted, withIntermediateDirectories: true)
        let ditto = try? Process.run(
          URL(filePath: "/usr/bin/ditto"), arguments: ["-x", "-k", package.path, extracted.path])
        ditto?.waitUntilExit()
      }
      connected.refresh()
      await capture(
        "03f-conector-instalado", .integrations, make(connector: connected),
        height: integrationsHeight)
      await connected.remove()
      await capture(
        "03g-conector-removido", .integrations, make(connector: connected),
        height: integrationsHeight)

      await capture("04-instrucoes", .instructions, make())

      let filled = make()
      filled.model.ownName = "Kauan"
      filled.model.termsText = "Bernardo Almeida\nTimbro\nAcme Ltda"
      filled.model.timestamps = false
      await capture("04b-instrucoes-preenchidas", .instructions, filled)

      // O motor de transcrição (ticket 23), na janela alta: mostra a escolha e as Licenças.
      let tall = SettingsWindowController.instructionsHeight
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

      // Quem baixou o v3 antes (ticket 31): em uso, com o Ultra oferecido, e baixando.
      let onV3 = make(
        parakeetModel: ModelInstallation(
          isInstalled: { false }, installer: { _ in }, hasPrevious: { true }))
      onV3.model.chooseEngine(.parakeet)
      await capture("05g-motor-v3-em-uso", .instructions, onV3, height: tall)

      let upgrading = make(
        parakeetModel: ModelInstallation(
          isInstalled: { false },
          installer: { progress in
            progress(0.42)
            try await Task.sleep(for: .seconds(120))
          }, hasPrevious: { true }))
      upgrading.model.chooseEngine(.parakeet)
      let upgrade = upgrading.model.parakeetModel.install()
      for _ in 0..<200 where upgrading.model.parakeetModel.state != .installing(progress: 0.42) {
        try? await Task.sleep(for: .milliseconds(10))
      }
      await capture("05h-motor-v3-baixando-ultra", .instructions, upgrading, height: tall)
      upgrade?.cancel()

      // Organização pelo Claude (ticket 29): a aba inteira, ainda sem nada, com orientações, duas
      // sugestões escolhidas e a prévia, com a lista cheia e com os avisos.
      await capture("06-organizacao-vazia", .instructions, make(), height: tall)

      let guided = make()
      guided.model.organizeWithClaude = true
      guided.model.guidanceText = "Destaque riscos e prazos.\nResumo em tópicos curtos."
      guided.model.addSection("Riscos")
      guided.model.addSection("Perguntas em aberto")
      await capture("06b-organizacao-com-orientacoes", .instructions, guided, height: tall)

      let full = make()
      full.model.organizeWithClaude = true
      for name in [
        "Riscos", "Perguntas em aberto", "Próximos passos por pessoa", "Objeções do cliente",
        "Orçamento",
      ] {
        full.model.addSection(name)
      }
      await capture("06c-organizacao-lista-cheia", .instructions, full, height: tall)

      let warned = make()
      warned.model.organizeWithClaude = true
      warned.model.guidanceText = String(
        repeating: "Registre cada prazo citado e quem ficou com ele. ", count: 32)
      warned.model.sectionDraft = "Resumo"
      warned.model.addDraftSection()
      await capture("06d-organizacao-avisos", .instructions, warned, height: tall)
    }
  }
#endif
