#if DEBUG
  import Foundation
  import Synchronization
  import TimbroKit

  /// A Messages API do modo falso (ticket 21): um `URLProtocol` no lugar da rede, para o
  /// `AnthropicAPI` de verdade rodar inteiro sem nada sair do Mac. Vale no `--fake-session` e com
  /// `TIMBRO_FAKE_API=<modo>`; com o `--fake-session` sozinho, a API fica sem rede (`offline`), e a
  /// organização só existe com a variável (ou `TIMBRO_FAKE_CLAUDE`), para os outros roteiros
  /// continuarem iguais.
  ///
  /// `ok` responde na hora com um texto inventado; `slow` segura a resposta até `session api-ok`;
  /// `unauthorized` (401), `limit` (429 com o limite de gasto), `overloaded` (529, que o cliente
  /// tenta mais duas vezes), `timeout`, `bad` (resposta cortada) e `offline` falham como a de
  /// verdade; `session api-<modo>` troca o modo em tempo real.
  nonisolated final class DebugAPI: Sendable {
    enum Mode: String, Sendable {
      case ok, slow, unauthorized, limit, overloaded, timeout, bad, offline
    }

    /// O modo pedido na abertura, se foi pedido.
    static let requested: Mode? = ProcessInfo.processInfo.environment["TIMBRO_FAKE_API"]
      .flatMap(Mode.init(rawValue:))

    static let shared: DebugAPI? =
      requested != nil || CommandLine.arguments.contains("--fake-session")
      ? DebugAPI(mode: requested ?? .offline) : nil

    private struct State {
      var mode: Mode
      /// O que chegou, sem o texto nem a chave.
      var requests: [[String: any Sendable]] = []
    }

    private let state: Mutex<State>

    init(mode: Mode) { state = Mutex(State(mode: mode)) }

    var mode: Mode { state.withLock { $0.mode } }

    var configuration: URLSessionConfiguration {
      let configuration = URLSessionConfiguration.ephemeral
      configuration.protocolClasses = [DebugAPIProtocol.self]
      return configuration
    }

    /// `session api-<modo>`. Devolve `false` se a ação não é da API falsa.
    func apply(_ action: String) -> Bool {
      guard action.hasPrefix("api-"),
        let mode = Mode(rawValue: String(action.dropFirst("api-".count)))
      else { return false }
      state.withLock { $0.mode = mode }
      return true
    }

    var debugInfo: [String: Any] {
      state.withLock {
        ["mode": $0.mode.rawValue, "calls": $0.requests.count, "requests": $0.requests]
      }
    }

    /// Anota o pedido: quem, com que modelo e se com a chave do cofre — nunca a chave.
    fileprivate func record(_ request: URLRequest, body: [String: Any]) {
      let stored = (try? AppAPI.vault.read()) ?? nil
      let sent = request.value(forHTTPHeaderField: "x-api-key")
      let text = (body["messages"] as? [[String: Any]])?.first?["content"] as? String ?? ""
      let entry: [String: any Sendable] = [
        "host": request.url?.host() ?? "", "path": request.url?.path() ?? "",
        "model": body["model"] as? String ?? "",
        "effort": (body["output_config"] as? [String: Any])?["effort"] as? String ?? "",
        "fallback": body["fallbacks"] as? String ?? "",
        "usedStoredKey": sent != nil && sent == stored,
        "isConnectionTest": text == "Teste de conexão do Timbro.",
        "characters": text.count,
      ]
      state.withLock { $0.requests.append(entry) }
    }
  }

  /// Responde pelo `DebugAPI`. `@unchecked`: o estado próprio é só o aviso de parada, protegido.
  nonisolated private final class DebugAPIProtocol: URLProtocol, @unchecked Sendable {
    private let stopped = Mutex(false)

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() { stopped.withLock { $0 = true } }

    override func startLoading() {
      guard let fake = DebugAPI.shared else { return fail(.notConnectedToInternet) }
      let body =
        (try? JSONSerialization.jsonObject(with: Self.body(of: request)) as? [String: Any]) ?? [:]
      fake.record(request, body: body)
      let system = body["system"] as? String ?? ""
      let input = (body["messages"] as? [[String: Any]])?.first?["content"] as? String ?? ""
      let pending = Pending(loading: self)
      Task.detached {
        while fake.mode == .slow, !pending.isStopped {
          try? await Task.sleep(for: .milliseconds(100))
        }
        // Um instante, como uma resposta de verdade, para o **Organizando** ser visto.
        try? await Task.sleep(for: .milliseconds(600))
        pending.respond(fake.mode, system: system, input: input)
      }
    }

    /// Leva o pedido para a resposta que demora. O compilador recusa a instância do `URLProtocol`
    /// capturada direto; `@unchecked`: depois do `startLoading`, só a resposta usa.
    private struct Pending: @unchecked Sendable {
      let loading: DebugAPIProtocol

      var isStopped: Bool { loading.stopped.withLock { $0 } }

      func respond(_ mode: DebugAPI.Mode, system: String, input: String) {
        guard !isStopped else { return }
        loading.respond(mode, system: system, input: input)
      }
    }

    private func respond(_ mode: DebugAPI.Mode, system: String, input: String) {
      switch mode {
      case .unauthorized:
        send(401, error: "authentication_error")
      case .limit:
        send(429, error: "rate_limit_error", code: "enforced_spend_limit_reached")
      case .overloaded:
        send(529, error: "overloaded_error", headers: ["retry-after": "0"])
      case .timeout: fail(.timedOut)
      case .offline: fail(.notConnectedToInternet)
      case .bad: stream("## Resumo\nResposta cortada no meio")
      case .ok, .slow:
        stream(
          system.contains("##")
            ? DebugClaude.answer(
              to: ClaudeRequest(instructions: system, input: input, effort: .low)) : "ok")
      }
    }

    private func stream(_ text: String) {
      let events: [[String: Any]] = [
        [
          "type": "message_start",
          "message": ["model": "claude-opus-5-5", "usage": ["input_tokens": 900]],
        ],
        [
          "type": "content_block_start", "index": 0, "content_block": ["type": "text", "text": ""],
        ],
        [
          "type": "content_block_delta", "index": 0, "delta": ["type": "text_delta", "text": text],
        ],
        ["type": "content_block_stop", "index": 0],
        [
          "type": "message_delta", "delta": ["stop_reason": "end_turn"],
          "usage": ["output_tokens": 400],
        ],
        ["type": "message_stop"],
      ]
      let body = events.compactMap { event in
        (try? JSONSerialization.data(withJSONObject: event))
          .map { "data: \(String(decoding: $0, as: UTF8.self))\n\n" }
      }.joined()
      send(200, Data(body.utf8), type: "text/event-stream")
    }

    private func send(
      _ status: Int, error: String, code: String? = nil, headers: [String: String] = [:]
    ) {
      var detail: [String: Any] = ["type": error, "message": "erro inventado pelo modo falso"]
      if let code { detail["details"] = ["error_code": code] }
      let body =
        (try? JSONSerialization.data(withJSONObject: ["type": "error", "error": detail])) ?? Data()
      send(status, body, type: "application/json", headers: headers)
    }

    private func send(_ status: Int, _ body: Data, type: String, headers: [String: String] = [:]) {
      guard let url = request.url,
        let response = HTTPURLResponse(
          url: url, statusCode: status, httpVersion: "HTTP/1.1",
          headerFields: headers.merging(["content-type": type]) { $1 })
      else { return fail(.badURL) }
      client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
      client?.urlProtocol(self, didLoad: body)
      client?.urlProtocolDidFinishLoading(self)
    }

    private func fail(_ code: URLError.Code) {
      client?.urlProtocol(self, didFailWithError: URLError(code))
    }

    /// Dentro do `URLProtocol` o corpo chega como stream.
    private static func body(of request: URLRequest) -> Data {
      if let body = request.httpBody { return body }
      guard let stream = request.httpBodyStream else { return Data() }
      stream.open()
      defer { stream.close() }
      var result = Data()
      var buffer = [UInt8](repeating: 0, count: 4096)
      while true {
        let read = stream.read(&buffer, maxLength: buffer.count)
        guard read > 0 else { break }
        result.append(buffer, count: read)
      }
      return result
    }
  }
#endif
