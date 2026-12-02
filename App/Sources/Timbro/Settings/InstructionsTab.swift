import SwiftUI
import TimbroKit

/// Configurações › Instruções, do modo Local: idioma, nome próprio, nomes e termos preferidos e
/// formato. Cada gravação congela uma cópia no manifesto ao começar.
struct InstructionsTab: View {
  @Bindable var model: SettingsModel

  var body: some View {
    VStack(alignment: .leading, spacing: 20) {
      VStack(alignment: .leading, spacing: 5) {
        HStack(spacing: 8) {
          Text("Modo Local")
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(.white)
          SettingsPill(text: "Ativo", tint: SettingsStyle.good)
        }
        Text("A transcrição roda neste Mac. As instruções valem a partir da próxima gravação.")
          .font(.system(size: 11.5))
          .foregroundStyle(Palette.secondaryText)
      }

      SettingsSection(title: "Idioma", detail: "O idioma em que as pessoas falam nas reuniões.") {
        Picker("Idioma", selection: $model.language) {
          ForEach(model.languages) { language in
            Text(language.name).tag(language.identifier)
          }
        }
        .labelsHidden()
        .pickerStyle(.menu)
        .fixedSize()
      }

      SettingsSection(title: "Seu nome", detail: "Como você aparece no Markdown. Vazio usa Você.") {
        SettingsTextField(label: "Seu nome", placeholder: "Você", text: $model.ownName)
      }

      SettingsSection(
        title: "Nomes e termos preferidos",
        detail: "Um por linha: pessoas, empresas e termos que o motor deve preferir ao reconhecer."
      ) {
        TextEditor(text: $model.termsText)
          .font(.system(size: 12.5))
          .foregroundStyle(.white)
          .scrollContentBackground(.hidden)
          .scrollIndicators(.never)
          .padding(.horizontal, 6)
          .padding(.vertical, 6)
          .frame(height: 92)
          .background(Palette.control, in: .rect(cornerRadius: Metrics.Panel.controlRadius))
          .accessibilityLabel("Nomes e termos preferidos")
      }

      SettingsSection(title: "Formato") {
        SettingsCard {
          SettingsToggleRow(
            title: "Horário em cada fala",
            detail: "Começa cada fala com o horário da gravação, como 00:02:13 · Você.",
            isOn: $model.timestamps)
        }
      }
    }
    .task { await model.loadLanguages() }
  }
}
