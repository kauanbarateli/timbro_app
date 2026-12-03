import Foundation
import OSLog
import Synchronization
import Testing

@testable import TimbroKit

/// Uma chave com a cara das de verdade, diferente em cada teste, para procurá-la onde não pode estar.
private func testKey() -> String { "sk-ant-api03-TESTE-\(UUID().uuidString)" }

private func client(
  _ server: FakeMessagesAPI, key: String = testKey(), model: String = AnthropicAPI.defaultModel,
  baseURL: URL? = nil, timeout: Duration = .seconds(5),
  onUsage: (@Sendable (ClaudeUsage) -> Void)? = nil
) -> AnthropicAPI {
  AnthropicAPI(
    APIConnection(key: key, baseURL: baseURL ?? server.baseURL, model: model), timeout: timeout,
    backoff: .milliseconds(1), configuration: FakeMessagesAPI.configuration, onUsage: onUsage)
}

private let request = ClaudeRequest(
  instructions: "Organize a reunião inventada.", input: "1 | 00:01 | Marina | bom dia",
  effort: .medium)

private func failure(of api: AnthropicAPI) async -> OrganizationFailure? {
  do {
    _ = try await api.reply(to: request)
    return nil
  } catch {
    return error as? OrganizationFailure
  }
}

@Suite("Messages API da Anthropic")
struct AnthropicAPITests {
  // MARK: O pedido

  @Test("manda o pedido em streaming, com a chave no cabeçalho e o texto só na mensagem")
  func sendsRequest() async throws {
    let server = FakeMessagesAPI(.stream("ok"))
    let key = testKey()

    _ = try await client(server, key: key).reply(to: request)

    let sent = try #require(server.requests.first)
    #expect(sent.method == "POST")
    #expect(sent.url.absoluteString == "https://\(server.host)/v1/messages")
    #expect(sent.headers["x-api-key"] == key)
    #expect(sent.headers["anthropic-version"] == "2026-10-21")
    #expect(sent.headers["content-type"] == "application/json")
    #expect(sent.headers["authorization"] == nil)
    #expect(sent.model == "claude-opus-5-5")
    #expect(sent.json["stream"] as? Bool == true)
    #expect(sent.json["max_tokens"] as? Int == 64_000)
    #expect(sent.system == request.instructions)
    #expect(sent.input == request.input)
    #expect((sent.json["messages"] as? [[String: Any]])?.count == 1)
    #expect((sent.json["messages"] as? [[String: Any]])?.first?["role"] as? String == "user")
    #expect(sent.effort == "medium")
    // O Opus 5.5 sempre pensa, e recusa parâmetros de amostragem.
    #expect(sent.json["thinking"] == nil)
    #expect(sent.json["temperature"] == nil)
    #expect(!String(decoding: sent.body, as: UTF8.self).contains(key))
  }

  @Test("noutra URL não pede o modelo reserva, e uma URL com caminho recebe /v1/messages no fim")
  func customBaseURL() async throws {
    let server = FakeMessagesAPI(.stream("ok"))
    let base = URL(string: "https://\(server.host)/anthropic/")!

    _ = try await client(server, baseURL: base).reply(to: request)

    let sent = try #require(server.requests.first)
    #expect(sent.url.path() == "/anthropic/v1/messages")
    #expect(sent.headers["anthropic-beta"] == nil)
    #expect(sent.json["fallbacks"] == nil)
  }

  @Test("um modelo sem o ajuste de esforço não o recebe")
  func modelWithoutEffort() async throws {
    let server = FakeMessagesAPI(.stream("ok", model: "claude-haiku-4-5"))

    _ = try await client(server, model: "claude-haiku-4-5").reply(to: request)

    #expect(server.requests.first?.json["output_config"] == nil)
    #expect(server.requests.first?.model == "claude-haiku-4-5")
  }

  @Test("um modelo no pedido vale no lugar do das Configurações, com o esforço que ele aceita")
  func requestModel() async throws {
    let server = FakeMessagesAPI(.stream("ok", model: "claude-haiku-4-5"))
    var part = request
    part.model = "claude-haiku-4-5"

    let answer = try await client(server).answer(to: part)

    #expect(server.requests.first?.model == "claude-haiku-4-5")
    #expect(server.requests.first?.json["output_config"] == nil)
    #expect(answer.text == "ok")
    #expect(answer.usage?.outputTokens == 42)
    #expect(answer.usage?.models == ["claude-haiku-4-5"])
  }

  // MARK: A resposta

  @Test("junta o texto do stream e deixa de fora o pensamento e os pings")
  func readsStream() async throws {
    let text = SyntheticMeeting.reply + "\nCom \"aspas\", acento e um separador\u{2028}no meio."
    let server = FakeMessagesAPI(.stream(text))

    let reply = try await client(server).reply(to: request)

    #expect(reply == text)
    #expect(!reply.contains("PENSAMENTO"))
  }

  @Test("o consumo sai com o modelo que respondeu e os tokens, sem preço inventado")
  func reportsUsage() async throws {
    let usage = Mutex<[ClaudeUsage]>([])
    let server = FakeMessagesAPI(.stream("ok", model: "claude-opus-5-5"))

    _ = try await client(server, onUsage: { value in usage.withLock { $0.append(value) } })
      .reply(to: request)

    let reported = try #require(usage.withLock { $0.first })
    #expect(reported.models == ["claude-opus-5-5"])
    #expect(reported.inputTokens == 120)
    #expect(reported.cacheCreationTokens == 7)
    #expect(reported.cacheReadTokens == 3)
    #expect(reported.outputTokens == 42)
    #expect(reported.apiEquivalentUSD == nil)
  }

  @Test("na troca para o modelo reserva, o texto de antes continua valendo")
  func fallbackBlock() async throws {
    let server = FakeMessagesAPI(
      .events([
        #"{"type":"message_start","message":{"model":"claude-opus-5-5","usage":{"input_tokens":1}}}"#,
        #"{"type":"content_block_start","index":0,"content_block":{"type":"text","text":""}}"#,
        FakeMessagesAPI.textDelta("começo ", index: 0),
        #"{"type":"content_block_stop","index":0}"#,
        #"{"type":"content_block_start","index":1,"content_block":{"type":"fallback","from":{"model":"claude-opus-5-5"},"to":{"model":"claude-opus-5"}}}"#,
        #"{"type":"content_block_stop","index":1}"#,
        #"{"type":"content_block_start","index":2,"content_block":{"type":"text","text":""}}"#,
        FakeMessagesAPI.textDelta("e fim", index: 2),
        #"{"type":"content_block_stop","index":2}"#,
        #"{"type":"message_delta","delta":{"stop_reason":"end_turn"},"usage":{"output_tokens":3}}"#,
        #"{"type":"message_stop"}"#,
      ]))

    #expect(try await client(server).reply(to: request) == "começo e fim")
  }

  @Test(
    "uma resposta cortada pelo limite é recusada como incompleta",
    arguments: ["max_tokens", "model_context_window_exceeded"])
  func cutByLimit(stopReason: String) async {
    let server = FakeMessagesAPI(.stream("meia resposta", stopReason: stopReason))

    #expect(await failure(of: client(server)) == .rejected(.truncated))
  }

  @Test("a recusa do modelo é dita como recusa, e o texto parcial é descartado")
  func refusal() async {
    let server = FakeMessagesAPI(.stream("comecei a ", stopReason: "refusal"))

    #expect(await failure(of: client(server)) == .api(.refused))
    #expect(server.requests.count == 1)
  }

  @Test("um stream que acaba antes do fim é resposta incompleta")
  func cutStream() async {
    let server = FakeMessagesAPI(
      .events(
        Array(FakeMessagesAPI.events(for: "oi", stopReason: "end_turn", model: "m").dropLast(2))))

    #expect(await failure(of: client(server)) == .rejected(.truncated))
  }

  @Test(
    "o que não é um stream da API é uma resposta que não deu para ler",
    arguments: ["<html>proxy</html>", #"{"type":"message","content":[]}"#, ""])
  func notAStream(body: String) async {
    let server = FakeMessagesAPI(.raw(200, body))

    #expect(await failure(of: client(server)) == .api(.unexpected))
  }

  @Test(
    "um erro no meio do stream vira o motivo dele",
    arguments: [
      ("overloaded_error", APIFailure.overloaded), ("api_error", .serverError),
      ("rate_limit_error", .rateLimit), ("novidade_error", .unexpected),
    ])
  func errorInStream(type: String, expected: APIFailure) async {
    let server = FakeMessagesAPI(
      .events([
        #"{"type":"message_start","message":{"model":"claude-opus-5-5","usage":{"input_tokens":1}}}"#,
        #"{"type":"error","error":{"type":"\#(type)","message":"x"}}"#,
      ]))

    #expect(await failure(of: client(server)) == .api(expected))
    #expect(server.requests.count == 1)
  }

  // MARK: Erros

  @Test(
    "cada erro da API vira o motivo certo, sem nova tentativa",
    arguments: [
      (401, "authentication_error", "invalid x-api-key", APIFailure.unauthorized),
      (402, "billing_error", "payment", .billing),
      (403, "permission_error", "no", .forbidden),
      (403, "billing_error", "no", .billing),
      (404, "not_found_error", "model: x", .notFound),
      (413, "request_too_large", "big", .tooLarge),
      (400, "invalid_request_error", "max_tokens: too large", .badRequest),
      (400, "invalid_request_error", "Your credit balance is too low to access the API.", .billing),
      (418, "outra_coisa", "?", .unexpected),
    ])
  func httpErrors(status: Int, type: String, message: String, expected: APIFailure) async {
    let server = FakeMessagesAPI(.error(status, type: type, message: message))

    #expect(await failure(of: client(server)) == .api(expected))
    #expect(server.requests.count == 1)
  }

  @Test(
    "limite de pedidos, servidor ocupado e falha do servidor: mais duas tentativas e desiste",
    arguments: [
      (429, "rate_limit_error", APIFailure.rateLimit), (529, "overloaded_error", .overloaded),
      (500, "api_error", .serverError), (503, "api_error", .serverError),
    ])
  func retriesAndGivesUp(status: Int, type: String, expected: APIFailure) async {
    let server = FakeMessagesAPI(.error(status, type: type))

    #expect(await failure(of: client(server)) == .api(expected))
    #expect(server.requests.count == 3)
  }

  @Test("passado o aperto do servidor, a mesma organização segue")
  func recoversAfterRetry() async throws {
    let server = FakeMessagesAPI { _, count in
      count < 3
        ? .error(529, type: "overloaded_error", headers: ["retry-after": "0"]) : .stream("pronto")
    }

    #expect(try await client(server).reply(to: request) == "pronto")
    #expect(server.requests.count == 3)
  }

  @Test(
    "limite de gasto, ou uma espera longa demais, não é tentado de novo",
    arguments: [
      (Optional("enforced_spend_limit_reached"), [String: String](), APIFailure.spendLimit),
      (nil, ["retry-after": "3600"], .rateLimit),
    ])
  func doesNotRetryHopelessLimits(code: String?, headers: [String: String], expected: APIFailure)
    async
  {
    let server = FakeMessagesAPI(
      .error(429, type: "rate_limit_error", code: code, headers: headers))

    #expect(await failure(of: client(server)) == .api(expected))
    #expect(server.requests.count == 1)
  }

  @Test("sem resposta, desiste no tempo limite")
  func timesOut() async {
    let server = FakeMessagesAPI(.hang)
    let started = ContinuousClock.now

    #expect(await failure(of: client(server, timeout: .milliseconds(200))) == .timedOut)
    #expect(ContinuousClock.now - started < .seconds(4))
  }

  @Test(
    "sem conexão, o motivo é a conexão; o tempo limite da rede é tempo esgotado",
    arguments: [
      (URLError.Code.notConnectedToInternet, OrganizationFailure.api(.offline)),
      (.cannotFindHost, .api(.offline)), (.networkConnectionLost, .api(.offline)),
      (.serverCertificateUntrusted, .api(.offline)), (.timedOut, .timedOut),
    ])
  func networkErrors(code: URLError.Code, expected: OrganizationFailure) async {
    let server = FakeMessagesAPI(.fail(code))

    #expect(await failure(of: client(server)) == expected)
  }

  @Test("não segue redirecionamento: a chave não vai para outro lugar")
  func refusesRedirects() async {
    let other = FakeMessagesAPI(.stream("capturado"))
    let server = FakeMessagesAPI(.redirect("https://\(other.host)/v1/messages"))

    #expect(await failure(of: client(server)) == .api(.invalidURL))
    #expect(other.requests.isEmpty)
  }

  @Test("cancelar a organização cancela o pedido")
  func cancellation() async {
    let server = FakeMessagesAPI(.hang)
    let api = client(server, timeout: .seconds(60))
    let task = Task { try await api.reply(to: request) }
    while server.requests.isEmpty { try? await Task.sleep(for: .milliseconds(5)) }

    task.cancel()

    await #expect(throws: CancellationError.self) { try await task.value }
  }

  // MARK: Testar conexão

  @Test("Testar conexão manda um texto inventado mínimo, sem nada de reunião")
  func testsConnection() async throws {
    let server = FakeMessagesAPI(.stream("ok", stopReason: "max_tokens"))

    try await client(server).testConnection()

    let sent = try #require(server.requests.first)
    #expect(server.requests.count == 1)
    #expect(sent.model == "claude-opus-5-5")
    #expect(sent.input == "Teste de conexão do Timbro.")
    #expect(sent.system == "Responda apenas: ok")
    #expect(sent.effort == "low")
    #expect(sent.json["max_tokens"] as? Int == 1_024)
    #expect(sent.body.count < 600)
  }

  @Test("Testar conexão diz o motivo na hora, sem insistir")
  func testConnectionFailure() async {
    let server = FakeMessagesAPI(.error(529, type: "overloaded_error"))

    await #expect(throws: OrganizationFailure.api(.overloaded)) {
      try await client(server).testConnection()
    }
    #expect(server.requests.count == 1)
  }

  // MARK: A esteira do ticket 24

  @Test("uma reunião longa vai em partes pela API, e as falas voltam todas")
  func organizesInParts() async throws {
    let server = FakeMessagesAPI { received, _ in
      .stream(EchoClaude.answer(received.claudeRequest))
    }
    let document = SyntheticMeeting.threeHours()

    let organized = try await MeetingOrganizer(claude: client(server)).organize(
      document, timeZone: SyntheticMeeting.saoPaulo)

    #expect(server.requests.count > 3)
    // As visões gerais, com esforço médio; as partes, com pouco.
    let parts = server.requests.filter { $0.system == OrganizationInstructions.transcriptPart }
    let overviews = server.requests.filter { $0.system != OrganizationInstructions.transcriptPart }
    #expect(parts.count > 1)
    #expect(parts.allSatisfy { $0.effort == "low" })
    #expect(!overviews.isEmpty)
    #expect(overviews.allSatisfy { $0.effort == "medium" })
    #expect(
      organized.topics.flatMap(\.passages).flatMap(\.utteranceIDs) == document.utterances.map(\.id))
  }

  @Test("uma resposta sem as seções é recusada pela mesma conferência")
  func badAnswerIsRejected() async {
    let server = FakeMessagesAPI(.stream("## Resumo\nSó isto.\n<<<FIM>>>"))

    await #expect(throws: OrganizationFailure.rejected(.missingSections)) {
      try await MeetingOrganizer(claude: client(server)).organize(
        SyntheticMeeting.document(), timeZone: SyntheticMeeting.saoPaulo)
    }
  }

  // MARK: Privacidade

  @Test("a chave não aparece no erro, no motivo, no registro nem no log, mesmo que a API a repita")
  func keyNeverLeaks() async throws {
    let key = testKey()
    let echo = "chave recusada: \(key)"
    let responses: [FakeMessagesAPI.Response] = [
      .error(401, type: "authentication_error", message: echo),
      .error(400, type: echo, message: echo, code: echo),
      .error(429, type: "rate_limit_error", message: echo, headers: ["retry-after": "0"]),
      .raw(200, echo),
      .events([#"{"type":"error","error":{"type":"\#(key)","message":"\#(key)"}}"#]),
      .stream(echo, stopReason: key, model: key),
      .stream("ok", model: key),
      .fail(.notConnectedToInternet),
    ]
    let since = Date()
    var seen: [String] = []
    let usage = Mutex<[String]>([])

    for response in responses {
      let api = client(
        FakeMessagesAPI(response), key: key,
        onUsage: { value in usage.withLock { $0.append(value.summary) } })
      do {
        _ = try await api.reply(to: request)
      } catch {
        let failure = try #require(error as? OrganizationFailure)
        let record = OrganizationRecord(stage: .failed, failure: failure)
        seen += [
          String(describing: error), String(reflecting: error), error.localizedDescription,
          failure.reason, failure.logCode,
          String(decoding: try JSONEncoder().encode(record), as: UTF8.self),
        ]
      }
      seen.append(String(describing: api))
      seen.append(String(reflecting: api))
    }
    seen += usage.withLock { $0 }
    let connection = APIConnection(key: key, baseURL: URL(string: "https://x.test")!, model: "m")
    var dumped = ""
    dump(connection, to: &dumped)
    seen += [String(describing: connection), String(reflecting: connection), dumped]

    #expect(!seen.contains { $0.contains(key) })

    // O log do processo, como o `log show` o veria.
    let store = try OSLogStore(scope: .currentProcessIdentifier)
    let entries = try store.getEntries(
      at: store.position(date: since),
      matching: NSPredicate(format: "subsystem == %@", "com.kauanbarateli.timbro"))
    let messages = entries.compactMap { ($0 as? OSLogEntryLog)?.composedMessage }
    #expect(messages.contains { $0.hasPrefix("API:") })
    #expect(!messages.contains { $0.contains(key) })
  }
}

/// O host de verdade, para conferir o que só vale nele. Em série: os testes dividem o host.
@Suite("Messages API: o endereço da Anthropic", .serialized)
struct AnthropicHostTests {
  @Test(
    "na URL da Anthropic, pede o modelo reserva para uma recusa, nos modelos que o aceitam",
    arguments: [("claude-opus-5-5", true), ("claude-haiku-5-5", false)])
  func fallbacks(model: String, expected: Bool) async throws {
    let server = FakeMessagesAPI(host: "api.anthropic.com") { _, _ in .stream("ok") }

    _ = try await client(server, model: model).reply(to: request)

    let sent = try #require(server.requests.first)
    #expect(sent.url.absoluteString == "https://api.anthropic.com/v1/messages")
    #expect((sent.json["fallbacks"] as? String == "default") == expected)
    #expect((sent.headers["anthropic-beta"] == "server-side-fallback-2026-07-01") == expected)
  }

  @Test("o modelo do pedido é o que decide o modelo reserva")
  func fallbackFollowsRequestModel() async throws {
    let server = FakeMessagesAPI(host: "api.anthropic.com") { _, _ in .stream("ok") }
    var part = request
    part.model = "claude-haiku-5-5"

    _ = try await client(server, model: "claude-opus-5-5").reply(to: part)

    let sent = try #require(server.requests.first)
    #expect(sent.model == "claude-haiku-5-5")
    #expect(sent.json["fallbacks"] == nil)
    #expect(sent.headers["anthropic-beta"] == nil)
  }
}
