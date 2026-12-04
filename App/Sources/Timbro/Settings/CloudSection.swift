import SwiftUI
import TimbroKit

/// Configurações › Transcrição › Transcrição na nuvem (ticket 34): o interruptor, com o aviso de
/// privacidade junto dele e a confirmação na primeira vez, o serviço e a chave, guardada no
/// Keychain, com **Testar** e **Remover**. Desligada por padrão.
struct CloudSection: View {
  var model: SettingsModel
  /// O que está sendo digitado. Sai daqui direto para o cofre e o campo se esvazia: a chave guardada
  /// nunca volta para a tela.
  @State private var draft = ""

  private var access: CloudAccessModel { model.cloud }

  var body: some View {
    SettingsGroup(title: "Transcrição na nuvem", note: model.cloudCostNote) {
      VStack(alignment: .leading, spacing: 14) {
        SettingsToggle(
          title: "Transcrever na nuvem", detail: model.cloudToggleDetail, isOn: isOn)
        HStack(alignment: .firstTextBaseline, spacing: 6) {
          StatusMark(tone: .warning)
          SettingsNote(text: model.cloudPrivacyNote)
        }
        .accessibilityElement(children: .combine)
        if model.cloudConfirmationPending {
          confirmation
        }
        if let warning = model.cloudWarning {
          SettingsNote(text: warning, kind: .warning)
        }
        SettingsList {
          StatusRow(label: "Serviço", value: model.cloudServiceName, tone: .neutral)
        }
        keyField
        test
      }
    }
  }

  /// O interruptor segue o que vale: enquanto a confirmação está aberta, ele continua desligado.
  private var isOn: Binding<Bool> {
    Binding(get: { model.transcribesInCloud }, set: { model.setCloudTranscription($0) })
  }

  /// Na primeira vez: o que vai acontecer com o áudio, e a pessoa diz se liga.
  private var confirmation: some View {
    VStack(alignment: .leading, spacing: 10) {
      Text("O áudio vai sair deste Mac")
        .font(.system(size: 13, weight: .semibold))
        .accessibilityAddTraits(.isHeader)
      SettingsNote(text: model.cloudConfirmationText)
      HStack(spacing: 8) {
        Button("Ligar a nuvem") { model.confirmCloudTranscription() }
          .buttonStyle(.settingsPrimary)
          .fixedSize()
        Button("Agora não") { model.cancelCloudTranscription() }
          .buttonStyle(.settings)
          .fixedSize()
      }
    }
    .padding(14)
    .background(SettingsStyle.selected, in: .rect(cornerRadius: SettingsStyle.choiceRadius))
    .overlay {
      RoundedRectangle(cornerRadius: SettingsStyle.choiceRadius)
        .strokeBorder(SettingsStyle.selectionStroke)
        .allowsHitTesting(false)
    }
    .accessibilityElement(children: .contain)
    .accessibilityLabel("Confirmação da transcrição na nuvem")
  }

  private var keyField: some View {
    LabeledField(label: "Chave") {
      HStack(spacing: 8) {
        SettingsTextField(
          label: "Chave da AssemblyAI",
          prompt: access.hasKey ? "Cole outra chave para trocar" : "Cole a chave", text: $draft,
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

  private var test: some View {
    HStack(spacing: 12) {
      HStack(alignment: .firstTextBaseline, spacing: 6) {
        StatusMark(tone: testTone)
        SettingsNote(text: access.testText)
      }
      .accessibilityElement(children: .combine)
      .accessibilityLabel("Teste da nuvem: \(access.testText)")
      Button("Testar") {
        Task { await access.testAccess() }
      }
      .buttonStyle(.settings)
      .disabled(access.test == .running)
      .fixedSize()
      .accessibilityLabel("Testar a chave da AssemblyAI")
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
