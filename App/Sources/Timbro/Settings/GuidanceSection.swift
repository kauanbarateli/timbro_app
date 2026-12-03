import SwiftUI
import TimbroKit

/// Configurações › Instruções, **Organização pelo Claude** (ticket 29): as orientações, as seções
/// extras com as sugestões e a prévia do `.md` organizado. Ligar a organização e escolher quem
/// organiza fica em Arquivos.
struct GuidanceSection: View {
  @Bindable var model: SettingsModel

  var body: some View {
    SettingsSection(
      title: "Organização pelo Claude",
      detail:
        "O que o Claude deve destacar nos arquivos organizados. Valem para as próximas reuniões. A que está gravando usa as de quando começou."
    ) {
      VStack(alignment: .leading, spacing: 18) {
        if !model.organizeWithClaude {
          Text("A organização está desligada. Ligue Organizar com o Claude em Arquivos para usar.")
            .font(.system(size: 11.5))
            .foregroundStyle(SettingsStyle.warning)
            .fixedSize(horizontal: false, vertical: true)
        }
        guidanceField
        extraSections
        preview
      }
    }
  }

  // MARK: Orientações

  private var guidanceField: some View {
    VStack(alignment: .leading, spacing: 6) {
      Subtitle("Orientações")
      TextEditor(text: $model.guidanceText)
        .font(.system(size: 12.5))
        .foregroundStyle(SettingsStyle.ink)
        .scrollContentBackground(.hidden)
        .padding(.horizontal, 6)
        .padding(.vertical, 7)
        .frame(height: 104)
        .overlay(alignment: .topLeading) {
          if model.guidanceText.isEmpty {
            // Os 5 pontos a mais na horizontal são a margem que o editor deixa antes do texto.
            Text("Por exemplo: Destaque riscos e prazos. Resumo em tópicos curtos.")
              .font(.system(size: 12.5))
              .foregroundStyle(SettingsStyle.secondaryText)
              .padding(.horizontal, 11)
              .padding(.vertical, 7)
              .allowsHitTesting(false)
              .accessibilityHidden(true)
          }
        }
        .settingsField()
        .accessibilityLabel("Orientações para o Claude")
        .accessibilityHint("Por exemplo: destaque riscos e prazos. Resumo em tópicos curtos.")
      HStack(alignment: .firstTextBaseline, spacing: 12) {
        if let warning = model.guidanceWarning {
          Text(warning)
            .foregroundStyle(SettingsStyle.warning)
            .fixedSize(horizontal: false, vertical: true)
        }
        Spacer(minLength: 0)
        Text(model.guidanceCountText)
          .monospacedDigit()
          .foregroundStyle(
            model.guidanceWarning == nil ? SettingsStyle.secondaryText : SettingsStyle.warning
          )
          .fixedSize()
      }
      .font(.system(size: 11))
    }
  }

  // MARK: Seções extras

  private var extraSections: some View {
    VStack(alignment: .leading, spacing: 8) {
      VStack(alignment: .leading, spacing: 2) {
        Subtitle("Seções extras")
        Text(
          "Saem no arquivo entre Tarefas e Transcrição, até \(OrganizationGuidance.maximumSections). Sem nada a dizer, a seção traz “\(OrganizedMeeting.ExtraSection.emptyBody)”"
        )
        .font(.system(size: 11.5))
        .foregroundStyle(SettingsStyle.secondaryText)
        .fixedSize(horizontal: false, vertical: true)
      }
      if !model.extraSections.isEmpty {
        SettingsCard(padding: 0) {
          VStack(spacing: 0) {
            ForEach(Array(model.extraSections.enumerated()), id: \.element) { index, name in
              if index > 0 {
                Rectangle().fill(SettingsStyle.cardStroke).frame(height: 1)
              }
              HStack(spacing: 12) {
                Text(name)
                  .font(.system(size: 12.5, weight: .medium))
                  .foregroundStyle(SettingsStyle.ink)
                Spacer(minLength: 0)
                SettingsButton(title: "Tirar") { model.removeSection(name) }
                  .accessibilityLabel("Tirar a seção \(name)")
              }
              .padding(.leading, 14)
              .padding(.trailing, 8)
              .padding(.vertical, 6)
            }
          }
        }
      }
      HStack(spacing: 8) {
        SettingsTextField(
          label: "Nome da seção extra", placeholder: "Nome de uma seção, como Orçamento",
          text: $model.sectionDraft
        )
        .onSubmit { model.addDraftSection() }
        SettingsButton(title: "Adicionar") { model.addDraftSection() }
          .disabled(model.sectionDraft.allSatisfy(\.isWhitespace))
      }
      .disabled(!model.canAddSection)
      if let problem = model.sectionProblem {
        Text(problem.message)
          .font(.system(size: 11.5))
          .foregroundStyle(SettingsStyle.warning)
          .fixedSize(horizontal: false, vertical: true)
      } else if !model.canAddSection {
        Text(OrganizationGuidance.SectionProblem.listFull.message)
          .font(.system(size: 11.5))
          .foregroundStyle(SettingsStyle.secondaryText)
      }
      if !model.suggestedSections.isEmpty {
        WrappingRow(spacing: 8) {
          ForEach(model.suggestedSections, id: \.self) { name in
            Button {
              model.addSection(name)
            } label: {
              HStack(spacing: 5) {
                Image(systemName: "plus").font(.system(size: 10, weight: .semibold))
                Text(name)
              }
            }
            .buttonStyle(SettingsButtonStyle())
            .accessibilityLabel("Adicionar a seção \(name)")
          }
        }
      }
    }
  }

  // MARK: Prévia

  private var preview: some View {
    VStack(alignment: .leading, spacing: 6) {
      Subtitle("Como o arquivo organizado fica")
      // O exemplo de arquivo é escuro nos dois temas (prancha 06), inteiro, sem rolagem própria.
      SettingsCard(padding: 0) {
        Text(model.organizedPreview.trimmingCharacters(in: .newlines))
          .font(.system(size: 11, design: .monospaced))
          .foregroundStyle(SettingsStyle.previewText)
          .textSelection(.enabled)
          .frame(maxWidth: .infinity, alignment: .leading)
          .fixedSize(horizontal: false, vertical: true)
          .padding(12)
      }
      .settingsDarkSurface()
    }
  }
}

/// O título de um campo dentro de um grupo.
private struct Subtitle: View {
  var text: String

  init(_ text: String) { self.text = text }

  var body: some View {
    Text(text)
      .font(.system(size: 12.5, weight: .medium))
      .foregroundStyle(SettingsStyle.ink)
      .accessibilityAddTraits(.isHeader)
  }
}

/// Os filhos lado a lado, passando para a linha de baixo quando não cabem.
nonisolated private struct WrappingRow: Layout {
  var spacing: CGFloat

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    arrange(subviews, width: proposal.width ?? .infinity).size
  }

  func placeSubviews(
    in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
  ) {
    for (subview, origin) in zip(subviews, arrange(subviews, width: bounds.width).origins) {
      subview.place(
        at: CGPoint(x: bounds.minX + origin.x, y: bounds.minY + origin.y), proposal: .unspecified)
    }
  }

  private func arrange(_ subviews: Subviews, width: CGFloat) -> (size: CGSize, origins: [CGPoint]) {
    var origins: [CGPoint] = []
    var next = CGPoint.zero
    var lineHeight: CGFloat = 0
    var widest: CGFloat = 0
    for subview in subviews {
      let size = subview.sizeThatFits(.unspecified)
      if next.x > 0, next.x + size.width > width {
        next = CGPoint(x: 0, y: next.y + lineHeight + spacing)
        lineHeight = 0
      }
      origins.append(next)
      widest = max(widest, next.x + size.width)
      lineHeight = max(lineHeight, size.height)
      next.x += size.width + spacing
    }
    return (CGSize(width: widest, height: next.y + lineHeight), origins)
  }
}
