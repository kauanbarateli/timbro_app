import SwiftUI
import TimbroKit

/// Configurações › Organização (D19): **Organizar com o Claude**, quem organiza — o Claude Code do
/// Mac ou a Messages API com uma chave (ticket 21) — e o que se pede a ele (ticket 29).
struct OrganizationPane: View {
  @Bindable var model: SettingsModel
  var navigation: SettingsNavigation

  var body: some View {
    SettingsPage(
      .organization, subtitle: "Diga se o Claude organiza suas reuniões e o que ele destaca."
    ) {
      SettingsToggle(
        title: "Organizar com o Claude", detail: model.organizationDetail,
        isOn: $model.organizeWithClaude)
      SettingsDivider()
      providerGroup
      SettingsDivider()
      GuidanceSections(model: model)
      SettingsDivider()
      HStack(spacing: 12) {
        SettingsNote(text: "Veja o arquivo organizado, com as suas seções.")
        Button("Ver exemplo do arquivo") { navigation.showOrganizedExample() }
          .buttonStyle(.settings)
          .fixedSize()
      }
    }
  }

  private var providerGroup: some View {
    SettingsGroup(title: "Quem organiza") {
      SettingsSegments(
        label: "Quem organiza",
        options: [(.claudeCode, "Claude Code do Mac"), (.api, "Chave da API da Anthropic")],
        selection: $model.organizationProvider)
      SettingsNote(text: providerDetail)
      switch model.organizationProvider {
      case .claudeCode:
        StatusRow(label: "Estado", value: model.claudeCode.statusText, tone: claudeTone)
      case .api:
        APIFields(model: model, access: model.api)
          .padding(.top, 6)
      }
    }
  }

  /// O que a escolha marcada precisa.
  private var providerDetail: String {
    switch model.organizationProvider {
    case .claudeCode: "Usa o login do seu plano do Claude, sem chave."
    case .api: "Para quem não usa o Claude Code. O uso é cobrado na conta da API."
    }
  }

  private var claudeTone: StatusTone {
    switch model.claudeCode.status {
    case .ready: .good
    case .loggedOut, .unknown: .warning
    case .notFound: .bad
    case nil: .neutral
    }
  }
}

/// O que o modo API pede (prancha 07): a chave, guardada no Keychain, o modelo, a URL nas opções
/// avançadas e **Testar conexão**, com o ✓ ao lado.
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
    VStack(alignment: .leading, spacing: 16) {
      keyField
      modelField
      advanced
      if let warning = model.apiFieldWarning {
        SettingsNote(text: SettingsCopy.relocated(warning), kind: .warning)
      }
      test
      SettingsNote(
        text:
          "Sai só o texto da reunião; o áudio fica no Mac. O teste também é cobrado na conta da API, uma fração de centavo."
      )
    }
  }

  private var keyField: some View {
    LabeledField(label: "Chave") {
      HStack(spacing: 8) {
        SettingsTextField(
          label: "Chave da API",
          prompt: access.hasKey ? "Cole outra chave para trocar" : "sk-ant-…", text: $draft,
          isSecure: true, onSubmit: save)
        Button("Salvar", action: save)
          .buttonStyle(.settings)
          .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
          .fixedSize()
      }
      HStack(spacing: 12) {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
          StatusMark(tone: access.hasKey ? .good : .warning)
          SettingsNote(text: access.keyStatusText)
        }
        .accessibilityElement(children: .combine)
        if access.hasKey {
          Button("Remover chave") { access.removeKey() }
            .buttonStyle(.settingsSmall)
            .fixedSize()
        }
      }
      if let problem = access.keyProblem {
        SettingsNote(text: problem, kind: .warning)
      }
    }
  }

  private var modelField: some View {
    LabeledField(label: "Modelo") {
      SettingsTextField(
        label: "Modelo", prompt: AnthropicAPI.defaultModel, text: $model.apiModelText)
      SettingsNote(text: "Vazio usa o Claude Opus 5.5.")
    }
  }

  @ViewBuilder
  private var advanced: some View {
    Button {
      showsAdvanced.toggle()
    } label: {
      HStack(spacing: 6) {
        Image(systemName: showsAdvanced ? "chevron.down" : "chevron.right")
          .font(.system(size: 10, weight: .semibold))
          .foregroundStyle(SettingsStyle.secondaryText)
          .frame(width: 10)
          .accessibilityHidden(true)
        Text("Opções avançadas").font(.system(size: 12, weight: .medium))
      }
      .contentShape(.rect)
    }
    .buttonStyle(RowButtonStyle())
    .accessibilityLabel("Opções avançadas")
    .accessibilityValue(showsAdvanced ? "abertas" : "fechadas")
    if showsAdvanced {
      LabeledField(label: "URL") {
        SettingsTextField(
          label: "URL", prompt: AnthropicAPI.defaultBaseURL, text: $model.apiBaseURLText)
        SettingsNote(text: "Vazia usa a da Anthropic. A chave vai para este endereço.")
        if let warning = model.apiURLWarning {
          SettingsNote(text: warning, kind: .warning)
        }
      }
    }
  }

  /// O resultado do teste à esquerda e o botão principal à direita, como na prancha.
  private var test: some View {
    HStack(spacing: 12) {
      HStack(alignment: .firstTextBaseline, spacing: 6) {
        StatusMark(tone: testTone)
        SettingsNote(text: access.testText)
      }
      .accessibilityElement(children: .combine)
      .accessibilityLabel("Teste: \(access.testText)")
      Button("Testar conexão") {
        Task { await access.testConnection() }
      }
      .buttonStyle(.settingsPrimary)
      .disabled(access.test == .running)
      .fixedSize()
    }
  }

  private func save() {
    if access.saveKey(draft) { draft = "" }
  }

  private var testTone: StatusTone {
    switch access.test {
    case .idle, .running: .neutral
    case .succeeded: .good
    case .failed: .bad
    }
  }
}

/// Um campo com o nome acima.
private struct LabeledField<Content: View>: View {
  var label: String
  @ViewBuilder var content: Content

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(label)
        .font(.system(size: 12, weight: .medium))
        // O campo diz o próprio nome ao VoiceOver.
        .accessibilityHidden(true)
      content
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}

/// Textos do `TimbroKit` que ainda mandam para a antiga aba Arquivos: o campo **Chave** agora está
/// na mesma seção, acima. Quando o `TimbroKit` trocar o texto, isto não muda nada.
enum SettingsCopy {
  static func relocated(_ text: String) -> String {
    text.replacingOccurrences(of: ", em Arquivos", with: ", acima")
  }
}
