import AppKit
import SwiftUI
import TimbroKit

/// Configurações › Integrações: a extensão do navegador (a ponte, em cada navegador, com
/// **Instalar ponte**, **Testar** e **Remover**) e o conector do Claude.
struct IntegrationsPane: View {
  var model: IntegrationsModel

  var body: some View {
    SettingsPage(.integrations, subtitle: "Ligue o Timbro ao navegador e ao Claude.") {
      extensionGroup
      SettingsDivider()
      ConnectorGroup(model: model.claude)
    }
    .onAppear {
      model.refresh()
      model.claude.refresh()
    }
    // A instalação no Claude Desktop termina lá: ao voltar, a janela relê.
    .onReceive(
      NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)
    ) { _ in model.claude.refresh() }
  }

  private var extensionGroup: some View {
    SettingsGroup(
      title: "Extensão do navegador",
      detail:
        "Liga o Timbro ao Google Meet, no Firefox, no Chrome e no Chromium, para ler nomes e legendas."
    ) {
      SettingsList {
        ForEach(model.browsers) { bridge in
          StatusRow(
            label: "Ponte no \(bridge.browser.displayName)", value: bridge.summary,
            tone: bridgeTone(bridge.status))
        }
        StatusRow(
          label: "Extensão", value: model.extensionLine,
          tone: model.extensionIsConnected ? .good : .neutral)
        StatusRow(
          label: "Vínculo", value: model.linkLine,
          tone: model.link.presence == .none ? .neutral : .good)
      }

      if let advice = model.placeAdvice {
        PlaceNotice(text: advice)
      }

      WrappingRow {
        Button("Instalar ponte") { model.install() }
          .buttonStyle(.settingsPrimary)
          .disabled(!model.canInstall)
        Button(model.isTesting ? "Testando…" : "Testar") {
          Task { await model.test() }
        }
        .buttonStyle(.settings)
        .disabled(!model.canTest)
        Button("Remover") { model.remove() }
          .buttonStyle(.settings)
          .disabled(!model.canRemove)
      }

      if let message = model.message {
        MessageLine(text: message.text, isError: message.isError)
      }
      if !model.checks.isEmpty {
        VStack(alignment: .leading, spacing: 6) {
          ForEach(model.checks) { check in CheckLine(check: check) }
        }
      }
    }
  }

  private func bridgeTone(_ status: BridgeInstaller.Status) -> StatusTone {
    switch status {
    case .installed: .good
    case .installedElsewhere, .developmentCopy, .broken, .foreign: .warning
    case .notInstalled: .neutral
    }
  }
}

/// O conector MCP para o Claude (ticket 22): o estado no Claude Desktop e no Claude Code e os
/// botões de instalar e remover.
private struct ConnectorGroup: View {
  var model: ClaudeConnectorModel

  var body: some View {
    SettingsGroup(
      title: "Conector do Claude",
      detail:
        "O Claude Desktop e o Claude Code listam, leem e buscam as reuniões da pasta dos arquivos, sem mudá-las. O texto de uma reunião só vai para o Claude quando um pedido seu o lê."
    ) {
      SettingsList {
        StatusRow(label: "Claude Desktop", value: model.desktop.summary, tone: desktopTone)
        StatusRow(label: "Claude Code", value: model.code.summary, tone: codeTone)
      }

      WrappingRow {
        Button("Instalar no Claude Desktop") {
          Task { await model.installInDesktop() }
        }
        .buttonStyle(.settingsPrimary)
        .disabled(!model.canInstallDesktop)
        Button("Instalar no Claude Code") {
          Task { await model.installInCode() }
        }
        .buttonStyle(.settings)
        .disabled(!model.canInstallCode)
        Button("Remover") { Task { await model.remove() } }
          .buttonStyle(.settings)
          .disabled(!model.canRemove)
          .accessibilityLabel("Remover o conector do Claude")
      }

      if let command = model.manualCommand {
        VStack(alignment: .leading, spacing: 8) {
          Text(command)
            .font(.system(size: 11.5, design: .monospaced))
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .settingsFieldBox(isFocused: false)
          Button("Copiar comando") { model.copyManualCommand() }
            .buttonStyle(.settings)
        }
      }

      if let message = model.message {
        MessageLine(text: message.text, isError: message.isError)
      }
    }
  }

  private var desktopTone: StatusTone {
    switch model.desktop {
    case .installed: .good
    case .outdated, .broken: .warning
    case .appMissing, .notInstalled: .neutral
    }
  }

  private var codeTone: StatusTone {
    switch model.code {
    case .installed: .good
    case .outdated, .installedElsewhere, .broken, .foreign: .warning
    case .notInstalled: .neutral
    }
  }
}

/// O resultado de um botão: o ✓ com o que aconteceu, ou o erro.
private struct MessageLine: View {
  var text: String
  var isError: Bool

  var body: some View {
    if isError {
      HStack(alignment: .firstTextBaseline, spacing: 6) {
        StatusMark(tone: .bad)
        SettingsNote(text: text, kind: .error)
      }
      .accessibilityElement(children: .combine)
    } else {
      SettingsConfirmation(text: text)
    }
  }
}

/// O app está fora de Aplicativos: mova-o antes de instalar a ponte (ticket 25).
private struct PlaceNotice: View {
  var text: String

  var body: some View {
    HStack(alignment: .firstTextBaseline, spacing: 8) {
      StatusMark(tone: .warning)
      SettingsNote(text: text)
    }
    .accessibilityElement(children: .combine)
  }
}

private struct CheckLine: View {
  var check: BridgeInstaller.Check

  var body: some View {
    HStack(alignment: .firstTextBaseline, spacing: 6) {
      Image(systemName: check.passed ? "checkmark" : "xmark")
        .font(.system(size: 10, weight: .bold))
        .foregroundStyle(check.passed ? SettingsStyle.ink : SettingsStyle.bad)
        .frame(width: 13)
        .accessibilityLabel(check.passed ? "Passou" : "Falhou")
      Text("\(check.name): \(check.detail)")
        .font(.system(size: 11.5))
        .foregroundStyle(SettingsStyle.secondaryText)
        .lineLimit(2)
        .truncationMode(.middle)
        .fixedSize(horizontal: false, vertical: true)
    }
  }
}
