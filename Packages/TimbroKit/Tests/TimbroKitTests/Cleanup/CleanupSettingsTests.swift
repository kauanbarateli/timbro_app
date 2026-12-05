import Foundation
import Testing

@testable import TimbroKit

/// Um modelo com a disponibilidade que o teste quer; não limpa nada.
private struct StillModel: CleanupModel {
  var status = CleanupAvailability.available

  func availability(for locale: Locale) -> CleanupAvailability {
    status == .available && locale.language.languageCode?.identifier != "pt"
      ? .languageUnsupported : status
  }

  func clean(_ text: String) async throws -> String { text }
}

/// **Limpar a transcrição no Mac** em Configurações › Organização (ticket 42).
@MainActor
@Suite("Configurações: limpeza no Mac")
struct CleanupSettingsTests {
  private let store = TestDefaults()

  private func model(
    _ cleanup: CleanupAvailability = .available, claude: Bool = false
  ) -> SettingsModel {
    let model = SettingsModel(
      preferences: Preferences(defaults: store.defaults),
      cleanupModel: StillModel(status: cleanup))
    model.organizeWithClaude = claude
    return model
  }

  @Test("vem desligada, e ligar fica gravado e entra nas instruções da próxima gravação")
  func switchingOn() {
    defer { store.cleanUp() }
    let first = model()
    #expect(!first.localCleanup)
    #expect(first.canUseLocalCleanup)
    #expect(!first.instructions.localCleanup)

    first.showsLocalCleanup = true

    #expect(first.localCleanup)
    #expect(first.instructions.localCleanup)
    #expect(model().showsLocalCleanup)
    #expect(model().instructions.localCleanup)
  }

  @Test("com o Claude organizando, não se liga, e a linha diz por quê")
  func claudeOrganizes() {
    defer { store.cleanUp() }
    let settings = model()
    settings.showsLocalCleanup = true

    settings.organizeWithClaude = true

    #expect(!settings.canUseLocalCleanup)
    #expect(!settings.showsLocalCleanup)
    #expect(settings.localCleanupDetail == "Com o Claude organizando, a limpeza já vem dele.")
    // A escolha fica guardada: desligando o Claude, ela volta.
    settings.organizeWithClaude = false
    #expect(settings.showsLocalCleanup)
  }

  @Test(
    "sem o modelo, fica desligada e explicada",
    arguments: [
      CleanupAvailability.intelligenceOff, .deviceNotEligible, .modelNotReady,
      .languageUnsupported, .unavailable,
    ])
  func unavailable(_ availability: CleanupAvailability) {
    defer { store.cleanUp() }
    let settings = model(availability)

    #expect(!settings.canUseLocalCleanup)
    #expect(!settings.showsLocalCleanup)
    #expect(settings.localCleanupDetail != model().localCleanupDetail)
  }

  @Test("o idioma que o modelo não limpa desliga a opção")
  func languageChanges() {
    defer { store.cleanUp() }
    let settings = model()
    settings.showsLocalCleanup = true

    settings.language = "en-US"

    #expect(settings.cleanupAvailability == .languageUnsupported)
    #expect(!settings.canUseLocalCleanup)

    settings.language = "pt-BR"

    #expect(settings.showsLocalCleanup)
  }
}
