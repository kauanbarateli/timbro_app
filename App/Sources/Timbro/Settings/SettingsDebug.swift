#if DEBUG
  import AppKit
  import SwiftUI
  import TimbroKit

  /// Ganchos de desenvolvimento da janela de Configurações (ticket 18). Não existem no Release.
  ///
  /// - Notificação `com.kauanbarateli.timbro.debug.settings` (userInfo `action` e `value`):
  ///   `open` (value: geral, icone, transcricao, arquivos, organizacao, integracoes ou sobre; os
  ///   nomes das abas antigas, `aparencia` e `instrucoes`, continuam valendo), `close`,
  ///   `set-destination` (value: caminho, sem o NSOpenPanel), `reset-destination`, `keep-audio`
  ///   (on/off), `language`, `own-name`, `terms`, `timestamps` (on/off), `bridge-install`,
  ///   `bridge-test`, `bridge-remove` e `snapshot` (value: arquivo.png, a janela de verdade).
  ///   Do ticket 17 (Ícone): `preview-style` (value: round, pill, square, orb ou timbro, o cartão
  ///   marcado), `apply-style` (**Usar este formato**), `simulate` (on/off, **Simular gravação**) e
  ///   `freeze-preview` (value: nível de 0 a 1, ou vazio para soltar; fixa um quadro da prévia para
  ///   o PNG sair igual), `miniaturize` e `deminiaturize` (a janela vai ao Dock e volta; a prévia
  ///   para e retoma).
  ///   Do ticket 22 (conector para o Claude): `claude-refresh` (o que a janela faz ao aparecer),
  ///   `claude-desktop-install`, `claude-code-install` e `claude-remove`. Só agem com a pasta
  ///   pessoal descartável do modo falso (`DebugClaudeConnector`): nunca na configuração de verdade.
  ///   Do ticket 24 (Organizar com o Claude): `organize` (on/off, o interruptor) e `organize-refresh`
  ///   (relê o estado do Claude Code, como a abertura da janela).
  ///   Do ticket 42 (limpeza no Mac): `local-cleanup` (on/off, o interruptor **Limpar a transcrição
  ///   no Mac**, ignorado quando está desligado e explicado) e `cleanup-refresh` (pergunta de novo
  ///   se o modelo está disponível, como a abertura da janela).
  ///   Do ticket 21 (modo API): `organize-provider` (value: claude-code ou api, a escolha de quem
  ///   organiza), `api-key` (value: uma chave **de teste**, como **Salvar**) e `api-key-remove`,
  ///   `api-model` e `api-url` (value: o texto do campo) e `api-test` (**Testar conexão**). Os de
  ///   chave só agem com o cofre em memória, e o teste, só com a API falsa: nunca no Keychain nem
  ///   na rede de quem usa o Mac. `snapshot` e `snapshot-tall` desenham a janela como está.
  ///   Do ticket 23 (motor de transcrição): `engine` (value: apple ou parakeet, age como o clique na
  ///   linha; o Parakeet é recusado sem o modelo), `parakeet-install` (**Baixar**),
  ///   `parakeet-refresh` (o que a abertura da janela faz) e `snapshot-tall` (value: arquivo.png, a
  ///   seção inteira numa janela alta, fora da tela, para mostrar o que a rolagem esconde). Com
  ///   `--fake-session`, `timbro-debug.swift session parakeet-model-present|parakeet-v3-present|
  ///   parakeet-model-missing|parakeet-download-fail|parakeet-download-ok` mexem nos modelos
  ///   falsos (tickets 23 e 31).
  ///   Tema e início de sessão: `appearance` (value: claro, escuro ou sistema, força a aparência da
  ///   janela), `open-at-login` (on/off, o interruptor **Abrir ao iniciar sessão**),
  ///   `login-item` (value: approval, allow, removed ou fail, muda o registrador falso como o macOS
  ///   mudaria o de verdade) e `login-item-settings` (**Abrir Ajustes do Sistema**). Os três
  ///   últimos só agem com o registrador falso (`--fake-session` ou `--preferences-suite`): nunca no
  ///   macOS.
  ///   Do ticket 25 (distribuição): `tab` (value: como em `open`) escolhe a seção e relê o estado
  ///   sem mostrar a janela nem ativar o app, para um teste não tomar o teclado de quem usa o Mac.
  ///   Do ticket 29 (orientações para o Claude), os campos de **Organização**: `guidance` (value: o
  ///   texto das orientações; `\n` escrito vira quebra de linha), `section-add` (value: o nome, como
  ///   o clique numa sugestão), `section-draft` (o que se digita no campo), `section-submit` (Return
  ///   no campo, ou **Adicionar**) e `section-remove` (value: o nome, o botão **Tirar**).
  ///   Do ticket 35 (barra lateral): `offscreen` (value: como em `open`; a janela vai para fora da
  ///   tela, desenhada como a ativa, com o teclado na barra, antes de qualquer outra a criar),
  ///   `preview` (value: transcricao ou organizado, o exemplo de Arquivos), `focus` (value: barra
  ///   ou conteudo, onde está o teclado) e `resize` (value: LARGURAxALTURA, a janela pede esse
  ///   tamanho e o mínimo vale). Depois de `open instrucoes` ou
  ///   `tab instrucoes`, as ações de transcrição, de horário e de organização levam à seção em que
  ///   o controle delas está agora. O `dump-state` diz a seção em `settings.section`.
  /// - `--render-settings <pasta> [escala]`: desenha as seções, com dados de exemplo e uma pasta
  ///   pessoal descartável para a ponte, em `<pasta>/claro` e `<pasta>/escuro`, e encerra. Com
  ///   `TIMBRO_INCREASE_CONTRAST=1`, as aparências de alto contraste do macOS.
  extension SettingsWindowController {
    func debugAction(_ action: String, value: String) {
      followControl(of: action)
      switch action {
      case "open": show(pane: pane(named: value))
      case "tab": prepare(pane: pane(named: value))
      case "offscreen": showOffscreen(pane(named: value))
      case "close": close()
      case "set-destination":
        model.destinationFolder = URL(fileURLWithPath: value, isDirectory: true)
      case "reset-destination": model.restoreDefaultDestination()
      case "keep-audio": model.keepAudio = (value == "on")
      case "organize": model.organizeWithClaude = (value == "on")
      case "local-cleanup": model.showsLocalCleanup = (value == "on")
      case "cleanup-refresh": model.refreshCleanupAvailability()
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
      // Ticket 34: `cloud on|off` age como o interruptor, `cloud confirm|cancel` responde ao aviso
      // da primeira vez, e as outras agem como os botões da chave.
      case "cloud":
        switch value {
        case "on": model.setCloudTranscription(true)
        case "off": model.setCloudTranscription(false)
        case "confirm": model.confirmCloudTranscription()
        case "cancel": model.cancelCloudTranscription()
        default: Log.ui.error("Nuvem: ação desconhecida")
        }
      case "cloud-key": withMemoryCloudVault { model.cloud.saveKey(value) }
      case "cloud-key-remove": withMemoryCloudVault { model.cloud.removeKey() }
      case "cloud-test":
        guard DebugCloud.shared != nil else {
          return Log.ui.error("Nuvem: o teste só vale com a falsa")
        }
        Task { await model.cloud.testAccess() }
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
      case "snapshot": snapshot(to: URL(fileURLWithPath: value), scale: 2)
      case "snapshot-tall": snapshot(to: URL(fileURLWithPath: value), scale: 2, fullHeight: true)
      case "preview": navigation.filePreview = value == "organizado" ? .organized : .transcript
      case "focus": focus(value)
      case "resize": resize(value)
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

    /// A seção de um nome dos ganchos. `instrucoes` abre Transcrição e deixa as ações seguintes
    /// escolherem a seção do controle.
    private func pane(named value: String) -> SettingsPane? {
      debugFollowsControls = (value == "instrucoes" || value == "instructions")
      return SettingsPane.named(value)
    }

    private func followControl(of action: String) {
      guard debugFollowsControls else { return }
      switch action {
      case "guidance", "section-add", "section-draft", "section-submit", "section-remove":
        navigation.pane = .organization
      case "engine", "language", "own-name", "terms", "parakeet-install", "parakeet-refresh",
        "cloud", "cloud-key", "cloud-key-remove", "cloud-test":
        navigation.pane = .transcription
      case "timestamps": navigation.pane = .files
      default: break
      }
    }

    /// A janela à mostra fora da tela, desenhada como a ativa, com o teclado na barra lateral: as
    /// ações `a11y key` chegam a ela sem tomar o teclado de quem usa o Mac.
    private func showOffscreen(_ pane: SettingsPane?) {
      if window == nil { debugRendersOffscreen = true }
      guard let window = prepare(pane: pane) as? SettingsRenderWindow else {
        return Log.ui.error("Ajustes: fora da tela só vale se a janela ainda não existe")
      }
      window.showOffscreen()
      SettingsSnapshot.settle(0.4)
      split?.focusSidebar()
    }

    private func focus(_ place: String) {
      let window = makeWindowIfNeeded()
      switch place {
      case "barra", "sidebar": split?.focusSidebar()
      case "conteudo", "content":
        split?.focusSidebar()
        window.selectNextKeyView(nil)
      default: Log.ui.error("Foco de Ajustes desconhecido")
      }
    }

    private func resize(_ value: String) {
      let sides = value.split(separator: "x").compactMap { Double($0) }
      guard sides.count == 2 else { return Log.ui.error("Tamanho de Ajustes desconhecido") }
      makeWindowIfNeeded().setContentSize(NSSize(width: sides[0], height: sides[1]))
    }

    /// Onde está o teclado: na barra lateral, no conteúdo ou na própria janela.
    private var focusInfo: String {
      guard let window, let split, window.firstResponder is NSView else { return "janela" }
      return split.isInSidebar(window.firstResponder) ? "barra" : "conteudo"
    }

    private var windowInfo: [String: Any] {
      guard let window, let split, let sidebar = split.splitViewItems.first else { return [:] }
      let size = window.contentView?.bounds.size ?? .zero
      return [
        "title": window.title,
        "width": Int(size.width.rounded()),
        "height": Int(size.height.rounded()),
        "minWidth": Int(window.contentMinSize.width),
        "minHeight": Int(window.contentMinSize.height),
        "resizable": window.styleMask.contains(.resizable),
        "sidebarWidth": Int(sidebar.viewController.view.frame.width.rounded()),
        "sidebarCollapsed": sidebar.isCollapsed,
        "sidebarCanCollapse": sidebar.canCollapse,
      ]
    }

    /// Um teste nunca guarda nem remove uma chave no Keychain de quem usa o Mac: sem o cofre em
    /// memória, a ação é recusada.
    private func withMemoryVault(_ body: () -> Void) {
      guard AppAPI.vault is MemoryAPIKeyVault else {
        return Log.ui.error("API: a chave só muda com o cofre em memória")
      }
      body()
    }

    private func withMemoryCloudVault(_ body: () -> Void) {
      guard AppCloud.vault is MemoryAPIKeyVault else {
        return Log.ui.error("Nuvem: a chave só muda com o cofre em memória")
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

    var debugInfo: [String: Any] {
      let stored = AppPreferences.shared
      let storedInstructions = stored.instructions
      return [
        "isOpen": isOpen,
        // `tab` ficou com o valor de `section`, para quem ainda lê o nome antigo do campo.
        "tab": navigation.pane.rawValue,
        "section": navigation.pane.rawValue,
        "sectionTitle": navigation.pane.title,
        "sections": SettingsPane.allCases.map(\.title),
        "window": windowInfo,
        "focus": focusInfo,
        "filePreview": navigation.filePreview?.rawValue ?? "",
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
          "localCleanup": model.localCleanup,
          "showsLocalCleanup": model.showsLocalCleanup,
          "canUseLocalCleanup": model.canUseLocalCleanup,
          "cleanupAvailability": model.cleanupAvailability.rawValue,
          "localCleanupDetail": model.localCleanupDetail,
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
          // O **ouvido como** (ticket 37): a nota sob o campo e a grafia que não troca nada.
          "termsNote": model.termsNote,
          "termsWarning": model.termsWarning ?? "",
          "termsAreUsed": model.termsAreUsed,
        ],
        // A API (ticket 21): o que vale e se há chave, nunca a chave nem o texto cru dos campos.
        "api": model.api.snapshot.merging([
          "model": AppPreferences.shared.effectiveAPIModel,
          "baseURL": AppPreferences.shared.effectiveAPIBaseURL,
          "urlWarning": model.apiURLWarning ?? "",
          "fieldWarning": model.apiFieldWarning ?? "",
          "vault": AppAPI.vault is MemoryAPIKeyVault ? "memória" : "keychain",
        ]) { $1 },
        // A transcrição na nuvem (ticket 34): o que a seção mostra e se há chave, nunca a chave.
        "cloud": model.cloud.snapshot.merging([
          "enabled": model.transcribesInCloud,
          "confirmationPending": model.cloudConfirmationPending,
          "warning": model.cloudWarning ?? "",
          "service": model.cloudServiceName,
          "privacyNote": model.cloudPrivacyNote,
          "costNote": model.cloudCostNote,
          "engineNote": model.engineNote,
          "region": AppPreferences.shared.cloudRegion.rawValue,
          "model": AppPreferences.shared.cloudModel,
          "vault": AppCloud.vault is MemoryAPIKeyVault ? "memória" : "keychain",
        ]) { $1 },
        // Relido do `UserDefaults`: o que a próxima abertura do app vai encontrar.
        "stored": [
          "destinationFolder": stored.destinationFolder?.path ?? "",
          "keepAudio": stored.keepAudio,
          "organizeWithClaude": stored.organizeWithClaude,
          "organizationProvider": stored.organizationProvider.rawValue,
          "apiModel": stored.apiModel,
          "apiBaseURL": stored.apiBaseURL,
          "cloudTranscription": stored.transcribesInCloud,
          "cloudPrivacyConfirmed": stored.cloudPrivacyConfirmed,
          "iconStyle": stored.iconStyle.rawValue,
          "openAtLogin": stored.openAtLogin,
          "openAtLoginApplied": stored.openAtLoginApplied,
          "language": storedInstructions.language,
          "ownName": storedInstructions.ownName,
          "terms": storedInstructions.terms,
          "vocabulary": storedInstructions.vocabulary,
          "heardAs": storedInstructions.preferredTerms.filter { !$0.heardAs.isEmpty }.map {
            "\($0.term): \($0.heardAs.joined(separator: ", "))"
          },
          "timestamps": storedInstructions.format.timestamps,
          "guidance": storedInstructions.guidance,
          "extraSections": storedInstructions.extraSections,
          "engine": storedInstructions.engine.rawValue,
          "localCleanup": storedInstructions.localCleanup,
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
    /// `fullHeight`, uma cópia dela fora da tela, numa altura em que a seção cabe sem rolar.
    @discardableResult
    func snapshot(to url: URL, scale: Double, fullHeight: Bool = false) -> Bool {
      let target = fullHeight ? tallCopy() : makeWindowIfNeeded()
      defer {
        if fullHeight {
          target.orderOut(nil)
          target.contentViewController = nil
        }
      }
      guard let image = SettingsSnapshot.image(of: target, scale: scale) else { return false }
      return SettingsSnapshot.write(image, to: url)
    }

    private func tallCopy() -> NSWindow {
      let source = makeWindowIfNeeded()
      let size = source.contentView?.bounds.size ?? SettingsStyle.defaultSize
      let copy = makeOffscreenCopy(size: size)
      copy.appearance = source.appearance ?? debugAppearance ?? source.effectiveAppearance
      copy.showOffscreen()
      SettingsSnapshot.settle(0.4)
      var height = size.height
      // O conteúdo preguiçoso do SwiftUI só dá a altura certa depois de caber mais dele.
      for _ in 0..<4 {
        guard let split = copy.contentViewController as? SettingsSplitViewController,
          let needed = SettingsSnapshot.contentHeight(of: split), needed > height + 1
        else { break }
        height = needed
        copy.setContentSize(NSSize(width: size.width, height: height))
        copy.showOffscreen()
        SettingsSnapshot.settle(0.4)
      }
      return copy
    }
  }

  extension SettingsPane {
    /// O nome de uma seção nos ganchos: em português, o do código e, para os roteiros antigos,
    /// `aparencia` e `instrucoes`.
    static func named(_ value: String) -> SettingsPane? {
      switch value {
      case "geral", "general": .general
      case "icone", "icon", "aparencia", "appearance": .icon
      case "transcricao", "transcription", "instrucoes", "instructions": .transcription
      case "arquivos", "files": .files
      case "organizacao", "organization": .organization
      case "integracoes", "integrations": .integrations
      case "sobre", "about": .about
      default: nil
      }
    }
  }

  /// A nuvem das capturas: só o **Testar**, que responde o que a captura pedir, sem rede.
  private nonisolated struct RenderCloud: CloudTranscriber {
    var failure: CloudError?
    func upload(_ file: URL) async throws -> String { throw CloudError.offline }
    func submit(_ upload: String, job: CloudJob) async throws -> String { throw CloudError.offline }
    func status(of request: String) async throws -> CloudStatus { throw CloudError.offline }
    func delete(_ request: String) async throws {}
    func checkAccess() async throws {
      if let failure { throw failure }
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

  /// `--render-settings`: cada seção da janela, desenhada fora da tela, nos dois temas.
  @MainActor
  enum DebugSettingsRender {
    static func run(into directory: String, scale: Double, linkedLink: () -> TimbroKit.Link) async {
      let highContrast = IncreaseContrast.shared.isOn
      for theme in ["claro", "escuro"] {
        let folder = URL(fileURLWithPath: directory, isDirectory: true)
          .appending(path: theme, directoryHint: .isDirectory)
        // **Aumentar Contraste** simulado também pede as aparências de alto contraste do macOS.
        let appearance: NSAppearance? =
          switch (theme, highContrast) {
          case ("claro", true): NSAppearance(named: .accessibilityHighContrastAqua)
          case (_, true): NSAppearance(named: .accessibilityHighContrastDarkAqua)
          default: SettingsWindowController.appearance(named: theme)
          }
        await run(into: folder, appearance: appearance, scale: scale, linkedLink: linkedLink)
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
        cloudKey: String? = nil, cloudFailure: CloudError? = nil, browsers: [String] = [],
        cleanup: DebugCleanup.Mode = .ok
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
            check: { _ in if let apiFailure { throw OrganizationFailure.api(apiFailure) } }),
          cloud: CloudAccessModel(preferences: preferences, vault: MemoryAPIKeyVault(cloudKey)) {
            _ in RenderCloud(failure: cloudFailure)
          },
          // O modelo falso da limpeza, e não o Apple Intelligence deste Mac.
          cleanupModel: DebugCleanup(mode: cleanup))
        controller.debugAppearance = appearance
        controller.debugRendersOffscreen = true
        return controller
      }

      /// A seção desenhada: na janela padrão ou, com `whole`, numa altura em que cabe inteira.
      func capture(
        _ name: String, _ pane: SettingsPane, _ controller: SettingsWindowController,
        whole: Bool = true
      ) async {
        controller.navigation.pane = pane
        await controller.model.loadLanguages()
        await controller.model.claudeCode.refresh()
        let window = controller.makeWindowIfNeeded() as? SettingsRenderWindow
        window?.showOffscreen()
        SettingsSnapshot.settle(0.4)
        controller.snapshot(
          to: folder.appending(path: "\(name).png"), scale: scale, fullHeight: whole)
        window?.orderOut(nil)
      }

      // Geral: o interruptor no primeiro uso, desligado, bloqueado, recusado e num build de
      // desenvolvimento. Registrador falso em todos.
      await capture("00-geral", .general, make(), whole: false)
      let off = make()
      off.loginItem.setOpenAtLogin(false)
      await capture("00b-geral-desligado", .general, off, whole: false)
      await capture(
        "00c-geral-bloqueado-pelo-macos", .general,
        make(loginItem: FakeLoginItem(status: .requiresApproval)), whole: false)
      let refusing = FakeLoginItem()
      refusing.failsNextRegister = true
      await capture("00d-geral-recusado", .general, make(loginItem: refusing), whole: false)
      await capture(
        "00e-geral-build-de-desenvolvimento", .general, make(isInstalled: false), whole: false)

      // Ícone: um formato marcado por captura, em repouso, e gravando com um quadro fixo da
      // amplitude simulada.
      for style in IconStyle.allCases {
        let controller = make()
        controller.model.previewStyle = style
        await capture("01-icone-\(style.rawValue)", .icon, controller)
      }
      let simulated = make()
      simulated.model.previewStyle = .orb
      simulated.preview.setSimulating(true)
      simulated.freezePreview(level: 0.85)
      await capture("01b-icone-orbe-gravando", .icon, simulated)
      let applied = make()
      applied.model.previewStyle = .timbro
      applied.model.applyPreviewStyle()
      applied.model.previewStyle = .pill
      await capture("01c-icone-timbro-em-uso-pilula-marcada", .icon, applied)

      // Transcrição: o motor, o idioma, o nome e os termos.
      await capture("02-transcricao", .transcription, make())
      let filled = make()
      filled.model.ownName = "Marina"
      filled.model.termsText = "Bernardo Almeida\nTimbro\nAcme Ltda"
      await capture("02b-transcricao-preenchida", .transcription, filled)

      // Baixando: um instalador que anda até 42% e espera. O progresso chega pelo main actor.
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
      await capture("02c-motor-baixando", .transcription, downloading)
      download?.cancel()

      struct RenderFailure: Error {}
      let failing = make(
        parakeetModel: ModelInstallation(
          isInstalled: { false }, installer: { _ in throw RenderFailure() }))
      await failing.model.parakeetModel.install()?.value
      await capture("02d-motor-falha-no-download", .transcription, failing)

      let installed = make(
        parakeetModel: ModelInstallation(isInstalled: { true }, installer: { _ in }))
      await capture("02e-motor-baixado-apple-em-uso", .transcription, installed)

      let parakeetChosen = make(
        parakeetModel: ModelInstallation(isInstalled: { true }, installer: { _ in }))
      parakeetChosen.model.chooseEngine(.parakeet)
      await capture("02f-motor-parakeet-escolhido", .transcription, parakeetChosen)

      // O Parakeet foi escolhido e o modelo sumiu do disco.
      let present = RenderFlag(true)
      let vanished = make(
        parakeetModel: ModelInstallation(isInstalled: { present.value }, installer: { _ in }))
      vanished.model.chooseEngine(.parakeet)
      present.value = false
      vanished.model.parakeetModel.refresh()
      await capture("02g-motor-modelo-sumiu", .transcription, vanished)

      // Quem baixou o v3 antes (ticket 31): em uso, com o Ultra oferecido, e baixando.
      let onV3 = make(
        parakeetModel: ModelInstallation(
          isInstalled: { false }, installer: { _ in }, hasPrevious: { true }))
      onV3.model.chooseEngine(.parakeet)
      await capture("02h-motor-v3-em-uso", .transcription, onV3)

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
      await capture("02i-motor-v3-baixando-ultra", .transcription, upgrading)
      upgrade?.cancel()

      // A transcrição na nuvem (ticket 34), no fim da seção: desligada (nas capturas acima), com o
      // aviso da primeira vez, ligada sem chave, e com a chave testada ou recusada.
      let asking = make()
      asking.model.setCloudTranscription(true)
      await capture("02j-nuvem-confirmando", .transcription, asking)
      let keyless = make()
      keyless.model.setCloudTranscription(true)
      keyless.model.confirmCloudTranscription()
      await capture("02k-nuvem-ligada-sem-chave", .transcription, keyless)
      let working = make(cloudKey: "chave-inventada")
      working.model.setCloudTranscription(true)
      working.model.confirmCloudTranscription()
      await working.model.cloud.testAccess()
      await capture("02l-nuvem-ligada-testada", .transcription, working)
      let rejected = make(cloudKey: "chave-inventada", cloudFailure: .unauthorized)
      await rejected.model.cloud.testAccess()
      await capture("02m-nuvem-desligada-chave-recusada", .transcription, rejected)

      // O **ouvido como** (ticket 37), com uma grafia que já é outro termo e por isso avisa.
      let heardAs = make()
      heardAs.model.termsText =
        "Auralink (ouvido como Or Link, Aura Link)\nQuixaba (ouvido como Quicha Ba, Auralink)\nBernardo Almeida"
      await capture("02n-termos-ouvido-como", .transcription, heardAs)

      // Arquivos: a pasta, o horário, **Manter áudio** e o exemplo.
      await capture("03-arquivos", .files, make())
      let chosen = make()
      chosen.model.destinationFolder = FileManager.default.homeDirectoryForCurrentUser
        .appending(path: "Documents/Projetos/Reuniões", directoryHint: .isDirectory)
      chosen.model.keepAudio = true
      chosen.model.timestamps = false
      await capture("03b-arquivos-pasta-escolhida", .files, chosen)
      let organizedExample = make()
      organizedExample.model.organizeWithClaude = true
      organizedExample.model.addSection("Riscos")
      organizedExample.navigation.filePreview = .organized
      await capture("03c-arquivos-exemplo-organizado", .files, organizedExample)

      // Organização (tickets 24, 21 e 29): desligada (o padrão desde a D20), ligada sem login, sem
      // o Claude Code, no modo API e com as orientações.
      await capture("04-organizacao", .organization, make())
      let loggedOut = make(claude: .loggedOut)
      loggedOut.model.organizeWithClaude = true
      await capture("04b-organizacao-claude-sem-login", .organization, loggedOut)
      let notFound = make(claude: .notFound)
      notFound.model.organizeWithClaude = false
      await capture("04c-organizacao-sem-claude-desligada", .organization, notFound)
      let noKey = make()
      noKey.model.organizationProvider = .api
      noKey.model.organizeWithClaude = true
      await capture("04d-organizacao-api-sem-chave", .organization, noKey)
      let tested = make(apiKey: "chave-inventada")
      tested.model.organizationProvider = .api
      tested.model.organizeWithClaude = true
      await tested.model.api.testConnection()
      await capture("04e-organizacao-api-testada", .organization, tested)
      let refused = make(apiKey: "chave-inventada", apiFailure: .unauthorized)
      refused.model.organizationProvider = .api
      refused.model.apiBaseURLText = "https://ia.empresa-inventada.com.br"
      await refused.model.api.testConnection()
      await capture("04f-organizacao-api-falha-avancadas", .organization, refused)

      let guided = make()
      guided.model.organizeWithClaude = true
      guided.model.guidanceText = "Destaque riscos e prazos.\nResumo em tópicos curtos."
      guided.model.addSection("Riscos")
      guided.model.addSection("Perguntas em aberto")
      await capture("04g-organizacao-com-orientacoes", .organization, guided)

      let full = make()
      full.model.organizeWithClaude = true
      for name in [
        "Riscos", "Perguntas em aberto", "Próximos passos por pessoa", "Objeções do cliente",
        "Orçamento",
      ] {
        full.model.addSection(name)
      }
      await capture("04h-organizacao-lista-cheia", .organization, full)

      let warned = make()
      warned.model.organizeWithClaude = true
      warned.model.guidanceText = String(
        repeating: "Registre cada prazo citado e quem ficou com ele. ", count: 32)
      warned.model.sectionDraft = "Resumo"
      warned.model.addDraftSection()
      await capture("04i-organizacao-avisos", .organization, warned)

      // A limpeza no Mac (ticket 42): ligada e sem o Apple Intelligence.
      let cleaning = make()
      cleaning.model.showsLocalCleanup = true
      await capture("04j-organizacao-limpeza-ligada", .organization, cleaning)
      await capture(
        "04k-organizacao-limpeza-indisponivel", .organization, make(cleanup: .unavailable))

      // Integrações: a ponte e o conector.
      await capture("05-integracoes-sem-ponte", .integrations, make())

      let linked = make(link: linkedLink(), home: "home-instalada")
      linked.integrations.install()
      await capture("05b-integracoes-instalada-e-vinculada", .integrations, linked)

      let broken = make(link: linkedLink(), home: "home-quebrada")
      broken.integrations.install()
      if let path = broken.integrations.installedPath {
        try? FileManager.default.removeItem(atPath: path)
      }
      await broken.integrations.test()
      await capture("05c-integracoes-com-falha", .integrations, broken)

      // O conector (ticket 22): sem o Claude Desktop, sem o comando claude e instalado nos dois.
      await capture(
        "05d-conector-sem-claude-desktop", .integrations,
        make(connector: claudeModel(home: "conector-sem-desktop", desktop: false)))
      let noCommand = claudeModel(home: "conector-sem-comando", command: false)
      await noCommand.installInCode()
      await capture("05e-conector-sem-comando-claude", .integrations, make(connector: noCommand))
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
      await capture("05f-conector-instalado", .integrations, make(connector: connected))
      await connected.remove()
      await capture("05g-conector-removido", .integrations, make(connector: connected))

      // De onde o app foi aberto (ticket 25): as capturas acima são de um app fora de /Applications.
      await capture(
        "05h-integracoes-em-aplicativos", .integrations,
        make(home: "home-aplicativos", appBundle: URL(filePath: "/Applications/Timbro.app")))
      await capture(
        "05i-integracoes-copia-isolada", .integrations,
        make(
          home: "home-isolada",
          appBundle: URL(filePath: "/private/var/folders/x/T/AppTranslocation/0/d/Timbro.app")))

      // A ponte no Chrome e no Chromium (ticket 20): os dois neste Mac, sem ponte; instalada em
      // todos; e um manifesto de outra origem no Chrome, com os outros registrados.
      let chromes = ["Google Chrome", "Chromium"]
      await capture(
        "05j-integracoes-chrome-sem-ponte", .integrations,
        make(home: "home-chrome", browsers: chromes))
      let everywhere = make(link: linkedLink(), home: "home-chrome-instalada", browsers: chromes)
      everywhere.integrations.install()
      // Um socket atendendo, para a captura mostrar o **Testar** que passa nos três.
      let server = BridgeServer(socketURL: root.appending(path: "ponte.sock"))
      try? server.start()
      await everywhere.integrations.test()
      server.stop()
      await capture("05k-integracoes-chrome-instalada", .integrations, everywhere)
      let foreignHome = root.appending(path: "home-chrome-alheio", directoryHint: .isDirectory)
      let foreignFolder = foreignHome.appending(
        path: "Library/Application Support/Google/Chrome/NativeMessagingHosts")
      try? FileManager.default.createDirectory(at: foreignFolder, withIntermediateDirectories: true)
      try? Data(#"{"name":"com.kauanbarateli.timbro","description":"Outra ponte"}"#.utf8).write(
        to: foreignFolder.appending(path: "com.kauanbarateli.timbro.json"))
      let partial = make(home: "home-chrome-alheio", browsers: ["Google Chrome"])
      partial.integrations.install()
      await capture("05l-integracoes-chrome-com-manifesto-alheio", .integrations, partial)

      await capture("06-sobre", .about, make())

      // A janela no tamanho padrão e no mínimo: a barra lateral continua.
      let standard = make()
      standard.model.organizeWithClaude = true
      await capture("07-janela-padrao", .organization, standard, whole: false)
      let small = make()
      small.makeWindowIfNeeded().setContentSize(NSSize(width: 300, height: 200))
      SettingsSnapshot.settle(0.2)
      await capture("07b-janela-minima", .integrations, small, whole: false)
    }
  }
#endif
