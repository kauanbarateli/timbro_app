import Foundation
import Observation

/// O acesso à Messages API como Configurações o mostra (ticket 21): se há uma chave guardada, e o
/// **Testar conexão** com o que ele respondeu. A chave entra por `saveKey`, vai para o cofre e
/// nunca volta para a tela.
@MainActor
@Observable
public final class APIAccessModel {
  public enum Test: Equatable, Sendable {
    case idle, running, succeeded
    case failed(OrganizationFailure)
  }

  public private(set) var hasKey: Bool
  /// O macOS não deixou guardar ou remover a chave.
  public private(set) var keyProblem: String?
  public private(set) var test = Test.idle
  @ObservationIgnored private let preferences: Preferences
  @ObservationIgnored private let vault: any APIKeyVault
  @ObservationIgnored private let check: @Sendable (APIConnection) async throws -> Void
  /// Distingue um teste do seguinte: a resposta de um que ficou velho é jogada fora.
  @ObservationIgnored private var run = 0

  public init(
    preferences: Preferences, vault: any APIKeyVault,
    check: @escaping @Sendable (APIConnection) async throws -> Void = {
      try await AnthropicAPI($0).testConnection()
    }
  ) {
    self.preferences = preferences
    self.vault = vault
    self.check = check
    hasKey = vault.hasKey()
  }

  /// Olha o cofre de novo, sem ler a chave.
  public func refresh() {
    hasKey = vault.hasKey()
  }

  /// Guarda a chave digitada. `false` se não havia o que guardar ou o macOS não deixou.
  @discardableResult
  public func saveKey(_ text: String) -> Bool {
    let key = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !key.isEmpty else { return false }
    return change("O macOS não deixou guardar a chave no Keychain.") { try vault.save(key) }
  }

  public func removeKey() {
    change("O macOS não deixou remover a chave do Keychain.") { try vault.remove() }
  }

  @discardableResult
  private func change(_ problem: String, _ edit: () throws -> Void) -> Bool {
    defer {
      refresh()
      reset()
    }
    do {
      try edit()
      keyProblem = nil
      return true
    } catch {
      let status = (error as? KeychainError)?.status ?? 0
      Log.session.error("API: Keychain \(status, privacy: .public)")
      keyProblem = problem
      return false
    }
  }

  /// A chave, o modelo ou a URL mudaram: o que o teste disse não vale mais.
  public func reset() {
    run += 1
    test = .idle
  }

  public func testConnection() async {
    guard test != .running else { return }
    run += 1
    let mine = run
    test = .running
    let outcome: Test
    do {
      let connection = try await Self.connection(preferences, vault)
      try await check(connection)
      outcome = .succeeded
    } catch let failure as OrganizationFailure {
      outcome = .failed(failure)
    } catch {
      outcome = .failed(.api(.unexpected))
    }
    guard mine == run else { return }
    test = outcome
  }

  /// Fora da thread principal: o macOS pode perguntar antes de entregar a chave.
  @concurrent
  private nonisolated static func connection(
    _ preferences: Preferences, _ vault: any APIKeyVault
  ) async throws -> APIConnection {
    try APIConnection.resolve(preferences: preferences, vault: vault)
  }

  public var keyStatusText: String {
    hasKey ? "Chave guardada no Keychain" : "Nenhuma chave guardada"
  }

  public var testText: String {
    switch test {
    case .idle: "Manda um texto de teste, nunca o de uma reunião."
    case .running: "Testando…"
    case .succeeded: "Conexão funcionando."
    case .failed(let failure): "Não funcionou: \(failure.reason)."
    }
  }

  /// O que os ganchos de depuração despejam: se há chave, nunca a chave.
  public var snapshot: [String: any Sendable] {
    let name =
      switch test {
      case .idle: "idle"
      case .running: "running"
      case .succeeded: "succeeded"
      case .failed(let failure): failure.logCode
      }
    return [
      "hasKey": hasKey, "keyStatus": keyStatusText, "keyProblem": keyProblem ?? "", "test": name,
      "testText": testText,
    ]
  }
}
