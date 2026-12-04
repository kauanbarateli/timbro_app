import Foundation
import Synchronization
import Testing

@testable import TimbroKit

@MainActor
@Suite("Configurações: a chave da nuvem e Testar")
struct CloudAccessModelTests {
  private let store = TestDefaults()
  private let key = "chave-de-teste-da-janela"

  private func model(vault: any APIKeyVault, server: FakeAssemblyAI) -> CloudAccessModel {
    CloudAccessModel(preferences: Preferences(defaults: store.defaults), vault: vault) { settings in
      guard let key = try vault.read() else { throw CloudError.missingKey }
      return server.client(key: key, settings: settings)
    }
  }

  @Test("salvar guarda a chave só no cofre, sem os espaços da colagem, e remover a apaga")
  func savesAndRemoves() throws {
    defer { store.cleanUp() }
    let vault = MemoryAPIKeyVault()
    let server = FakeAssemblyAI()
    let access = model(vault: vault, server: server)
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

    access.removeKey()

    #expect(!access.hasKey)
    #expect(try vault.read() == nil)
    #expect(server.requests.isEmpty)
  }

  @Test("uma chave vazia não é salva")
  func emptyKey() {
    defer { store.cleanUp() }
    let access = model(vault: MemoryAPIKeyVault(), server: FakeAssemblyAI())

    #expect(!access.saveKey("   "))

    #expect(!access.hasKey)
  }

  @Test("Testar consulta o serviço com a chave guardada, sem enviar áudio")
  func testSucceeds() async {
    defer { store.cleanUp() }
    let server = FakeAssemblyAI()
    let access = model(vault: MemoryAPIKeyVault(key), server: server)
    #expect(access.testText == "Confere a chave sem enviar áudio e sem gastar.")

    await access.testAccess()

    #expect(access.test == .succeeded)
    #expect(access.testText == "A chave funciona.")
    #expect(server.requests.map(\.method) == ["GET"])
    #expect(server.requests.first?.headers["authorization"] == key)
    #expect(server.uploads.isEmpty)
    #expect(!"\(access.snapshot)".contains(key))
  }

  @Test("Testar usa a região escolhida")
  func testUsesTheRegion() async {
    defer { store.cleanUp() }
    store.defaults.set("us", forKey: "processing.cloudRegion")
    let seen = Mutex<CloudSettings?>(nil)
    let server = FakeAssemblyAI()
    let access = CloudAccessModel(
      preferences: Preferences(defaults: store.defaults), vault: MemoryAPIKeyVault(key)
    ) { settings in
      seen.withLock { $0 = settings }
      return server.client(settings: settings)
    }

    await access.testAccess()

    #expect(seen.withLock { $0?.region } == .us)
  }

  @Test("Testar com uma chave recusada diz o motivo, sem a chave")
  func testFails() async {
    defer { store.cleanUp() }
    let access = model(vault: MemoryAPIKeyVault(key), server: FakeAssemblyAI(.unauthorized))

    await access.testAccess()

    #expect(access.test == .failed(.unauthorized))
    #expect(access.testText == "Não funcionou. A AssemblyAI recusou a chave.")
    #expect(!"\(access.snapshot)".contains(key))
  }

  @Test("sem chave, o teste nem chama o serviço")
  func testNeedsKey() async {
    defer { store.cleanUp() }
    let server = FakeAssemblyAI()
    let access = model(vault: MemoryAPIKeyVault(), server: server)

    await access.testAccess()

    #expect(access.test == .failed(.missingKey))
    #expect(server.requests.isEmpty)
  }

  @Test("trocar a chave apaga o resultado do teste")
  func keyChangeResets() async {
    defer { store.cleanUp() }
    let access = model(vault: MemoryAPIKeyVault(key), server: FakeAssemblyAI())
    await access.testAccess()
    #expect(access.test == .succeeded)

    access.saveKey("outra-chave")

    #expect(access.test == .idle)
  }
}
