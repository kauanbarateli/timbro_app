import Foundation
import Testing

@testable import TimbroKit

/// Configurações › Instruções, **Organização pelo Claude** (ticket 29): o que a janela guarda,
/// recusa, sugere e mostra na prévia.
@MainActor
@Suite("Configurações · organização pelo Claude")
struct SettingsGuidanceTests {
  private let store = TestDefaults()

  private func model() -> SettingsModel {
    SettingsModel(
      preferences: Preferences(defaults: store.defaults),
      parakeetModel: ModelInstallation(isInstalled: { false }, installer: { _ in }))
  }

  private var stored: LocalInstructions { Preferences(defaults: store.defaults).instructions }

  @Test("as orientações e as seções ficam, e mudar outro campo não as apaga")
  func changesPersist() {
    defer { store.cleanUp() }
    let first = model()
    first.guidanceText = "Destaque riscos e prazos."
    #expect(first.addSection("Riscos"))
    #expect(first.addSection("  Custos "))
    first.ownName = "Kauan"
    first.timestamps = false

    #expect(stored.guidance == "Destaque riscos e prazos.")
    #expect(stored.extraSections == ["Riscos", "Custos"])
    let reopened = model()
    #expect(reopened.guidanceText == "Destaque riscos e prazos.")
    #expect(reopened.extraSections == ["Riscos", "Custos"])
    #expect(reopened.instructions == stored)

    reopened.removeSection("Riscos")
    #expect(model().extraSections == ["Custos"])
  }

  @Test("um nome recusado não entra e diz por quê; digitar de novo tira o aviso")
  func refusedDraft() {
    defer { store.cleanUp() }
    let settings = model()
    settings.sectionDraft = "resumo"

    settings.addDraftSection()

    #expect(settings.extraSections.isEmpty)
    #expect(settings.sectionProblem == .fixedTitle)
    #expect(settings.sectionDraft == "resumo")
    settings.sectionDraft = "Resumo do cliente"
    #expect(settings.sectionProblem == nil)

    settings.addDraftSection()
    #expect(settings.extraSections == ["Resumo do cliente"])
    #expect(settings.sectionDraft.isEmpty)
    #expect(settings.sectionProblem == nil)

    // O campo vazio não é erro: Return nele não faz nada.
    settings.addDraftSection()
    #expect(settings.sectionProblem == nil)
  }

  @Test("as sugestões somem quando entram, e a lista cheia não oferece nem aceita mais")
  func suggestions() {
    defer { store.cleanUp() }
    let settings = model()
    #expect(
      settings.suggestedSections == [
        "Riscos", "Perguntas em aberto", "Próximos passos por pessoa", "Objeções do cliente",
      ])

    settings.sectionDraft = "riscos"
    settings.addDraftSection()
    #expect(!settings.suggestedSections.contains("Riscos"))

    for name in ["Perguntas em aberto", "Custos", "Prazos", "Sexta"] {
      #expect(settings.addSection(name))
    }
    #expect(!settings.canAddSection)
    #expect(settings.suggestedSections.isEmpty)
    #expect(!settings.addSection("Mais uma"))
    #expect(settings.sectionProblem == .listFull)

    settings.removeSection("Sexta")
    #expect(settings.canAddSection)
    #expect(settings.sectionProblem == nil)
    #expect(
      settings.suggestedSections == ["Próximos passos por pessoa", "Objeções do cliente"])
  }

  @Test("as orientações avisam quando passam do limite ou parecem uma chave")
  func guidanceWarnings() {
    defer { store.cleanUp() }
    let settings = model()
    #expect(settings.guidanceWarning == nil)
    #expect(settings.guidanceCountText == "0 de 1.500 caracteres")

    settings.guidanceText = String(repeating: "a", count: 1_612)
    #expect(settings.guidanceWarning == "Só os primeiros 1.500 caracteres vão ao Claude.")
    #expect(settings.guidanceCountText == "1.612 de 1.500 caracteres")

    settings.guidanceText = "chave sk-ant-api03-colada"
    #expect(
      settings.guidanceWarning
        == "Isso parece uma chave, e as orientações não são guardadas. Cole a chave no campo "
        + "Chave, em Arquivos.")
    #expect(stored.guidance.isEmpty)
    #expect(settings.guidanceText == "chave sk-ant-api03-colada")
  }

  @Test("a prévia mostra o .md organizado com as seções extras entre Tarefas e Transcrição")
  func preview() throws {
    defer { store.cleanUp() }
    let settings = model()
    #expect(settings.organizedPreview.hasPrefix("# "))
    #expect(!settings.organizedPreview.contains("## Riscos"))

    settings.addSection("Riscos")
    settings.addSection("Orçamento do cliente")
    settings.ownName = "Kauan"

    let preview = settings.organizedPreview
    let order = try [
      "## Resumo", "## Tarefas", "## Riscos", "## Orçamento do cliente",
      "## Transcrição",
    ].map { try #require(preview.range(of: $0)).lowerBound }
    #expect(order == order.sorted())
    #expect(preview.contains("- Aqui entra o que a reunião trouxer sobre o assunto."))
    #expect(preview.contains("· Kauan**"))
    #expect(!preview.contains("organizado: true"))

    settings.timestamps = false
    #expect(!settings.organizedPreview.contains("00:02:13"))
  }
}
