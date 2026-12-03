import SwiftUI
import TimbroKit

/// Configurações › Arquivos, **Organizar com o Claude** (D19): o interruptor, quem organiza — o
/// Claude Code do Mac ou a Messages API com uma chave (ticket 21) — e o que cada um pede.
struct OrganizationSection: View {
  @Bindable var model: SettingsModel

  var body: some View {
    SettingsSection(title: "Organização") {
      SettingsCard(padding: 0) {
        VStack(alignment: .leading, spacing: 0) {
          SettingsToggleRow(
            title: "Organizar com o Claude", detail: model.organizationDetail,
            isOn: $model.organizeWithClaude
          )
          .padding(14)
          divider
          ProviderRow(
            title: "Claude Code do Mac",
            detail: "Usa o login do seu plano do Claude, sem chave.",
            isSelected: model.organizationProvider == .claudeCode
          ) { model.organizationProvider = .claudeCode }
          divider
          ProviderRow(
            title: "Chave da API da Anthropic",
            detail: "Para quem não usa o Claude Code. O uso é cobrado na conta da API.",
            isSelected: model.organizationProvider == .api
          ) { model.organizationProvider = .api }
          divider
          Group {
            switch model.organizationProvider {
            case .claudeCode:
              StatusRow(label: "Estado", value: model.claudeCode.statusText, tint: claudeTint)
            case .api:
              APIFields(model: model, access: model.api)
            }
          }
          .padding(14)
        }
      }
    }
  }

  private var divider: some View {
    Rectangle().fill(SettingsStyle.hairline).frame(height: 1)
  }

  private var claudeTint: Color {
    switch model.claudeCode.status {
    case .ready: SettingsStyle.good
    case .loggedOut, .unknown: SettingsStyle.warning
    case .notFound: SettingsStyle.bad
    case nil: SettingsStyle.neutral
    }
  }
}

/// Uma linha da escolha de quem organiza: o círculo de seleção, o nome e a explicação, como a
/// escolha do motor em Instruções.
private struct ProviderRow: View {
  var title: String
  var detail: String
  var isSelected: Bool
  var choose: () -> Void

  var body: some View {
    Button(action: choose) {
      HStack(alignment: .top, spacing: 12) {
        ZStack {
          Circle().strokeBorder(
            isSelected ? SettingsStyle.ink : SettingsStyle.secondaryText, lineWidth: 1.5)
          if isSelected { Circle().fill(SettingsStyle.ink).padding(4) }
        }
        .frame(width: 16, height: 16)
        .padding(.top, 1)
        .accessibilityHidden(true)
        VStack(alignment: .leading, spacing: 2) {
          Text(title)
            .font(.system(size: 12.5, weight: .medium))
            .foregroundStyle(SettingsStyle.ink)
          Text(detail)
            .font(.system(size: 11.5))
            .foregroundStyle(SettingsStyle.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
        }
        Spacer(minLength: 0)
      }
      .contentShape(.rect)
      .padding(14)
    }
    .buttonStyle(SettingsRowButtonStyle())
    .accessibilityLabel(title)
    .accessibilityHint(detail)
    .accessibilityAddTraits(isSelected ? .isSelected : [])
  }
}

/// O que o modo API pede: a chave, guardada no Keychain, o modelo, a URL nas opções avançadas e
/// **Testar conexão**.
private struct APIFields: View {
  @Bindable var model: SettingsModel
  var access: APIAccessModel
  /// O que está sendo digitado. Sai daqui direto para o cofre e o campo se esvazia: a chave guardada
  /// nunca volta para a tela.
  @State private var draft = ""
  @State private var showsAdvanced: Bool

  init(model: SettingsModel, access: APIAccessModel) {
    self.model = model
    self.access = access
    _showsAdvanced = State(initialValue: !model.apiBaseURLText.isEmpty)
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      keyField
      VStack(alignment: .leading, spacing: 5) {
        fieldTitle("Modelo")
        SettingsTextField(
          label: "Modelo", placeholder: AnthropicAPI.defaultModel, text: $model.apiModelText)
        caption("Vazio usa o Claude Opus 5.5.")
      }
      advanced
      if let warning = model.apiFieldWarning { notice(warning) }
      HStack(alignment: .center, spacing: 12) {
        StatusRow(label: "Teste", value: access.testText, tint: testTint)
        SettingsButton(title: "Testar conexão") {
          Task { await access.testConnection() }
        }
        .disabled(access.test == .running)
      }
      caption(
        "Sai só o texto da reunião; o áudio fica no Mac. O uso é cobrado na conta da API, inclusive o do teste, uma fração de centavo."
      )
    }
  }

  private var keyField: some View {
    VStack(alignment: .leading, spacing: 5) {
      fieldTitle("Chave")
      HStack(spacing: 8) {
        SecureField(
          "Chave", text: $draft,
          prompt: Text(access.hasKey ? "Cole outra chave para trocar" : "sk-ant-…")
            .foregroundStyle(SettingsStyle.secondaryText)
        )
        .textFieldStyle(.plain)
        .font(.system(size: 12.5))
        .foregroundStyle(SettingsStyle.ink)
        .padding(.horizontal, 10)
        .frame(height: 30)
        .settingsField()
        .accessibilityLabel("Chave da API")
        .onSubmit(save)
        SettingsButton(title: "Salvar", kind: .primary, action: save)
          .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
      }
      HStack(spacing: 12) {
        StatusRow(
          label: "Guardada", value: access.keyStatusText,
          tint: access.hasKey ? SettingsStyle.good : SettingsStyle.warning)
        if access.hasKey {
          SettingsButton(title: "Remover chave") { access.removeKey() }
        }
      }
      if let problem = access.keyProblem { notice(problem) }
    }
  }

  private var advanced: some View {
    VStack(alignment: .leading, spacing: 8) {
      Button {
        showsAdvanced.toggle()
      } label: {
        HStack(spacing: 6) {
          Image(systemName: showsAdvanced ? "chevron.down" : "chevron.right")
            .font(.system(size: 9, weight: .semibold))
            .frame(width: 10)
            .accessibilityHidden(true)
          Text("Opções avançadas").font(.system(size: 12, weight: .medium))
        }
        .foregroundStyle(SettingsStyle.secondaryText)
        .contentShape(.rect)
      }
      .buttonStyle(SettingsRowButtonStyle())
      .accessibilityLabel("Opções avançadas")
      .accessibilityValue(showsAdvanced ? "abertas" : "fechadas")
      if showsAdvanced {
        VStack(alignment: .leading, spacing: 5) {
          fieldTitle("URL")
          SettingsTextField(
            label: "URL", placeholder: AnthropicAPI.defaultBaseURL, text: $model.apiBaseURLText)
          if let warning = model.apiURLWarning {
            notice(warning)
          } else {
            caption("Vazia usa a da Anthropic. A chave vai para este endereço.")
          }
        }
      }
    }
  }

  private func save() {
    if access.saveKey(draft) { draft = "" }
  }

  private var testTint: Color {
    switch access.test {
    case .idle, .running: SettingsStyle.neutral
    case .succeeded: SettingsStyle.good
    case .failed: SettingsStyle.bad
    }
  }

  private func fieldTitle(_ text: String) -> some View {
    Text(text)
      .font(.system(size: 12, weight: .medium))
      .foregroundStyle(SettingsStyle.ink)
      .accessibilityHidden(true)
  }

  private func caption(_ text: String) -> some View {
    Text(text)
      .font(.system(size: 11.5))
      .foregroundStyle(SettingsStyle.secondaryText)
      .fixedSize(horizontal: false, vertical: true)
  }

  private func notice(_ text: String) -> some View {
    Text(text)
      .font(.system(size: 11.5))
      .foregroundStyle(SettingsStyle.warning)
      .fixedSize(horizontal: false, vertical: true)
  }
}
