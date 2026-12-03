import Foundation

/// O que um erro da API diz de si, num status de erro ou num evento `error` do stream. Serve só para
/// escolher a categoria: nada daqui é guardado ou registrado.
struct APIErrorBody: Decodable {
  struct Details: Decodable {
    var errorCode: String?
  }
  var type: String?
  var message: String?
  var details: Details?

  private struct Envelope: Decodable {
    var error: APIErrorBody?
  }

  static func read(_ data: Data) -> APIErrorBody? {
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    return (try? decoder.decode(Envelope.self, from: data))?.error
  }

  private var isAboutCredit: Bool {
    type == "billing_error" || message?.localizedCaseInsensitiveContains("credit balance") == true
  }

  static func failure(status: Int, body: APIErrorBody?) -> APIFailure {
    if body?.isAboutCredit == true { return .billing }
    return switch status {
    case 300..<400: .invalidURL
    case 400: .badRequest
    case 401: .unauthorized
    case 402: .billing
    case 403: .forbidden
    case 404: .notFound
    case 413: .tooLarge
    case 429:
      body?.details?.errorCode == "enforced_spend_limit_reached" ? .spendLimit : .rateLimit
    case 529: .overloaded
    case 500..<600: .serverError
    default: .unexpected
    }
  }

  /// A falha de um evento `error` no meio do stream, que não tem status.
  var streamFailure: OrganizationFailure {
    if isAboutCredit { return .api(.billing) }
    return switch type {
    case "authentication_error": .api(.unauthorized)
    case "permission_error": .api(.forbidden)
    case "not_found_error": .api(.notFound)
    case "invalid_request_error": .api(.badRequest)
    case "request_too_large": .api(.tooLarge)
    case "rate_limit_error": .api(.rateLimit)
    case "overloaded_error": .api(.overloaded)
    case "api_error": .api(.serverError)
    case "timeout_error": .timedOut
    default: .api(.unexpected)
    }
  }
}

/// Uma resposta com status de erro, antes de qualquer texto: a que vale a pena tentar de novo.
struct HTTPRejection: Error {
  let status: Int
  let failure: APIFailure
  /// O `retry-after`, em segundos, quando o servidor o manda.
  let retryAfter: Duration?

  init(_ response: HTTPURLResponse, body: Data) {
    status = response.statusCode
    failure = APIErrorBody.failure(status: response.statusCode, body: APIErrorBody.read(body))
    retryAfter = response.value(forHTTPHeaderField: "retry-after")
      .flatMap(Double.init).map { .seconds(max(0, $0)) }
  }

  var isTransient: Bool {
    switch failure {
    case .rateLimit, .overloaded, .serverError: true
    default: false
    }
  }
}

/// Lê o stream de eventos da Messages API: só o texto, o motivo da parada, o modelo que respondeu e
/// o consumo. Eventos que o app não conhece passam sem efeito.
struct AnthropicStream {
  struct Answer: Sendable {
    /// Todo o texto, inclusive o de antes de uma troca para o modelo reserva, que o continua.
    var text: String
    var stopReason: String?
    var usage: ClaudeUsage

    /// O texto, se o modelo terminou o que tinha a dizer. Uma recusa ou um corte descartam o que
    /// veio.
    func checkedText() throws(OrganizationFailure) -> String {
      switch stopReason {
      case "end_turn", "stop_sequence": return text
      case "refusal": throw .api(.refused)
      case "max_tokens", "model_context_window_exceeded": throw .rejected(.truncated)
      default: throw .api(.unexpected)
      }
    }
  }

  private struct Event: Decodable {
    struct Message: Decodable {
      var model: String?
      var usage: Tokens?
    }
    struct Delta: Decodable {
      var type: String?
      var text: String?
      var stopReason: String?
    }
    struct Block: Decodable {
      var type: String?
      var text: String?
    }
    struct Tokens: Decodable {
      var inputTokens: Int?
      var cacheCreationInputTokens: Int?
      var cacheReadInputTokens: Int?
      var outputTokens: Int?
    }
    var type: String
    var message: Message?
    var delta: Delta?
    var contentBlock: Block?
    var usage: Tokens?
    var error: APIErrorBody?
  }

  private let decoder: JSONDecoder = {
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    return decoder
  }()
  private var text = ""
  private var stopReason: String?
  private var model: String?
  private var tokens = Event.Tokens()
  private var hasStarted = false
  private(set) var isFinished = false

  mutating func consume(_ line: [UInt8]) throws(OrganizationFailure) {
    let prefix = Array("data:".utf8)
    guard line.starts(with: prefix),
      let event = try? decoder.decode(Event.self, from: Data(line.dropFirst(prefix.count)))
    else { return }
    switch event.type {
    case "message_start":
      hasStarted = true
      model = event.message?.model
      count(event.message?.usage)
    case "content_block_start":
      if event.contentBlock?.type == "text" { text += event.contentBlock?.text ?? "" }
    case "content_block_delta":
      if event.delta?.type == "text_delta" { text += event.delta?.text ?? "" }
    case "message_delta":
      stopReason = event.delta?.stopReason ?? stopReason
      count(event.usage)
    case "message_stop":
      isFinished = true
    case "error":
      throw event.error?.streamFailure ?? .api(.unexpected)
    default:
      break
    }
  }

  /// Os números chegam no começo e no fim; vale o último de cada um.
  private mutating func count(_ new: Event.Tokens?) {
    tokens.inputTokens = new?.inputTokens ?? tokens.inputTokens
    tokens.cacheCreationInputTokens =
      new?.cacheCreationInputTokens ?? tokens.cacheCreationInputTokens
    tokens.cacheReadInputTokens = new?.cacheReadInputTokens ?? tokens.cacheReadInputTokens
    tokens.outputTokens = new?.outputTokens ?? tokens.outputTokens
  }

  func answer() throws(OrganizationFailure) -> Answer {
    guard hasStarted else { throw .api(.unexpected) }
    guard isFinished else { throw .rejected(.truncated) }
    return Answer(
      text: text, stopReason: stopReason,
      usage: ClaudeUsage(
        models: [Self.loggable(model)], inputTokens: tokens.inputTokens ?? 0,
        cacheCreationTokens: tokens.cacheCreationInputTokens ?? 0,
        cacheReadTokens: tokens.cacheReadInputTokens ?? 0,
        outputTokens: tokens.outputTokens ?? 0, apiEquivalentUSD: nil, durationSeconds: 0))
  }

  /// O nome vem do servidor e vai para o log: só passa o que tem cara de nome de modelo.
  private static func loggable(_ model: String?) -> String {
    guard let model, model.hasPrefix("claude-"), model.count <= 48,
      model.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == ".") })
    else { return "modelo não informado" }
    return model
  }
}
