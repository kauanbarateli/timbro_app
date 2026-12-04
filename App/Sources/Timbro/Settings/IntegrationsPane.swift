import AppKit
import SwiftUI
import TimbroKit

/// Configurações › Integrações: a extensão do navegador (a ponte, em cada navegador, com
/// **Instalar ponte**, **Testar** e **Remover**) e o conector do Claude.
struct IntegrationsPane: View {
  var model: IntegrationsModel

  var body: some View {
    Form {
      extensionSection
      ConnectorSection(model: model.claude)
    }
    .formStyle(.grouped)
    .onAppear {
      model.refresh()
      model.claude.refresh()
    }
    // A instalação no Claude Desktop termina lá: ao voltar, a janela relê.
    .onReceive(
      NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)
    ) { _ in model.claude.refresh() }
  }

  private var extensionSection: some View {
    Section {
      ForEach(model.browsers) { bridge in
        StatusValue(
          label: "Ponte no \(bridge.browser.displayName)", value: bridge.summary,
          tint: bridgeTint(bridge.status))
      }
      StatusValue(
        label: "Extensão", value: model.extensionLine,
        tint: model.extensionIsConnected ? SettingsStyle.good : SettingsStyle.neutral)
      StatusValue(
        label: "Vínculo", value: model.linkLine,
        tint: model.link.presence == .none ? SettingsStyle.neutral : SettingsStyle.good)

      if let advice = model.placeAdvice {
        PlaceNotice(text: advice)
      }

      HStack(spacing: 8) {
        Button("Instalar ponte") { model.install() }
          .buttonStyle(.borderedProminent)
          .disabled(!model.canInstall)
        Button(model.isTesting ? "Testando…" : "Testar") {
          Task { await model.test() }
        }
        .disabled(!model.canTest)
        Button("Remover") { model.remove() }
          .disabled(!model.canRemove)
        Spacer(minLength: 0)
      }

      if let message = model.message {
        SettingsNote(text: message.text, kind: message.isError ? .error : .success)
      }
      if !model.checks.isEmpty {
        VStack(alignment: .leading, spacing: 5) {
          ForEach(model.checks) { check in CheckLine(check: check) }
        }
      }
    } header: {
      Text("Extensão do navegador")
    } footer: {
      Text(
        "Liga o Timbro ao Google Meet, no Firefox, no Chrome e no Chromium, para ler nomes e legendas."
      )
    }
  }

  private func bridgeTint(_ status: BridgeInstaller.Status) -> Color {
    switch status {
    case .installed: SettingsStyle.good
    case .installedElsewhere, .developmentCopy, .broken, .foreign: SettingsStyle.warning
    case .notInstalled: SettingsStyle.neutral
    }
  }
}

/// O conector MCP para o Claude (ticket 22): o estado no Claude Desktop e no Claude Code e os
/// botões de instalar e remover.
private struct ConnectorSection: View {
  var model: ClaudeConnectorModel

  var body: some View {
    Section {
      StatusValue(label: "Claude Desktop", value: model.desktop.summary, tint: desktopTint)
      StatusValue(label: "Claude Code", value: model.code.summary, tint: codeTint)

      WrappingRow {
        Button("Instalar no Claude Desktop") {
          Task { await model.installInDesktop() }
        }
        .disabled(!model.canInstallDesktop)
        Button("Instalar no Claude Code") {
          Task { await model.installInCode() }
        }
        .disabled(!model.canInstallCode)
        Button("Remover") { Task { await model.remove() } }
          .disabled(!model.canRemove)
          .accessibilityLabel("Remover o conector do Claude")
      }

      if let command = model.manualCommand {
        HStack(alignment: .center, spacing: 8) {
          Text(command)
            .font(.system(.callout, design: .monospaced))
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
          Button("Copiar comando") { model.copyManualCommand() }
            .fixedSize()
        }
      }

      if let message = model.message {
        SettingsNote(text: message.text, kind: message.isError ? .error : .success)
      }
    } header: {
      Text("Conector do Claude")
    } footer: {
      Text(
        "O Claude Desktop e o Claude Code listam, leem e buscam as reuniões da pasta dos arquivos, sem mudá-las. O texto de uma reunião só vai para o Claude quando um pedido seu o lê."
      )
    }
  }

  private var desktopTint: Color {
    switch model.desktop {
    case .installed: SettingsStyle.good
    case .outdated, .broken: SettingsStyle.warning
    case .appMissing, .notInstalled: SettingsStyle.neutral
    }
  }

  private var codeTint: Color {
    switch model.code {
    case .installed: SettingsStyle.good
    case .outdated, .installedElsewhere, .broken, .foreign: SettingsStyle.warning
    case .notInstalled: SettingsStyle.neutral
    }
  }
}

/// O app está fora de Aplicativos: mova-o antes de instalar a ponte (ticket 25).
private struct PlaceNotice: View {
  var text: String

  var body: some View {
    HStack(alignment: .firstTextBaseline, spacing: 8) {
      Image(systemName: "exclamationmark.triangle.fill")
        .foregroundStyle(SettingsStyle.warning)
        .accessibilityHidden(true)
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
        .font(.caption.weight(.bold))
        .foregroundStyle(check.passed ? SettingsStyle.good : SettingsStyle.bad)
        .frame(width: 12)
        .accessibilityLabel(check.passed ? "Passou" : "Falhou")
      Text("\(check.name): \(check.detail)")
        .font(.caption)
        .foregroundStyle(.secondary)
        .lineLimit(2)
        .truncationMode(.middle)
        .fixedSize(horizontal: false, vertical: true)
    }
  }
}
