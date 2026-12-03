import Foundation
import Testing

@testable import TimbroKit

@Suite("Messages API: chave, URL e a escolha de quem organiza")
struct APIConnectionTests {
  // MARK: Cofres

  @Test("o cofre em memória guarda, troca e remove a chave")
  func memoryVault() throws {
    try exercise(MemoryAPIKeyVault())
  }

  @Test("o Keychain, com um serviço só de teste: guarda, troca, lê e remove")
  func keychainVault() throws {
    let vault = KeychainAPIKeyVault(service: "com.kauanbarateli.timbro.teste.\(UUID().uuidString)")
    defer { try? vault.remove() }
    try exercise(vault)
  }

  @Test("o serviço de verdade do Keychain é o do app, e o dos testes nunca é ele")
  func service() {
    #expect(KeychainAPIKeyVault.appService == "com.kauanbarateli.timbro.anthropic-api")
  }

  private func exercise(_ vault: any APIKeyVault) throws {
    #expect(!vault.hasKey())
    #expect(try vault.read() == nil)
    try vault.remove()

    try vault.save("sk-ant-primeira")
    #expect(vault.hasKey())
    #expect(try vault.read() == "sk-ant-primeira")

    try vault.save("sk-ant-segunda")
    #expect(try vault.read() == "sk-ant-segunda")

    try vault.remove()
    #expect(!vault.hasKey())
    #expect(try vault.read() == nil)
  }

  // MARK: URL

  @Test(
    "uma URL https, com ou sem caminho, vale; http só neste Mac",
    arguments: [
      "https://api.anthropic.com", " https://api.anthropic.com/ ", "https://proxy.empresa.com/ia",
      "http://localhost:8080", "http://127.0.0.1:9/x", "http://[::1]:8080",
    ])
  func validURLs(text: String) {
    #expect(AnthropicAPI.baseURL(from: text) != nil)
  }

  @Test(
    "http para fora, usuário na URL, consulta, outro esquema e lixo não valem",
    arguments: [
      "", "api.anthropic.com", "http://api.anthropic.com", "http://192.168.0.2",
      "https://eu:senha@api.anthropic.com", "https://api.anthropic.com?x=1",
      "https://api.anthropic.com/#a", "ftp://api.anthropic.com", "https://", "https:///v1",
      "nada disso",
    ])
  func invalidURLs(text: String) {
    #expect(AnthropicAPI.baseURL(from: text) == nil)
  }

  // MARK: O que as Configurações guardam

  @Test("sem nada guardado: Claude Code, o Opus 5.5 e a URL da Anthropic")
  func defaults() {
    let store = TestDefaults()
    defer { store.cleanUp() }
    let preferences = Preferences(defaults: store.defaults)

    #expect(preferences.organizationProvider == .claudeCode)
    #expect(preferences.apiModel == "")
    #expect(preferences.effectiveAPIModel == "claude-opus-5-5")
    #expect(preferences.apiBaseURL == "")
    #expect(preferences.effectiveAPIBaseURL == "https://api.anthropic.com")
  }

  @Test("a escolha, o modelo e a URL ficam guardados; um nome desconhecido volta ao Claude Code")
  func persists() {
    let store = TestDefaults()
    defer { store.cleanUp() }
    let writer = Preferences(defaults: store.defaults)
    writer.organizationProvider = .api
    writer.apiModel = " claude-sonnet-5-5 "
    writer.apiBaseURL = "https://proxy.empresa.com"

    let reader = Preferences(defaults: store.defaults)
    #expect(reader.organizationProvider == .api)
    #expect(reader.effectiveAPIModel == "claude-sonnet-5-5")
    #expect(reader.effectiveAPIBaseURL == "https://proxy.empresa.com")

    writer.apiModel = "  "
    writer.apiBaseURL = ""
    #expect(reader.effectiveAPIModel == "claude-opus-5-5")
    #expect(reader.effectiveAPIBaseURL == "https://api.anthropic.com")

    store.defaults.set("outro", forKey: "files.organizationProvider")
    #expect(reader.organizationProvider == .claudeCode)
  }

  @Test("uma chave colada no campo do modelo ou da URL não vai para as preferências")
  func keyNeverStored() {
    let store = TestDefaults()
    defer { store.cleanUp() }
    let preferences = Preferences(defaults: store.defaults)
    preferences.apiModel = "claude-sonnet-5-5"

    preferences.apiModel = "sk-ant-api03-colada-no-lugar-errado"
    preferences.apiBaseURL = "https://sk-ant-api03-colada@api.anthropic.com"

    #expect(preferences.apiModel == "")
    #expect(preferences.apiBaseURL == "")
    let stored = store.defaults.persistentDomain(forName: store.name) ?? [:]
    #expect(!"\(stored)".contains("sk-ant"))
  }

  @Test("a conexão sai das preferências com a chave do cofre")
  func resolves() throws {
    let store = TestDefaults()
    defer { store.cleanUp() }
    let preferences = Preferences(defaults: store.defaults)
    let vault = MemoryAPIKeyVault("sk-ant-teste")

    let connection = try APIConnection.resolve(preferences: preferences, vault: vault)

    #expect(connection.key == "sk-ant-teste")
    #expect(connection.baseURL.absoluteString == "https://api.anthropic.com")
    #expect(connection.model == "claude-opus-5-5")
  }

  @Test("sem chave, com o cofre fechado ou com a URL errada, o motivo é dito")
  func resolveFailures() {
    let store = TestDefaults()
    defer { store.cleanUp() }
    let preferences = Preferences(defaults: store.defaults)

    #expect(throws: OrganizationFailure.api(.missingKey)) {
      try APIConnection.resolve(preferences: preferences, vault: MemoryAPIKeyVault())
    }
    #expect(throws: OrganizationFailure.api(.keychain)) {
      try APIConnection.resolve(preferences: preferences, vault: LockedVault())
    }
    preferences.apiBaseURL = "http://api.anthropic.com"
    #expect(throws: OrganizationFailure.api(.invalidURL)) {
      try APIConnection.resolve(preferences: preferences, vault: MemoryAPIKeyVault("sk-ant-teste"))
    }
  }

  @Test("a escolha das Configurações decide quem organiza, a cada reunião")
  func chosenProvider() async throws {
    let store = TestDefaults()
    defer { store.cleanUp() }
    let preferences = Preferences(defaults: store.defaults)
    let vault = MemoryAPIKeyVault()
    let code = EchoClaude()
    let api = EchoClaude()
    let organizer = MeetingOrganizer.chosen(
      preferences: preferences, vault: vault, claudeCode: { code }, api: { _ in api })
    let document = SyntheticMeeting.document()

    _ = try await organizer.organize(document)
    #expect(await code.requests.count == 1)

    preferences.organizationProvider = .api
    await #expect(throws: OrganizationFailure.api(.missingKey)) {
      try await organizer.organize(document)
    }
    try vault.save("sk-ant-teste")
    _ = try await organizer.organize(document)
    #expect(await api.requests.count == 1)
    #expect(await code.requests.count == 1)
  }
}

/// Um cofre que o macOS não deixa abrir.
struct LockedVault: APIKeyVault {
  func hasKey() -> Bool { true }
  func read() throws -> String? { throw KeychainError(status: -25308) }
  func save(_ key: String) throws { throw KeychainError(status: -25308) }
  func remove() throws { throw KeychainError(status: -25308) }
}
