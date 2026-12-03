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
  /// O modelo só deste pedido (ticket 30), no lugar do que quem fala com o Claude usa.
  public var model: String?

  public init(instructions: String, input: String, effort: Effort, model: String? = nil) {
    self.instructions = instructions
    self.input = input
    self.effort = effort
    self.model = model
  }
}

/// O que voltou de uma chamada.
public struct ClaudeAnswer: Sendable {
  /// O texto da resposta, sem conferência.
  public var text: String
  /// O consumo, quando quem fala com o Claude o informa. Vai para o log.
  public var usage: ClaudeUsage?

  public init(text: String, usage: ClaudeUsage? = nil) {
    self.text = text
    self.usage = usage
  }
}

/// A costura com o Claude: o `ClaudeCLI` roda o Claude Code do Mac, o `AnthropicAPI` fala com a
/// Messages API; os testes e o modo falso respondem eles mesmos. Falhas saem como
/// `OrganizationFailure`. As chamadas de uma reunião longa vêm várias ao mesmo tempo (ticket 30).
public protocol ClaudeRunning: Sendable {
  /// O texto da resposta, sem conferência.
  func reply(to request: ClaudeRequest) async throws -> String

  /// O mesmo, com o consumo da chamada.
  func answer(to request: ClaudeRequest) async throws -> ClaudeAnswer
}

extension ClaudeRunning {
  /// Para quem não sabe o consumo.
  public func answer(to request: ClaudeRequest) async throws -> ClaudeAnswer {
    ClaudeAnswer(text: try await reply(to: request))
  }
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
  /// A Messages API não organizou (ticket 21).
  case api(APIFailure)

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
    case .api(let failure): failure.reason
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
    case .api(let failure): "api.\(failure.rawValue)"
    }
  }
}

/// Por que a Messages API não organizou (ticket 21). Só a categoria: a mensagem do servidor não é
/// guardada nem registrada, porque poderia repetir a chave ou o texto.
public enum APIFailure: String, Equatable, Sendable, Codable {
  /// Não há chave guardada.
  case missingKey
  /// O macOS não entregou a chave.
  case keychain
  /// A URL das Configurações não serve, ou o servidor mandou para outro lugar.
  case invalidURL
  case unauthorized
  case forbidden
  /// O modelo, ou o endereço, não existe.
  case notFound
  case billing
  case spendLimit
  case rateLimit
  case overloaded
  case serverError
  case badRequest
  case tooLarge
  case offline
  /// O modelo recusou o pedido (`stop_reason: refusal`).
  case refused
  /// O que voltou não é uma resposta da API.
  case unexpected

  /// Completa a frase "Não organizei: …".
  public var reason: String {
    switch self {
    case .missingKey: "falta a chave da API nas Configurações"
    case .keychain: "o macOS não deixou ler a chave no Keychain"
    case .invalidURL: "a URL da API não é válida"
    case .unauthorized: "a chave da API foi recusada"
    case .forbidden: "a chave da API não tem acesso a este pedido"
    case .notFound: "o modelo ou a URL da API não existe"
    case .billing: "a conta da API está sem crédito"
    case .spendLimit: "o limite de gasto da API foi atingido"
    case .rateLimit: "o limite de pedidos da API foi atingido"
    case .overloaded: "o servidor da API está ocupado"
    case .serverError: "o servidor da API falhou"
    case .badRequest: "a API não aceitou o pedido"
    case .tooLarge: "a reunião é grande demais para a API"
    case .offline: "não houve conexão com a API"
    case .refused: "o Claude recusou o pedido"
    case .unexpected: "não deu para ler a resposta da API"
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
