import Foundation
import Testing

@testable import TimbroKit

@MainActor
@Suite("Configurações · o que a janela mostra e grava")
struct SettingsModelTests {
  private let store = TestDefaults()

  private func model(parakeetInstalled: Bool = false, parakeetV3: Bool = false) -> SettingsModel {
    SettingsModel(
      preferences: Preferences(defaults: store.defaults),
      parakeetModel: ModelInstallation(
        isInstalled: { parakeetInstalled }, installer: { _ in }, hasPrevious: { parakeetV3 }))
  }

  @Test("cada mudança vai para as preferências na hora, e um modelo novo a encontra")
  func changesPersist() {
    defer { store.cleanUp() }
    let first = model()
    first.destinationFolder = URL(filePath: "/Volumes/Trabalho/Atas", directoryHint: .isDirectory)
    first.keepAudio = true
    first.organizeWithClaude = true
    first.language = "en-US"
    first.ownName = "Kauan"
    first.termsText = "Timbro\nBernardo"
    first.timestamps = false

    let reopened = model()
    #expect(reopened.destinationFolder?.path == "/Volumes/Trabalho/Atas")
    #expect(reopened.keepAudio)
    #expect(reopened.organizeWithClaude)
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

  @Test("o campo dos termos avisa quando uma grafia é palavra comum e não troca nada")
  func commonWordWarning() {
    defer { store.cleanUp() }
    let settings = model()
    settings.termsText = "Auralink (ouvido como Or Link)"
    #expect(settings.termsWarning == nil)

    settings.termsText = "Caracará (ouvido como cara)"
    #expect(settings.termsWarning == "“cara” é uma palavra comum e não troca nada.")
  }

  @Test(
    "sem nada guardado: Documentos / Reuniões, áudio descartado, organização desligada, português e horário em cada fala"
  )
  func startsWithTheDefaults() {
    defer { store.cleanUp() }
    let settings = model()
    #expect(settings.destinationFolder == nil)
    #expect(settings.effectiveDestination == Preferences.defaultDestination)
    #expect(settings.destinationLabel == FolderLabel.make(for: Preferences.defaultDestination))
    #expect(settings.keepAudio == false)
    #expect(settings.organizeWithClaude == false)
    #expect(settings.instructions == LocalInstructions())
    #expect(settings.languages == [LanguageChoice("pt-BR")])
  }

  @Test("a escolha de quem organiza, o modelo e a URL ficam; uma chave colada neles, não")
  func apiChoicePersists() {
    defer { store.cleanUp() }
    let first = model()
    #expect(first.organizationProvider == .claudeCode)
    #expect(first.apiModelText == "")
    first.organizationProvider = .api
    first.apiModelText = "claude-sonnet-5-5"
    first.apiBaseURLText = "https://proxy.empresa.com"

    let reopened = model()
    #expect(reopened.organizationProvider == .api)
    #expect(reopened.apiModelText == "claude-sonnet-5-5")
    #expect(reopened.apiBaseURLText == "https://proxy.empresa.com")
    #expect(reopened.apiFieldWarning == nil)

    reopened.apiModelText = "sk-ant-api03-colada"
    #expect(reopened.apiFieldWarning == "Isso parece uma chave. Cole a chave no campo Chave.")
    #expect(Preferences(defaults: store.defaults).apiModel == "")
    #expect(model().apiModelText == "")
  }

  @Test("o texto ao lado de Organizar com o Claude diz para onde o texto vai")
  func organizationDetail() {
    defer { store.cleanUp() }
    let settings = model()
    #expect(settings.organizationDetail.contains("ao Claude Code deste Mac"))
    #expect(settings.organizationDetail.hasSuffix("O áudio não sai do Mac."))

    settings.organizationProvider = .api

    #expect(settings.organizationDetail.contains("à API da Anthropic, com a sua chave"))
    #expect(settings.organizationDetail.hasSuffix("O áudio não sai do Mac."))

    // Com outro endereço, a frase não promete a Anthropic.
    settings.apiBaseURLText = "https://proxy.empresa.com"

    #expect(settings.organizationDetail.contains("ao endereço da sua URL, com a sua chave"))
    #expect(!settings.organizationDetail.contains("Anthropic"))
  }

  @Test("uma URL que não serve é dita na hora; vazia ou https, não")
  func apiURLWarning() {
    defer { store.cleanUp() }
    let settings = model()
    #expect(settings.apiURLWarning == nil)
    settings.apiBaseURLText = "http://api.anthropic.com"
    #expect(
      settings.apiURLWarning
        == "Esta URL não vale. Use um endereço https, sem usuário nem parâmetros.")
    settings.apiBaseURLText = "https://proxy.empresa.com"
    #expect(settings.apiURLWarning == nil)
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

  // MARK: Motor de transcrição (ticket 23)

  @Test("sem o modelo baixado, o Parakeet não é escolhível e nada muda")
  func parakeetNeedsTheModel() {
    defer { store.cleanUp() }
    let settings = model(parakeetInstalled: false)
    #expect(settings.engine == .apple)
    #expect(settings.canChoose(.apple))
    #expect(!settings.canChoose(.parakeet))

    #expect(settings.chooseEngine(.parakeet) == false)
    #expect(settings.engine == .apple)
    #expect(Preferences(defaults: store.defaults).instructions.engine == .apple)
  }

  @Test(
    "com o modelo baixado, escolher o Parakeet vale na hora, fica guardado e entra nas instruções")
  func chooseParakeet() {
    defer { store.cleanUp() }
    let settings = model(parakeetInstalled: true)
    #expect(settings.canChoose(.parakeet))

    #expect(settings.chooseEngine(.parakeet))
    #expect(settings.engine == .parakeet)
    #expect(settings.instructions.engine == .parakeet)
    #expect(Preferences(defaults: store.defaults).instructions.engine == .parakeet)
    #expect(model(parakeetInstalled: true).engine == .parakeet)

    #expect(settings.chooseEngine(.apple))
    #expect(Preferences(defaults: store.defaults).instructions.engine == .apple)
  }

  @Test("mexer em outro campo não desfaz o motor escolhido")
  func otherFieldsKeepTheEngine() {
    defer { store.cleanUp() }
    let settings = model(parakeetInstalled: true)
    settings.chooseEngine(.parakeet)
    settings.language = "en-US"
    settings.ownName = "Kauan"
    #expect(Preferences(defaults: store.defaults).instructions.engine == .parakeet)
  }

  @Test("com o Parakeet escolhido e o modelo sumido, a janela avisa que sai pela Apple")
  func fallsBackWhenTheModelVanished() {
    defer { store.cleanUp() }
    let first = model(parakeetInstalled: true)
    first.chooseEngine(.parakeet)
    #expect(!first.engineFallsBackToApple)

    // O app reabre e o modelo não está mais no disco.
    let reopened = model(parakeetInstalled: false)
    #expect(reopened.engine == .parakeet)
    #expect(reopened.engineFallsBackToApple)
  }

  @Test(
    "com só o v3, o Parakeet segue escolhível e sem aviso de Apple, e os termos não chegam a ele")
  func previousParakeetStaysChoosable() {
    defer { store.cleanUp() }
    let settings = model(parakeetV3: true)
    #expect(settings.canChoose(.parakeet))
    #expect(settings.chooseEngine(.parakeet))
    #expect(!settings.engineFallsBackToApple)
    #expect(!settings.termsReachEngine)
    #expect(settings.termsNote.contains("O Parakeet v3 não usa esta lista"))
    settings.chooseEngine(.apple)
    #expect(!settings.termsReachEngine)
    #expect(settings.termsNote.contains("O motor da Apple não usa esta lista"))
  }

  @Test("só o Ultra usa os termos para reconhecer: nem a Apple, nem ela quando assume")
  func termsReachOnlyUltra() {
    defer { store.cleanUp() }
    let settings = model(parakeetInstalled: true)
    #expect(!settings.termsReachEngine)
    #expect(
      settings.termsNote.hasPrefix(
        "Um por linha: pessoas, empresas e termos. O motor da Apple não usa esta lista para "
          + "reconhecer; o Parakeet Ultra usa."))

    settings.chooseEngine(.parakeet)
    #expect(settings.termsReachEngine)
    #expect(
      settings.termsNote.hasPrefix(
        "Um por linha: pessoas, empresas e termos que o motor deve preferir ao reconhecer."))

    // O modelo sumiu: quem transcreve é a Apple.
    let vanished = model(parakeetInstalled: false)
    #expect(vanished.engineFallsBackToApple)
    #expect(!vanished.termsReachEngine)
    #expect(vanished.termsNote.contains("O motor da Apple não usa esta lista"))
  }
}
