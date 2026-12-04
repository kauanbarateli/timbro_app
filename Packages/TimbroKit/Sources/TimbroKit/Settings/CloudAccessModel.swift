import Foundation
import Observation

/// O acesso à transcrição na nuvem como Configurações o mostra (ticket 34): se há uma chave guardada
/// e o **Testar**, que confere a chave sem enviar áudio. A chave entra por `saveKey`, vai para o cofre
/// e nunca volta para a tela.
@MainActor
@Observable
public final class CloudAccessModel {
  public enum Test: Equatable, Sendable {
    case idle, running, succeeded
    case failed(CloudError)
  }

  public private(set) var hasKey: Bool
  /// O macOS não deixou guardar ou remover a chave.
  public private(set) var keyProblem: String?
  public private(set) var test = Test.idle
  @ObservationIgnored private let preferences: Preferences
  @ObservationIgnored private let vault: any APIKeyVault
  @ObservationIgnored private let makeTranscriber:
    @Sendable (CloudSettings) throws -> any CloudTranscriber
  /// Distingue um teste do seguinte: a resposta de um que ficou velho é jogada fora.
  @ObservationIgnored private var run = 0

  public init(
    preferences: Preferences, vault: any APIKeyVault,
    makeTranscriber: @escaping @Sendable (CloudSettings) throws -> any CloudTranscriber
  ) {
    self.preferences = preferences
    self.vault = vault
    self.makeTranscriber = makeTranscriber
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
      Log.session.error("Nuvem: Keychain \(status, privacy: .public)")
      keyProblem = problem
      return false
    }
  }

  /// A chave mudou: o que o teste disse não vale mais.
  public func reset() {
    run += 1
    test = .idle
  }

  /// **Testar**: uma consulta que o serviço não cobra, sem áudio nenhum.
  public func testAccess() async {
    guard test != .running else { return }
    run += 1
    let mine = run
    test = .running
    let outcome: Test
    do {
      try await Self.check(preferences.cloudChoice, makeTranscriber)
      outcome = .succeeded
    } catch {
      outcome = .failed(CloudError.from(error))
    }
    guard mine == run else { return }
    test = outcome
  }

  /// Fora da thread principal: o macOS pode perguntar antes de entregar a chave.
  @concurrent
  private nonisolated static func check(
    _ settings: CloudSettings,
    _ makeTranscriber: @Sendable (CloudSettings) throws -> any CloudTranscriber
  ) async throws {
    try await makeTranscriber(settings).checkAccess()
  }

  public var keyStatusText: String {
    hasKey ? "Chave guardada no Keychain" : "Nenhuma chave guardada"
  }

  public var testText: String {
    switch test {
    case .idle: "Confere a chave sem enviar áudio e sem gastar."
    case .running: "Testando…"
    case .succeeded: "A chave funciona."
    case .failed(let error): "Não funcionou. \(error.message)"
    }
  }

  /// O que os ganchos de depuração despejam: se há chave, nunca a chave.
  public var snapshot: [String: any Sendable] {
    let name =
      switch test {
      case .idle: "idle"
      case .running: "running"
      case .succeeded: "succeeded"
      case .failed(let error): error.logCode
      }
    return [
      "hasKey": hasKey, "keyStatus": keyStatusText, "keyProblem": keyProblem ?? "", "test": name,
      "testText": testText,
    ]
  }
}
