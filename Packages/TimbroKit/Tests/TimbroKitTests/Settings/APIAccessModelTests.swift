import Foundation
import Synchronization
import Testing

@testable import TimbroKit

@MainActor
@Suite("Configurações: a chave da API e Testar conexão")
struct APIAccessModelTests {
  private let store = TestDefaults()
  private let key = "sk-ant-api03-TESTE-da-janela"

  private func model(
    vault: any APIKeyVault = MemoryAPIKeyVault(),
    check: @escaping @Sendable (APIConnection) async throws -> Void = { _ in }
  ) -> APIAccessModel {
    APIAccessModel(preferences: Preferences(defaults: store.defaults), vault: vault, check: check)
  }

  @Test("salvar guarda a chave só no cofre, sem os espaços da colagem")
  func saves() throws {
    defer { store.cleanUp() }
    let vault = MemoryAPIKeyVault()
    let access = model(vault: vault)
    #expect(!access.hasKey)
    #expect(access.keyStatusText == "Nenhuma chave guardada")

    #expect(access.saveKey("  \(key)\n"))

    #expect(access.hasKey)
    #expect(access.keyStatusText == "Chave guardada no Keychain")
    #expect(try vault.read() == key)
    let stored = store.defaults.persistentDomain(forName: store.name) ?? [:]
    #expect(!"\(stored)".contains(key))
    #expect(!"\(access.snapshot)".contains(key))
    #expect(!String(reflecting: access).contains(key))
    // Reaberta, a janela sabe que há chave sem lê-la.
    #expect(model(vault: vault).hasKey)
  }

  @Test("uma chave vazia não é salva")
  func emptyKey() {
    defer { store.cleanUp() }
    let access = model()

    #expect(!access.saveKey("   "))

    #expect(!access.hasKey)
  }

  @Test("remover apaga a chave do cofre")
  func removes() throws {
    defer { store.cleanUp() }
    let vault = MemoryAPIKeyVault(key)
    let access = model(vault: vault)

    access.removeKey()

    #expect(!access.hasKey)
    #expect(try vault.read() == nil)
  }

  @Test("com o cofre fechado, a janela diz que o macOS não deixou")
  func lockedVault() {
    defer { store.cleanUp() }
    let access = model(vault: LockedVault())

    #expect(!access.saveKey(key))
    #expect(access.keyProblem == "O macOS não deixou guardar a chave no Keychain.")

    access.removeKey()
    #expect(access.keyProblem == "O macOS não deixou remover a chave do Keychain.")
  }

  @Test("Testar conexão usa a chave, o modelo e a URL guardados, e diz que funcionou")
  func testSucceeds() async {
    defer { store.cleanUp() }
    Preferences(defaults: store.defaults).apiModel = "claude-sonnet-5-5"
    let seen = Mutex<APIConnection?>(nil)
    let access = model(vault: MemoryAPIKeyVault(key)) { connection in
      seen.withLock { $0 = connection }
    }
    #expect(access.test == .idle)
    #expect(access.testText == "Manda um texto de teste, nunca o de uma reunião.")

    await access.testConnection()

    #expect(access.test == .succeeded)
    #expect(access.testText == "Conexão funcionando.")
    #expect(seen.withLock { $0?.model } == "claude-sonnet-5-5")
    #expect(seen.withLock { $0?.key } == key)
    #expect(!"\(access.snapshot)".contains(key))
  }

  @Test("Testar conexão que falha diz o motivo")
  func testFails() async {
    defer { store.cleanUp() }
    let access = model(vault: MemoryAPIKeyVault(key)) { _ in
      throw OrganizationFailure.api(.unauthorized)
    }

    await access.testConnection()

    #expect(access.test == .failed(.api(.unauthorized)))
    #expect(access.testText == "Não funcionou: a chave da API foi recusada.")
  }

  @Test("sem chave ou com a URL errada, o teste nem chama a API")
  func testNeedsKeyAndURL() async {
    defer { store.cleanUp() }
    let calls = Mutex(0)
    let vault = MemoryAPIKeyVault()
    let access = model(vault: vault) { _ in calls.withLock { $0 += 1 } }

    await access.testConnection()
    #expect(access.test == .failed(.api(.missingKey)))

    access.saveKey(key)
    Preferences(defaults: store.defaults).apiBaseURL = "http://para-fora.com"
    await access.testConnection()

    #expect(access.test == .failed(.api(.invalidURL)))
    #expect(calls.withLock { $0 } == 0)
  }

  @Test("trocar a chave apaga o resultado do teste, e uma resposta atrasada não volta")
  func staleTest() async {
    defer { store.cleanUp() }
    let gate = Gate()
    let access = model(vault: MemoryAPIKeyVault(key)) { _ in await gate.wait() }
    let running = Task { await access.testConnection() }
    await waitUntil { access.test == .running }
    #expect(access.testText == "Testando…")

    access.saveKey("sk-ant-outra")
    #expect(access.test == .idle)
    await gate.open()
    await running.value

    #expect(access.test == .idle)
  }

  @Test("mudar o modelo ou a URL na janela apaga o resultado do teste")
  func settingsChangeResets() async {
    defer { store.cleanUp() }
    let access = model(vault: MemoryAPIKeyVault(key))
    let settings = SettingsModel(preferences: Preferences(defaults: store.defaults), api: access)
    await access.testConnection()
    #expect(access.test == .succeeded)

    settings.apiModelText = "claude-sonnet-5-5"
    #expect(access.test == .idle)

    await access.testConnection()
    settings.apiBaseURLText = "https://proxy.empresa.com"
    #expect(access.test == .idle)
  }
}

/// Segura quem chega até o teste abrir.
private actor Gate {
  private var isOpen = false
  func open() { isOpen = true }
  func wait() async {
    while !isOpen { try? await Task.sleep(for: .milliseconds(5)) }
  }
}
