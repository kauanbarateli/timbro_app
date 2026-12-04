import SwiftUI
import TimbroKit

/// Configurações › Organização, o que se pede ao Claude (ticket 29): as **Orientações** e as
/// **Seções extras**, com as sugestões. O exemplo do arquivo organizado fica em Arquivos.
struct GuidanceSections: View {
  @Bindable var model: SettingsModel

  var body: some View {
    guidance
    extraSections
  }

  // MARK: Orientações

  private var guidance: some View {
    Section {
      TextEditor(text: $model.guidanceText)
        .font(.body)
        .lineSpacing(2)
        .scrollContentBackground(.hidden)
        .frame(height: 104)
        .overlay(alignment: .topLeading) {
          if model.guidanceText.isEmpty {
            // Os 5 pontos na horizontal são a margem que o editor deixa antes do texto.
            Text("Por exemplo: Destaque riscos e prazos. Resumo em tópicos curtos.")
              .foregroundStyle(.tertiary)
              .padding(.horizontal, 5)
              .allowsHitTesting(false)
              .accessibilityHidden(true)
          }
        }
        .accessibilityLabel("Orientações para o Claude")
        .accessibilityHint("Por exemplo: destaque riscos e prazos. Resumo em tópicos curtos.")
      HStack(alignment: .firstTextBaseline, spacing: 12) {
        if let warning = model.guidanceWarning {
          SettingsNote(text: SettingsCopy.relocated(warning), kind: .warning)
        }
        Spacer(minLength: 0)
        Text(model.guidanceCountText)
          .font(.callout.monospacedDigit())
          .foregroundStyle(
            model.guidanceWarning == nil ? Color.secondary : SettingsStyle.warningText
          )
          .fixedSize()
      }
    } header: {
      Text("Orientações")
    } footer: {
      Text(
        "O que o Claude deve destacar no arquivo organizado. Vale a partir da próxima gravação."
          + (model.organizeWithClaude ? "" : " Só com Organizar com o Claude ligado."))
    }
  }

  // MARK: Seções extras

  private var extraSections: some View {
    Section {
      ForEach(model.extraSections, id: \.self) { name in
        HStack(spacing: 12) {
          Text(name)
          Spacer(minLength: 0)
          Button("Tirar") { model.removeSection(name) }
            .accessibilityLabel("Tirar a seção \(name)")
        }
      }
      HStack(spacing: 8) {
        TextField(
          "Nome da seção extra", text: $model.sectionDraft,
          prompt: SettingsPrompt.text("Por exemplo: Orçamento")
        )
        .labelsHidden()
        .textFieldStyle(.roundedBorder)
        .accessibilityLabel("Nome da seção extra")
        .onSubmit { model.addDraftSection() }
        Button("Adicionar") { model.addDraftSection() }
          .disabled(model.sectionDraft.allSatisfy(\.isWhitespace))
          .fixedSize()
      }
      .disabled(!model.canAddSection)
      if let problem = model.sectionProblem {
        SettingsNote(text: SettingsCopy.relocated(problem.message), kind: .warning)
      } else if !model.canAddSection {
        SettingsNote(text: OrganizationGuidance.SectionProblem.listFull.message)
      }
      if !model.suggestedSections.isEmpty {
        WrappingRow {
          ForEach(model.suggestedSections, id: \.self) { name in
            Button {
              model.addSection(name)
            } label: {
              Label(name, systemImage: "plus")
            }
            .accessibilityLabel("Adicionar a seção \(name)")
          }
        }
      }
    } header: {
      Text("Seções extras")
    } footer: {
      Text(
        "Até \(OrganizationGuidance.maximumSections), no arquivo entre Tarefas e Transcrição. Sem nada a dizer, a seção traz “\(OrganizedMeeting.ExtraSection.emptyBody)”"
      )
    }
  }
}
