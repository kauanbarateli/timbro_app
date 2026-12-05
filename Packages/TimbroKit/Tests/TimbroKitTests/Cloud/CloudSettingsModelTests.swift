import Foundation
import Testing

@testable import TimbroKit

@MainActor
@Suite("Configurações: Transcrever na nuvem")
struct CloudSettingsModelTests {
  private let store = TestDefaults()

  private func model(vault: any APIKeyVault = MemoryAPIKeyVault()) -> SettingsModel {
    let preferences = Preferences(defaults: store.defaults)
    return SettingsModel(
      preferences: preferences,
      cloud: CloudAccessModel(preferences: preferences, vault: vault) { _ in
        throw CloudError.missingKey
      })
  }

  private var stored: Preferences { Preferences(defaults: store.defaults) }

  @Test("vem desligada, e o resto da janela diz o de sempre")
  func offByDefault() {
    defer { store.cleanUp() }
    let settings = model()

    #expect(!settings.transcribesInCloud)
    #expect(!settings.cloudConfirmationPending)
    #expect(settings.cloudWarning == nil)
    #expect(stored.cloudSettings == nil)
    #expect(
      settings.engineNote
        == "A transcrição roda neste Mac, e o áudio não sai dele. As mudanças valem a partir da próxima gravação."
    )
    #expect(settings.organizationDetail.hasSuffix("O áudio não sai do Mac."))
    #expect(settings.apiPrivacyNote.contains("o áudio fica no Mac"))
  }

  @Test("o aviso de privacidade diz o serviço, a região e que o áudio sai do Mac")
  func privacy() {
    defer { store.cleanUp() }
    let settings = model()

    #expect(settings.cloudPrivacyNote.contains("sai deste Mac"))
    #expect(settings.cloudPrivacyNote.contains("AssemblyAI, na União Europeia"))
    #expect(settings.cloudServiceName == "AssemblyAI · União Europeia")
    store.defaults.set("us", forKey: "processing.cloudRegion")
    #expect(settings.cloudPrivacyNote.contains("nos Estados Unidos"))
  }

  @Test("na primeira vez, ligar pede a confirmação e nada é gravado antes dela")
  func firstTimeAsks() {
    defer { store.cleanUp() }
    let settings = model()

    settings.setCloudTranscription(true)

    #expect(settings.cloudConfirmationPending)
    #expect(!settings.transcribesInCloud)
    #expect(!stored.transcribesInCloud)

    settings.confirmCloudTranscription()

    #expect(!settings.cloudConfirmationPending)
    #expect(settings.transcribesInCloud)
    #expect(stored.transcribesInCloud)
    #expect(stored.cloudPrivacyConfirmed)
    // A janela reaberta encontra ligada.
    #expect(model().transcribesInCloud)
  }

  @Test("Agora não deixa desligada, e a próxima vez pergunta de novo")
  func cancel() {
    defer { store.cleanUp() }
    let settings = model()
    settings.setCloudTranscription(true)

    settings.cancelCloudTranscription()
    settings.confirmCloudTranscription()

    #expect(!settings.transcribesInCloud)
    #expect(!stored.cloudPrivacyConfirmed)
    settings.setCloudTranscription(true)
    #expect(settings.cloudConfirmationPending)
  }

  @Test("depois de confirmada uma vez, desligar e ligar não pergunta de novo")
  func askedOnce() {
    defer { store.cleanUp() }
    let settings = model()
    settings.setCloudTranscription(true)
    settings.confirmCloudTranscription()

    settings.setCloudTranscription(false)
    #expect(!stored.transcribesInCloud)
    settings.setCloudTranscription(true)

    #expect(!settings.cloudConfirmationPending)
    #expect(stored.transcribesInCloud)
  }

  @Test("ligada sem chave, avisa; com ela, não")
  func missingKey() {
    defer { store.cleanUp() }
    stored.cloudPrivacyConfirmed = true
    let settings = model()
    settings.setCloudTranscription(true)

    #expect(settings.cloudWarning == "Sem chave, o motor deste Mac faz o texto e o painel avisa.")

    settings.cloud.saveKey("chave-de-teste")
    #expect(settings.cloudWarning == nil)
  }

  @Test(
    "ligada, o motor vira reserva, o idioma e os termos chegam à nuvem, e a organização não mente")
  func notesWhenOn() {
    defer { store.cleanUp() }
    stored.cloudPrivacyConfirmed = true
    let settings = model()
    settings.setCloudTranscription(true)

    #expect(settings.engineNote.contains("reserva"))
    #expect(settings.languageIsUsed)
    #expect(
      settings.termsNote.contains(
        "O motor da Apple não usa esta lista para reconhecer; a nuvem usa."))
    #expect(!settings.organizationDetail.contains("O áudio não sai do Mac"))
    #expect(settings.organizationDetail.hasSuffix("A organização não envia o áudio."))
    #expect(!settings.apiPrivacyNote.contains("o áudio fica no Mac"))
  }

  @Test("o custo diz de quem é a chave e conta as duas faixas")
  func cost() {
    defer { store.cleanUp() }
    #expect(model().cloudCostNote.contains("sua conta em assemblyai.com"))
    #expect(model().cloudCostNote.contains("duas faixas"))
  }
}
