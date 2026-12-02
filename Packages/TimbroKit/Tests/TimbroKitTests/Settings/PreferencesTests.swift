import Foundation
import Testing

@testable import TimbroKit

/// Um `UserDefaults` só do teste. `cleanUp` o apaga.
final class TestDefaults: Sendable {
  let name = "timbro-teste-\(UUID().uuidString)"
  var defaults: UserDefaults { UserDefaults(suiteName: name)! }
  func cleanUp() { UserDefaults(suiteName: name)?.removePersistentDomain(forName: name) }
}

@Suite("Preferências")
struct PreferencesTests {
  @Test(
    "sem nada guardado: pasta padrão em Documentos/Reuniões, Manter áudio e Organizar com o Claude desligados, Abrir ao iniciar sessão ligado, instruções padrão"
  )
  func defaults() {
    let store = TestDefaults()
    defer { store.cleanUp() }
    let preferences = Preferences(defaults: store.defaults)

    #expect(preferences.destinationFolder == nil)
    #expect(preferences.effectiveDestination == Preferences.defaultDestination)
    #expect(Preferences.defaultDestination.lastPathComponent == "Reuniões")
    #expect(
      Preferences.defaultDestination.deletingLastPathComponent().lastPathComponent == "Documents")
    #expect(preferences.keepAudio == false)
    #expect(preferences.organizeWithClaude == false)
    #expect(preferences.openAtLogin)
    #expect(preferences.openAtLoginApplied == false)
    #expect(preferences.instructions == LocalInstructions())
  }

  @Test("o que se grava numa instância aparece em outra, como depois de fechar e abrir o app")
  func persistsAcrossInstances() {
    let store = TestDefaults()
    defer { store.cleanUp() }
    let folder = URL(filePath: "/Volumes/Trabalho/Atas", directoryHint: .isDirectory)
    let instructions = LocalInstructions(
      language: "en-US", ownName: "Kauan", terms: ["Timbro"],
      format: MarkdownFormat(timestamps: false))

    let writer = Preferences(defaults: store.defaults)
    writer.destinationFolder = folder
    writer.keepAudio = true
    writer.organizeWithClaude = true
    writer.openAtLogin = false
    writer.openAtLoginApplied = true
    writer.instructions = instructions

    let reader = Preferences(defaults: store.defaults)
    #expect(reader.destinationFolder == folder)
    #expect(reader.effectiveDestination == folder)
    #expect(reader.keepAudio)
    #expect(reader.organizeWithClaude)
    #expect(!reader.openAtLogin)
    #expect(reader.openAtLoginApplied)
    #expect(reader.instructions == instructions)
  }

  @Test(
    "quem já tinha Organizar com o Claude guardado não muda com o padrão novo (D20)",
    arguments: [true, false])
  func storedOrganizationChoiceSurvives(stored: Bool) {
    let store = TestDefaults()
    defer { store.cleanUp() }
    // Como um Timbro de antes da D20 deixou no disco: a chave gravada, com o valor que a pessoa
    // tinha, e nada mais.
    store.defaults.set(stored, forKey: "files.organizeWithClaude")
    #expect(Preferences(defaults: store.defaults).organizeWithClaude == stored)
  }

  @Test("ler o padrão da organização não grava nada: a escolha continua por fazer")
  func readingTheDefaultStoresNothing() {
    let store = TestDefaults()
    defer { store.cleanUp() }
    _ = Preferences(defaults: store.defaults).organizeWithClaude
    #expect(store.defaults.object(forKey: Preferences.Key.organizeWithClaude) == nil)
  }

  @Test("voltar à pasta padrão apaga a escolha")
  func clearingTheFolder() {
    let store = TestDefaults()
    defer { store.cleanUp() }
    let preferences = Preferences(defaults: store.defaults)
    preferences.destinationFolder = URL(filePath: "/tmp/atas", directoryHint: .isDirectory)
    preferences.destinationFolder = nil
    #expect(preferences.destinationFolder == nil)
    #expect(store.defaults.object(forKey: Preferences.Key.destination) == nil)
  }

  @Test("pasta com acento e espaço volta igual")
  func folderWithAccents() {
    let store = TestDefaults()
    defer { store.cleanUp() }
    let preferences = Preferences(defaults: store.defaults)
    let folder = URL(
      filePath: "/Users/kauan/Documentos/Reuniões de Produção", directoryHint: .isDirectory)
    preferences.destinationFolder = folder
    #expect(Preferences(defaults: store.defaults).destinationFolder == folder)
  }

  @Test("instruções ilegíveis no disco valem como as padrão")
  func corruptInstructions() {
    let store = TestDefaults()
    defer { store.cleanUp() }
    store.defaults.set(Data("isto não é JSON".utf8), forKey: Preferences.Key.instructions)
    #expect(Preferences(defaults: store.defaults).instructions == LocalInstructions())
  }
}
