import Foundation
import Testing

@testable import TimbroKit

@MainActor
@Suite("Configurações · o que a janela mostra e grava")
struct SettingsModelTests {
  private let store = TestDefaults()

  private func model() -> SettingsModel {
    SettingsModel(preferences: Preferences(defaults: store.defaults))
  }

  @Test("cada mudança vai para as preferências na hora, e um modelo novo a encontra")
  func changesPersist() {
    defer { store.cleanUp() }
    let first = model()
    first.destinationFolder = URL(filePath: "/Volumes/Trabalho/Atas", directoryHint: .isDirectory)
    first.keepAudio = true
    first.language = "en-US"
    first.ownName = "Kauan"
    first.termsText = "Timbro\nBernardo"
    first.timestamps = false

    let reopened = model()
    #expect(reopened.destinationFolder?.path == "/Volumes/Trabalho/Atas")
    #expect(reopened.keepAudio)
    #expect(reopened.language == "en-US")
    #expect(reopened.ownName == "Kauan")
    #expect(reopened.termsText == "Timbro\nBernardo")
    #expect(reopened.timestamps == false)
    #expect(
      Preferences(defaults: store.defaults).instructions
        == LocalInstructions(
          language: "en-US", ownName: "Kauan", terms: ["Timbro", "Bernardo"],
          format: MarkdownFormat(timestamps: false)))
  }

  @Test(
    "sem nada guardado: Documentos / Reuniões, áudio descartado, português e horário em cada fala")
  func startsWithTheDefaults() {
    defer { store.cleanUp() }
    let settings = model()
    #expect(settings.destinationFolder == nil)
    #expect(settings.effectiveDestination == Preferences.defaultDestination)
    #expect(settings.destinationLabel == FolderLabel.make(for: Preferences.defaultDestination))
    #expect(settings.keepAudio == false)
    #expect(settings.instructions == LocalInstructions())
    #expect(settings.languages == [LanguageChoice("pt-BR")])
  }

  @Test("o rótulo da pasta acompanha a escolha, e restaurar volta ao padrão")
  func folderLabel() {
    defer { store.cleanUp() }
    let settings = model()
    settings.destinationFolder = URL(
      filePath: "/Volumes/Trabalho/Atas", directoryHint: .isDirectory)
    #expect(settings.destinationLabel == "Trabalho / Atas")
    settings.restoreDefaultDestination()
    #expect(settings.destinationFolder == nil)
    #expect(Preferences(defaults: store.defaults).destinationFolder == nil)
  }

  @Test("a prévia com as instruções padrão é o Markdown do exemplo, como na seção 11")
  func defaultPreview() throws {
    defer { store.cleanUp() }
    #expect(try model().markdownPreview == (try golden("previa-padrao")))
    #expect(MarkdownPreview.fileName == "Reunião de 01-12-2026 14h03.md")
  }

  @Test("a prévia usa o nome próprio e tira o horário quando as instruções mandam")
  func previewFollowsTheInstructions() throws {
    defer { store.cleanUp() }
    let settings = model()
    settings.ownName = "  Kauan "
    settings.timestamps = false
    #expect(try settings.markdownPreview == (try golden("previa-com-nome-sem-horario")))
  }

  @Test("o idioma escolhido continua na lista mesmo que o motor não o ofereça")
  func chosenLanguageStaysListed() async {
    defer { store.cleanUp() }
    let settings = model()
    settings.language = "xx-XX"
    await settings.loadLanguages()
    #expect(settings.languages.contains(LanguageChoice("xx-XX")))
    #expect(settings.languages.contains(LanguageChoice("pt-BR")))
  }

  @Test("o nome do idioma sai em português, com a inicial maiúscula")
  func languageNames() {
    #expect(LanguageChoice("pt-BR").name == "Português (Brasil)")
    #expect(LanguageChoice("en-US").name.hasPrefix("Inglês"))
  }
}
