import Foundation

/// A Messages API da Anthropic, com a chave de quem usa (especificação, seção 11.1, ticket 21). Sai
/// só texto: as instruções fixas e a transcrição numerada. É HTTP direto, porque não há SDK oficial
/// para Swift, e em streaming, para uma resposta longa não esbarrar no tempo limite do HTTP.
public struct AnthropicAPI: ClaudeRunning {
  public static let defaultModel = "claude-opus-5-5"
  public static let defaultBaseURL = "https://api.anthropic.com"
  static let version = "2026-10-21"
  /// Cabe uma parte de reunião longa com folga, com o pensamento do modelo incluído.
  static let maxTokens = 64_000
  static let testMaxTokens = 1_024
  /// Por chamada, com as novas tentativas dentro.
  public static let defaultTimeout: Duration = .seconds(600)
  /// **Testar conexão** não fica esperando tanto.
  static let testTimeout: Duration = .seconds(60)
  /// Limite de pedidos e servidor ocupado: mais duas tentativas, como os SDKs fazem.
  private static let retries = 2
  /// Uma espera pedida maior que esta não é esperada: a falha aparece e a pessoa tenta depois.
  private static let longestWait: Duration = .seconds(60)

  /// O pedido de **Testar conexão**: um texto inventado, nunca o de uma reunião.
  static let testRequest = ClaudeRequest(
    instructions: "Responda apenas: ok", input: "Teste de conexão do Timbro.", effort: .low)

  private let connection: APIConnection
  private let timeout: Duration
  /// A espera antes de tentar de novo, quando o servidor não diz quanto: esta, depois o dobro.
  private let backoff: Duration
  private let configuration: URLSessionConfiguration
  /// Além do log, quem quer saber o consumo de cada chamada.
  private let onUsage: (@Sendable (ClaudeUsage) -> Void)?

  /// `configuration` é efêmera por padrão: nada do pedido nem da resposta fica em cache no disco. Os
  /// testes e o modo falso põem um servidor falso nela.
  public init(
    _ connection: APIConnection, timeout: Duration = defaultTimeout,
    backoff: Duration = .seconds(2), configuration: URLSessionConfiguration = .ephemeral,
    onUsage: (@Sendable (ClaudeUsage) -> Void)? = nil
  ) {
    self.connection = connection
    self.timeout = timeout
    self.backoff = backoff
    self.configuration = configuration
    self.onUsage = onUsage
  }

  @concurrent
  public func reply(to request: ClaudeRequest) async throws -> String {
    try await answer(to: request).text
  }

  @concurrent
  public func answer(to request: ClaudeRequest) async throws -> ClaudeAnswer {
    let answer = try await send(
      request, maxTokens: Self.maxTokens, retries: Self.retries, timeout: timeout)
    do {
      return ClaudeAnswer(text: try answer.checkedText(), usage: answer.usage)
    } catch {
      Log.session.notice("API: \(error.logCode, privacy: .public)")
      throw error
    }
  }

  /// **Testar conexão**: um pedido mínimo, com a mesma chave, URL, modelo e opções de uma
  /// organização. Falha com `OrganizationFailure`, na primeira recusa.
  @concurrent
  public func testConnection() async throws {
    let answer = try await send(
      Self.testRequest, maxTokens: Self.testMaxTokens, retries: 0,
      timeout: min(timeout, Self.testTimeout))
    // Bater no limite de resposta com o pensamento ainda prova a conexão.
    if answer.stopReason == "refusal" { throw OrganizationFailure.api(.refused) }
  }

  // MARK: Chamada

  private func send(_ request: ClaudeRequest, maxTokens: Int, retries: Int, timeout: Duration)
    async throws -> AnthropicStream.Answer
  {
    do {
      let urlRequest = try urlRequest(for: request, maxTokens: maxTokens, timeout: timeout)
      return try await Self.within(timeout) {
        try await attempts(urlRequest, retries: retries)
      }
    } catch {
      if Task.isCancelled { throw CancellationError() }
      let failure = Self.failure(for: error)
      Log.session.notice("API: \(failure.logCode, privacy: .public)")
      throw failure
    }
  }

  /// O que a rede ou o código lançou, só como categoria: a descrição do erro fica de fora.
  private static func failure(for error: any Error) -> OrganizationFailure {
    switch error {
    case let failure as OrganizationFailure: failure
    case let error as URLError where error.code == .timedOut: .timedOut
    case is URLError: .api(.offline)
    default: .api(.unexpected)
    }
  }

  /// O que vier primeiro: a resposta ou o fim do prazo, que cancela o pedido.
  private static func within<Value: Sendable>(
    _ limit: Duration, _ operation: @escaping @Sendable () async throws -> Value
  ) async throws -> Value {
    try await withThrowingTaskGroup(of: Value?.self) { group in
      group.addTask { try await operation() }
      group.addTask {
        try await Task.sleep(for: limit)
        return nil
      }
      defer { group.cancelAll() }
      guard let first = try await group.next(), let value = first else {
        throw OrganizationFailure.timedOut
      }
      return value
    }
  }

  private func attempts(_ request: URLRequest, retries: Int) async throws
    -> AnthropicStream.Answer
  {
    let session = URLSession(configuration: configuration)
    defer { session.invalidateAndCancel() }
    var attempt = 0
    while true {
      do {
        return try await once(request, in: session)
      } catch let rejection as HTTPRejection {
        Log.session.notice("API: HTTP \(rejection.status, privacy: .public)")
        guard attempt < retries, rejection.isTransient else {
          throw OrganizationFailure.api(rejection.failure)
        }
        attempt += 1
        let wait = rejection.retryAfter ?? backoff * attempt
        guard wait <= Self.longestWait else { throw OrganizationFailure.api(rejection.failure) }
        try await Task.sleep(for: wait)
      }
    }
  }

  private func once(_ request: URLRequest, in session: URLSession) async throws
    -> AnthropicStream.Answer
  {
    let started = ContinuousClock.now
    let (bytes, response) = try await session.bytes(for: request, delegate: RefusedRedirects())
    guard let response = response as? HTTPURLResponse else {
      throw OrganizationFailure.api(.unexpected)
    }
    guard response.statusCode == 200 else {
      throw HTTPRejection(response, body: try await Self.errorBody(bytes))
    }
    var stream = AnthropicStream()
    var line: [UInt8] = []
    // As linhas são cortadas aqui: `bytes.lines` também corta em separadores que o JSON aceita
    // dentro de um texto.
    for try await byte in bytes {
      guard byte == UInt8(ascii: "\n") else {
        line.append(byte)
        continue
      }
      try stream.consume(line)
      line.removeAll(keepingCapacity: true)
      if stream.isFinished { break }
    }
    if !stream.isFinished { try stream.consume(line) }
    var answer = try stream.answer()
    answer.usage.durationSeconds = (ContinuousClock.now - started) / .seconds(1)
    Log.session.notice("API: \(answer.usage.summary, privacy: .public)")
    onUsage?(answer.usage)
    return answer
  }

  private static func errorBody(_ bytes: URLSession.AsyncBytes) async throws -> Data {
    var data = Data()
    for try await byte in bytes {
      data.append(byte)
      if data.count >= 64_000 { break }
    }
    return data
  }

  // MARK: Pedido

  private struct Body: Encodable {
    struct Message: Encodable {
      var role: String
      var content: String
    }
    struct OutputConfig: Encodable {
      var effort: String
    }
    var model: String
    var maxTokens: Int
    var stream = true
    var system: String
    var messages: [Message]
    var outputConfig: OutputConfig?
    var fallbacks: String?
  }

  /// Os modelos para os quais a API escolhe sozinha um reserva quando recusa um pedido.
  private static let modelsWithFallback: Set<String> = [
    "claude-opus-5-5", "claude-opus-5", "claude-sonnet-5-5", "claude-fable-5-2",
    "claude-fable-5-1",
  ]

  private func urlRequest(for request: ClaudeRequest, maxTokens: Int, timeout: Duration) throws
    -> URLRequest
  {
    var result = URLRequest(url: connection.baseURL.appending(path: "v1/messages"))
    result.httpMethod = "POST"
    // Quem encerra é o prazo da chamada; o intervalo sem dados não pode vir antes dele.
    result.timeoutInterval = timeout / .seconds(1)
    result.setValue("application/json", forHTTPHeaderField: "content-type")
    result.setValue(connection.key, forHTTPHeaderField: "x-api-key")
    result.setValue(Self.version, forHTTPHeaderField: "anthropic-version")
    // Um modelo no pedido, como o das partes, vale no lugar do das Configurações.
    let model = request.model ?? connection.model
    // Só no endereço da Anthropic: outro servidor pode não conhecer o recurso.
    let hasFallback =
      connection.baseURL.host() == "api.anthropic.com" && Self.modelsWithFallback.contains(model)
    if hasFallback {
      result.setValue("server-side-fallback-2026-07-01", forHTTPHeaderField: "anthropic-beta")
    }
    let encoder = JSONEncoder()
    encoder.keyEncodingStrategy = .convertToSnakeCase
    result.httpBody = try encoder.encode(
      Body(
        model: model, maxTokens: maxTokens, system: request.instructions,
        messages: [Body.Message(role: "user", content: request.input)],
        // O Haiku 4.5 não tem o ajuste de esforço.
        outputConfig: model.hasPrefix("claude-haiku-4")
          ? nil : Body.OutputConfig(effort: request.effort.rawValue),
        fallbacks: hasFallback ? "default" : nil))
    return result
  }
}

/// Um redirecionamento não é seguido: levaria a chave e o texto para outro endereço. A
/// transcrição na nuvem (ticket 34) usa o mesmo.
final class RefusedRedirects: NSObject, URLSessionTaskDelegate {
  // Com `completionHandler`: a forma `async` deste método derruba o compilador do Swift 6.4.2.
  func urlSession(
    _ session: URLSession, task: URLSessionTask,
    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
    completionHandler: @escaping @Sendable (URLRequest?) -> Void
  ) {
    completionHandler(nil)
  }
}
