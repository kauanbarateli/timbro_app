import SwiftUI
import TimbroKit

/// Configurações › Organização, o que se pede ao Claude (ticket 29): as **Orientações** e as
/// **Seções extras**, com as sugestões. O exemplo do arquivo organizado fica em Arquivos.
struct GuidanceSections: View {
  @Bindable var model: SettingsModel

  var body: some View {
    guidance
    SettingsDivider()
    extraSections
  }

  // MARK: Orientações

  private var guidance: some View {
    SettingsGroup(
      title: "Orientações",
      detail: "O que o Claude deve destacar no arquivo organizado.",
      note: "Vale a partir da próxima gravação."
        + (model.organizeWithClaude ? "" : " Só com Organizar com o Claude ligado.")
    ) {
      SettingsTextArea(
        label: "Orientações para o Claude",
        hint: "Por exemplo: destaque riscos e prazos. Resumo em tópicos curtos.",
        prompt: "Por exemplo: Destaque riscos e prazos. Resumo em tópicos curtos.",
        text: $model.guidanceText, height: 112)
      HStack(alignment: .firstTextBaseline, spacing: 12) {
        if let warning = model.guidanceWarning {
          SettingsNote(text: SettingsCopy.relocated(warning), kind: .warning)
        }
        Spacer(minLength: 0)
        Text(model.guidanceCountText)
          .font(.system(size: 12).monospacedDigit())
          .foregroundStyle(
            model.guidanceWarning == nil ? SettingsStyle.secondaryText : SettingsStyle.warningText
          )
          .fixedSize()
      }
    }
  }

  // MARK: Seções extras

  private var extraSections: some View {
    SettingsGroup(
      title: "Seções extras",
      detail:
        "Até \(OrganizationGuidance.maximumSections), no arquivo entre Tarefas e Transcrição. Sem nada a dizer, a seção traz “\(OrganizedMeeting.ExtraSection.emptyBody)”"
    ) {
      if !model.extraSections.isEmpty {
        SettingsList {
          ForEach(model.extraSections, id: \.self) { name in
            HStack(spacing: 12) {
              Text(name)
              Spacer(minLength: 0)
              Button("Tirar") { model.removeSection(name) }
                .buttonStyle(.settingsSmall)
                .accessibilityLabel("Tirar a seção \(name)")
            }
            .padding(.vertical, 6)
          }
        }
      }
      HStack(spacing: 8) {
        SettingsTextField(
          label: "Nome da seção extra", prompt: "Por exemplo: Orçamento", text: $model.sectionDraft,
          onSubmit: { model.addDraftSection() })
        Button("Adicionar") { model.addDraftSection() }
          .buttonStyle(.settings)
          .disabled(model.sectionDraft.allSatisfy(\.isWhitespace))
          .fixedSize()
      }
      .disabled(!model.canAddSection)
      .opacity(model.canAddSection ? 1 : 0.5)
      if let problem = model.sectionProblem {
        SettingsNote(text: SettingsCopy.relocated(problem.message), kind: .warning)
      } else if !model.canAddSection {
        SettingsNote(text: OrganizationGuidance.SectionProblem.listFull.message)
      }
      if !model.suggestedSections.isEmpty {
        WrappingRow(spacing: 6) {
          ForEach(model.suggestedSections, id: \.self) { name in
            Button {
              model.addSection(name)
            } label: {
              Label(name, systemImage: "plus")
                .labelStyle(.titleAndIcon)
            }
            .buttonStyle(.settingsSmall)
            .accessibilityLabel("Adicionar a seção \(name)")
          }
        }
      }
    }
  }
}
