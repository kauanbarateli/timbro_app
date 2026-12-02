import Foundation

/// Uma chamada ao Claude. As instruções são fixas por tipo de pedido; o texto da reunião vai só em
/// `input`, que o Claude Code recebe pela entrada padrão.
public struct ClaudeRequest: Equatable, Sendable {
  public enum Effort: String, Equatable, Sendable {
    case low, medium
  }

  public var instructions: String
  public var input: String
  public var effort: Effort

  public init(instructions: String, input: String, effort: Effort) {
    self.instructions = instructions
    self.input = input
    self.effort = effort
  }
}

/// A costura com o Claude: o `ClaudeCLI` roda o Claude Code do Mac; os testes e o modo falso
/// respondem eles mesmos. Falhas saem como `OrganizationFailure`.
public protocol ClaudeRunning: Sendable {
  /// O texto da resposta, sem conferência.
  func reply(to request: ClaudeRequest) async throws -> String
}

/// Por que a reunião não foi organizada. O `.md` da transcrição fica como estava.
public enum OrganizationFailure: Error, Equatable, Sendable, Codable {
  /// O `claude` não está neste Mac.
  case claudeNotFound
  case notLoggedIn
  case planLimit
  case timedOut
  /// A resposta chegou, mas não passou na conferência.
  case rejected(OrganizationRejection)
  /// O Claude Code terminou com erro. O detalhe não é guardado: poderia repetir o texto.
  case claudeFailed
  /// A versão organizada ficou pronta, mas não deu para gravar o arquivo.
  case exportFailed

  /// Completa a frase "Não organizei: …".
  public var reason: String {
    switch self {
    case .claudeNotFound: "o Claude Code não foi encontrado neste Mac"
    case .notLoggedIn: "o Claude Code está sem login"
    case .planLimit: "o limite do seu plano do Claude foi atingido"
    case .timedOut: "o Claude demorou demais"
    case .rejected: "a resposta do Claude veio incompleta"
    case .claudeFailed: "o Claude Code não concluiu"
    case .exportFailed: "não deu para gravar o arquivo organizado"
    }
  }

  /// A categoria, sem texto nenhum da reunião: é o que pode ir para o log.
  public var logCode: String {
    switch self {
    case .claudeNotFound: "claudeNotFound"
    case .notLoggedIn: "notLoggedIn"
    case .planLimit: "planLimit"
    case .timedOut: "timedOut"
    case .rejected(let rejection): "rejected.\(rejection.rawValue)"
    case .claudeFailed: "claudeFailed"
    case .exportFailed: "exportFailed"
    }
  }
}

/// O que a conferência recusa numa resposta (especificação, seção 11.1).
public enum OrganizationRejection: String, Equatable, Sendable, Codable {
  case empty
  /// Sem a marca do fim: a resposta foi cortada.
  case truncated
  /// Falta uma seção, ou uma veio vazia.
  case missingSections
  /// Uma fala sumiu, se repetiu, trocou de ordem ou veio sem texto.
  case missingUtterances
  /// Uma linha junta falas de pessoas diferentes.
  case mixedSpeakers
  /// Uma linha que não é assunto nem fala numerada.
  case malformed
  /// As falas voltaram muito menores: resumidas em vez de limpas.
  case shortened
}
