import SwiftUI
import TimbroKit

/// Configurações › Organização (D19): **Organizar com o Claude**, quem organiza — o Claude Code do
/// Mac ou a Messages API com uma chave (ticket 21) — e o que se pede a ele (ticket 29).
struct OrganizationPane: View {
  @Bindable var model: SettingsModel
  var navigation: SettingsNavigation

  var body: some View {
    Form {
      Section {
        SettingsToggle(
          title: "Organizar com o Claude", detail: model.organizationDetail,
          isOn: $model.organizeWithClaude)
      }
      providerSection
      GuidanceSections(model: model)
      Section {
        HStack(spacing: 12) {
          SettingsNote(text: "Veja o arquivo organizado, com as suas seções.")
          Button("Ver exemplo do arquivo") { navigation.showOrganizedExample() }
            .fixedSize()
        }
      }
    }
    .formStyle(.grouped)
  }

  private var providerSection: some View {
    Section {
      ChoiceRow(
        title: "Claude Code do Mac",
        detail: "Usa o login do seu plano do Claude, sem chave.",
        isSelected: model.organizationProvider == .claudeCode,
        choose: { model.organizationProvider = .claudeCode })
      ChoiceRow(
        title: "Chave da API da Anthropic",
        detail: "Para quem não usa o Claude Code. O uso é cobrado na conta da API.",
        isSelected: model.organizationProvider == .api,
        choose: { model.organizationProvider = .api })
      switch model.organizationProvider {
      case .claudeCode:
        StatusValue(label: "Estado", value: model.claudeCode.statusText, tint: claudeTint)
      case .api:
        APIFields(model: model, access: model.api)
      }
    } header: {
      Text("Quem organiza")
    }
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

/// O que o modo API pede: a chave, guardada no Keychain, o modelo, a URL nas opções avançadas e
/// **Testar conexão**. Cada pedaço é uma linha do grupo.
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
    LabeledContent("Chave") {
      HStack(spacing: 8) {
        SecureField(
          "Chave", text: $draft,
          prompt: SettingsPrompt.text(access.hasKey ? "Cole outra chave para trocar" : "sk-ant-…")
        )
        .labelsHidden()
        .textFieldStyle(.roundedBorder)
        .multilineTextAlignment(.leading)
        .accessibilityLabel("Chave da API")
        .onSubmit(save)
        Button("Salvar", action: save)
          .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
          .fixedSize()
      }
    }
    HStack(spacing: 12) {
      HStack(alignment: .firstTextBaseline, spacing: 6) {
        Circle()
          .fill(access.hasKey ? SettingsStyle.good : SettingsStyle.warning)
          .frame(width: 7, height: 7)
          .accessibilityHidden(true)
        SettingsNote(text: access.keyStatusText)
      }
      .accessibilityElement(children: .combine)
      if access.hasKey {
        Button("Remover chave") { access.removeKey() }
          .fixedSize()
      }
    }
    if let problem = access.keyProblem {
      SettingsNote(text: problem, kind: .warning)
    }
    LabeledContent {
      TextField(
        "Modelo", text: $model.apiModelText, prompt: SettingsPrompt.text(AnthropicAPI.defaultModel)
      )
      .settingsField(width: 200)
      .accessibilityLabel("Modelo")
    } label: {
      Text("Modelo")
      Text("Vazio usa o Claude Opus 5.5.")
    }
    advanced
    if let warning = model.apiFieldWarning {
      SettingsNote(text: SettingsCopy.relocated(warning), kind: .warning)
    }
    HStack(spacing: 12) {
      VStack(alignment: .leading, spacing: 2) {
        Text("Teste")
        HStack(alignment: .firstTextBaseline, spacing: 6) {
          Circle().fill(testTint).frame(width: 7, height: 7).accessibilityHidden(true)
          SettingsNote(text: access.testText)
        }
      }
      .accessibilityElement(children: .combine)
      Button("Testar conexão") {
        Task { await access.testConnection() }
      }
      .disabled(access.test == .running)
      .fixedSize()
    }
    SettingsNote(
      text:
        "Sai só o texto da reunião; o áudio fica no Mac. O teste também é cobrado na conta da API, uma fração de centavo."
    )
  }

  @ViewBuilder
  private var advanced: some View {
    Button {
      showsAdvanced.toggle()
    } label: {
      HStack(spacing: 6) {
        Image(systemName: showsAdvanced ? "chevron.down" : "chevron.right")
          .font(.caption.weight(.semibold))
          .foregroundStyle(.secondary)
          .frame(width: 10)
          .accessibilityHidden(true)
        Text("Opções avançadas")
        Spacer(minLength: 0)
      }
      .contentShape(.rect)
    }
    .buttonStyle(RowButtonStyle())
    .accessibilityLabel("Opções avançadas")
    .accessibilityValue(showsAdvanced ? "abertas" : "fechadas")
    if showsAdvanced {
      LabeledContent {
        TextField(
          "URL", text: $model.apiBaseURLText,
          prompt: SettingsPrompt.text(AnthropicAPI.defaultBaseURL)
        )
        .settingsField(width: 250)
        .accessibilityLabel("URL")
      } label: {
        Text("URL")
        Text("Vazia usa a da Anthropic. A chave vai para este endereço.")
      }
      if let warning = model.apiURLWarning {
        SettingsNote(text: warning, kind: .warning)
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
}

/// Textos do `TimbroKit` que ainda mandam para a antiga aba Arquivos: o campo **Chave** agora está
/// na mesma seção, acima. Quando o `TimbroKit` trocar o texto, isto não muda nada.
enum SettingsCopy {
  static func relocated(_ text: String) -> String {
    text.replacingOccurrences(of: ", em Arquivos", with: ", acima")
  }
}
