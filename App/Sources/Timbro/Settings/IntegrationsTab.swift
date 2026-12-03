import AppKit
import SwiftUI
import TimbroKit

/// Configurações › Integrações: os modos de processamento (só o Local transcreve no piloto), o
/// bloco **Harness**, com o conector para o Claude, e o bloco **Extensão do navegador**, com o
/// estado da ponte em cada navegador e as ações **Instalar ponte**, **Testar** e **Remover**.
struct IntegrationsTab: View {
  var model: IntegrationsModel
  /// A pasta que o conector lê, como a aba **Arquivos** a mostra.
  var destinationLabel: String

  var body: some View {
    VStack(alignment: .leading, spacing: 22) {
      SettingsSection(
        title: "Modo de processamento", detail: "Onde a reunião é processada."
      ) {
        SettingsCard(padding: 0) {
          VStack(spacing: 0) {
            ModeRow(
              name: "Local", detail: "Transcreve neste Mac. O áudio não sai do computador.",
              isActive: true)
            Divider().overlay(SettingsStyle.hairline)
            ModeRow(
              name: "API",
              detail: "Organiza o texto com a sua chave da Anthropic. O áudio não sai do Mac.",
              pill: .init(text: "Em Arquivos"))
            Divider().overlay(SettingsStyle.hairline)
            ModeRow(
              name: "Harness", detail: "O Claude lê as reuniões salvas por um conector neste Mac.",
              pill: .init(text: model.claude.summary.text, tint: harnessTint))
          }
        }
      }

      HarnessSection(model: model.claude, destinationLabel: destinationLabel)

      SettingsSection(
        title: "Extensão do navegador",
        detail:
          "Liga o Timbro ao Google Meet, no Firefox, no Chrome e no Chromium, para ler nomes e legendas."
      ) {
        SettingsCard {
          VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
              Text("Ponte")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(SettingsStyle.ink)
                .accessibilityAddTraits(.isHeader)
              ForEach(model.browsers) { bridge in
                StatusRow(
                  label: bridge.browser.displayName, value: bridge.summary,
                  tint: bridgeTint(bridge.status), labelWidth: Self.labelWidth)
              }
              Divider().overlay(SettingsStyle.hairline)
              StatusRow(
                label: "Extensão", value: model.extensionLine,
                tint: model.extensionIsConnected ? SettingsStyle.good : SettingsStyle.neutral,
                labelWidth: Self.labelWidth)
              StatusRow(
                label: "Vínculo", value: model.linkLine,
                tint: model.link.presence == .none ? SettingsStyle.neutral : SettingsStyle.good,
                labelWidth: Self.labelWidth)
            }

            if let advice = model.placeAdvice {
              PlaceNotice(text: advice)
            }

            HStack(spacing: 8) {
              SettingsButton(title: "Instalar ponte", kind: .primary) { model.install() }
                .disabled(!model.canInstall)
              SettingsButton(title: model.isTesting ? "Testando…" : "Testar") {
                Task { await model.test() }
              }
              .disabled(!model.canTest)
              SettingsButton(title: "Remover") { model.remove() }
                .disabled(!model.canRemove)
              Spacer(minLength: 0)
            }

            if let message = model.message {
              Text(message.text)
                .font(.system(size: 11.5))
                .foregroundStyle(message.isError ? SettingsStyle.bad : SettingsStyle.good)
                .fixedSize(horizontal: false, vertical: true)
            }
            if !model.checks.isEmpty {
              VStack(alignment: .leading, spacing: 5) {
                ForEach(model.checks) { check in CheckLine(check: check) }
              }
            }
          }
        }
      }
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

  private var harnessTint: Color {
    switch model.claude.summary {
    case .connected: SettingsStyle.good
    case .needsAttention: SettingsStyle.warning
    case .notInstalled: SettingsStyle.secondaryText
    }
  }

  private static let labelWidth: CGFloat = 72

  private func bridgeTint(_ status: BridgeInstaller.Status) -> Color {
    switch status {
    case .installed: SettingsStyle.good
    case .installedElsewhere, .developmentCopy, .broken, .foreign: SettingsStyle.warning
    case .notInstalled: SettingsStyle.neutral
    }
  }
}

private struct ModeRow: View {
  struct Pill {
    var text: String
    var tint = SettingsStyle.secondaryText
  }

  var name: String
  var detail: String
  var isActive = false
  var pill = Pill(text: "Ativo", tint: SettingsStyle.good)

  var body: some View {
    HStack(spacing: 12) {
      Image(systemName: isActive ? "checkmark.circle.fill" : "circle")
        .font(.system(size: 15))
        .foregroundStyle(isActive ? SettingsStyle.ink : SettingsStyle.neutral)
        .accessibilityHidden(true)
      VStack(alignment: .leading, spacing: 2) {
        Text(name)
          .font(.system(size: 12.5, weight: .medium))
          .foregroundStyle(isActive ? SettingsStyle.ink : SettingsStyle.secondaryText)
        Text(detail)
          .font(.system(size: 11.5))
          .foregroundStyle(SettingsStyle.secondaryText)
      }
      Spacer(minLength: 8)
      SettingsPill(text: pill.text, tint: pill.tint)
    }
    .padding(.horizontal, 14)
    .padding(.vertical, 11)
    .accessibilityElement(children: .combine)
  }
}

/// O conector MCP para o Claude (ticket 22): o estado no Claude Desktop e no Claude Code e os
/// botões de instalar e remover.
private struct HarnessSection: View {
  var model: ClaudeConnectorModel
  var destinationLabel: String

  var body: some View {
    SettingsSection(
      title: "Harness: conector para o Claude",
      detail: "O Claude Desktop e o Claude Code listam, leem e buscam as reuniões salvas, sem "
        + "poder mudá-las. Por aqui, o texto de uma reunião só vai para o Claude quando um pedido "
        + "seu o lê."
    ) {
      SettingsCard {
        VStack(alignment: .leading, spacing: 12) {
          VStack(alignment: .leading, spacing: 8) {
            StatusRow(
              label: "Claude Desktop", value: model.desktop.summary, tint: desktopTint,
              labelWidth: 96)
            StatusRow(
              label: "Claude Code", value: model.code.summary, tint: codeTint, labelWidth: 96)
            StatusRow(
              label: "Pasta lida", value: destinationLabel, tint: SettingsStyle.neutral,
              labelWidth: 96)
          }

          HStack(spacing: 8) {
            SettingsButton(title: "Instalar no Claude Desktop", kind: .primary) {
              Task { await model.installInDesktop() }
            }
            .disabled(!model.canInstallDesktop)
            SettingsButton(title: "Instalar no Claude Code") {
              Task { await model.installInCode() }
            }
            .disabled(!model.canInstallCode)
            SettingsButton(title: "Remover") { Task { await model.remove() } }
              .disabled(!model.canRemove)
              .accessibilityLabel("Remover o conector do Claude")
            Spacer(minLength: 0)
          }

          if let command = model.manualCommand {
            HStack(alignment: .center, spacing: 8) {
              Text(command)
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(SettingsStyle.ink)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .settingsField()
              SettingsButton(title: "Copiar comando") { model.copyManualCommand() }
            }
          }

          if let message = model.message {
            Text(message.text)
              .font(.system(size: 11.5))
              .foregroundStyle(message.isError ? SettingsStyle.bad : SettingsStyle.good)
              .fixedSize(horizontal: false, vertical: true)
          }
        }
      }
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
        .font(.system(size: 11.5))
        .foregroundStyle(SettingsStyle.warning)
        .accessibilityHidden(true)
      Text(text)
        .font(.system(size: 11.5))
        .foregroundStyle(SettingsStyle.secondaryText)
        .fixedSize(horizontal: false, vertical: true)
    }
    .accessibilityElement(children: .combine)
  }
}

private struct CheckLine: View {
  var check: BridgeInstaller.Check

  var body: some View {
    HStack(alignment: .firstTextBaseline, spacing: 6) {
      Image(systemName: check.passed ? "checkmark" : "xmark")
        .font(.system(size: 9.5, weight: .bold))
        .foregroundStyle(check.passed ? SettingsStyle.good : SettingsStyle.bad)
        .frame(width: 12)
        .accessibilityLabel(check.passed ? "Passou" : "Falhou")
      Text("\(check.name): \(check.detail)")
        .font(.system(size: 11))
        .foregroundStyle(SettingsStyle.secondaryText)
        .lineLimit(2)
        .truncationMode(.middle)
        .fixedSize(horizontal: false, vertical: true)
    }
  }
}
