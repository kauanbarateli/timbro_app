import Foundation
import Observation

/// O Claude Code deste Mac, como Configurações o mostra ao lado de **Organizar com o Claude**.
/// Conferir não gasta o plano (`claude auth status`).
@MainActor
@Observable
public final class ClaudeCodeModel {
  /// `nil` enquanto confere.
  public private(set) var status: ClaudeStatus?
  @ObservationIgnored private let check: @Sendable () async -> ClaudeStatus

  public init(check: @escaping @Sendable () async -> ClaudeStatus = { await ClaudeCLI().status() })
  {
    self.check = check
  }

  /// Confere de novo. O estado anterior fica na tela até a resposta.
  public func refresh() async {
    status = await check()
  }

  public var statusText: String {
    switch status {
    case nil: "Procurando o Claude Code…"
    case .ready: "Claude Code encontrado e com login"
    case .loggedOut: "Claude Code encontrado, sem login. No Terminal: claude auth login"
    case .notFound: "Claude Code não encontrado neste Mac"
    case .unknown: "Claude Code encontrado; não deu para conferir o login"
    }
  }
}
