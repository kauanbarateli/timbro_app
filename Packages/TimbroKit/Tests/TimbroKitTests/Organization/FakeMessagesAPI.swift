import Foundation
import Synchronization

@testable import TimbroKit

/// A Messages API falsa: um `URLProtocol` que responde o que o teste mandar, sem rede nenhuma. Cada
/// servidor tem um host próprio, para os testes correrem em paralelo; quem precisa do host de
/// verdade (`api.anthropic.com`) roda em série.
final class FakeMessagesAPI: Sendable {
  struct Received: Sendable {
    var url: URL
    var method: String
    var headers: [String: String]
    var body: Data

    var json: [String: Any] {
      (try? JSONSerialization.jsonObject(with: body) as? [String: Any]) ?? [:]
    }
    var model: String? { json["model"] as? String }
    var system: String { json["system"] as? String ?? "" }
    /// O texto da única mensagem do pedido.
    var input: String {
      ((json["messages"] as? [[String: Any]])?.first?["content"] as? String) ?? ""
    }
    var effort: String? { (json["output_config"] as? [String: Any])?["effort"] as? String }
    /// O pedido como o `EchoClaude` o lê.
    var claudeRequest: ClaudeRequest {
      ClaudeRequest(instructions: system, input: input, effort: effort == "low" ? .low : .medium)
    }
  }

  enum Response: Sendable {
    /// Um stream completo com o texto em pedaços.
    case stream(String, stopReason: String = "end_turn", model: String = "claude-opus-5-5")
    /// Os objetos de cada linha `data:`, como o teste quiser.
    case events([String])
    /// Um erro da API: o status, o tipo e a mensagem.
    case error(
      Int, type: String, message: String = "erro de teste", code: String? = nil,
      headers: [String: String] = [:])
    case raw(Int, String)
    case fail(URLError.Code)
    case redirect(String)
    /// Nunca responde.
    case hang
  }

  typealias Script = @Sendable (Received, Int) throws -> Response

  let host: String
  var baseURL: URL { URL(string: "https://\(host)")! }
  private let script: Script
  private let received = Mutex<[Received]>([])

  var requests: [Received] { received.withLock { $0 } }

  init(host: String = "api-\(UUID().uuidString.lowercased()).test", _ script: @escaping Script) {
    self.host = host
    self.script = script
    Self.servers.withLock { $0[host] = self }
  }

  convenience init(_ response: Response) {
    self.init { _, _ in response }
  }

  /// Uma sessão que só fala com os servidores falsos.
  static var configuration: URLSessionConfiguration {
    let configuration = URLSessionConfiguration.ephemeral
    configuration.protocolClasses = [FakeMessagesProtocol.self]
    return configuration
  }

  private static let servers = Mutex<[String: FakeMessagesAPI]>([:])

  fileprivate static func server(for host: String) -> FakeMessagesAPI? {
    servers.withLock { $0[host] }
  }

  fileprivate func answer(_ request: Received) -> Response {
    let count = received.withLock {
      $0.append(request)
      return $0.count
    }
    return (try? script(request, count)) ?? .fail(.unknown)
  }

  // MARK: O que sai pelo fio

  static func events(for text: String, stopReason: String, model: String) -> [String] {
    var result = [
      #"{"type":"message_start","message":{"model":\#(json(model)),"usage":{"input_tokens":120,"cache_creation_input_tokens":7,"cache_read_input_tokens":3,"output_tokens":1}}}"#,
      #"{"type":"ping"}"#,
      #"{"type":"content_block_start","index":0,"content_block":{"type":"thinking","thinking":""}}"#,
      #"{"type":"content_block_delta","index":0,"delta":{"type":"thinking_delta","thinking":"PENSAMENTO"}}"#,
      #"{"type":"content_block_delta","index":0,"delta":{"type":"signature_delta","signature":"abc"}}"#,
      #"{"type":"content_block_stop","index":0}"#,
      #"{"type":"content_block_start","index":1,"content_block":{"type":"text","text":""}}"#,
    ]
    var rest = Substring(text)
    while !rest.isEmpty {
      result.append(textDelta(String(rest.prefix(17)), index: 1))
      rest = rest.dropFirst(17)
    }
    result += [
      #"{"type":"content_block_stop","index":1}"#,
      #"{"type":"message_delta","delta":{"stop_reason":\#(json(stopReason)),"stop_sequence":null},"usage":{"output_tokens":42}}"#,
      #"{"type":"message_stop"}"#,
    ]
    return result
  }

  static func textDelta(_ text: String, index: Int) -> String {
    #"{"type":"content_block_delta","index":\#(index),"delta":{"type":"text_delta","text":\#(json(text))}}"#
  }

  static func json(_ text: String) -> String {
    String(decoding: try! JSONEncoder().encode(text), as: UTF8.self)
  }

  static func sse(_ events: [String]) -> Data {
    Data(
      events.map { event in
        let type = event.firstRange(of: #""type":""#).map { range in
          String(event[range.upperBound...].prefix { $0 != "\"" })
        }
        return "event: \(type ?? "message")\ndata: \(event)\n\n"
      }.joined().utf8)
  }
}

private final class FakeMessagesProtocol: URLProtocol {
  override class func canInit(with request: URLRequest) -> Bool { true }
  override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
  override func stopLoading() {}

  override func startLoading() {
    guard let url = request.url, let host = url.host(),
      let server = FakeMessagesAPI.server(for: host)
    else {
      client?.urlProtocol(self, didFailWithError: URLError(.cannotFindHost))
      return
    }
    let received = FakeMessagesAPI.Received(
      url: url, method: request.httpMethod ?? "",
      headers: Dictionary(
        uniqueKeysWithValues: (request.allHTTPHeaderFields ?? [:]).map {
          ($0.key.lowercased(), $0.value)
        }),
      body: Self.body(of: request))
    switch server.answer(received) {
    case .stream(let text, let stopReason, let model):
      send(
        200,
        FakeMessagesAPI.sse(
          FakeMessagesAPI.events(for: text, stopReason: stopReason, model: model)),
        type: "text/event-stream")
    case .events(let events):
      send(200, FakeMessagesAPI.sse(events), type: "text/event-stream")
    case .error(let status, let type, let message, let code, let headers):
      let details = code.map { #","details":{"error_code":\#(FakeMessagesAPI.json($0))}"# } ?? ""
      let body =
        #"{"type":"error","error":{"type":\#(FakeMessagesAPI.json(type)),"message":\#(FakeMessagesAPI.json(message))\#(details)},"request_id":"req_teste"}"#
      send(status, Data(body.utf8), type: "application/json", headers: headers)
    case .raw(let status, let body):
      send(status, Data(body.utf8), type: "text/html")
    case .fail(let code):
      client?.urlProtocol(self, didFailWithError: URLError(code))
    case .redirect(let target):
      let response = HTTPURLResponse(
        url: url, statusCode: 307, httpVersion: "HTTP/1.1", headerFields: ["location": target])!
      var next = request
      next.url = URL(string: target)
      client?.urlProtocol(self, wasRedirectedTo: next, redirectResponse: response)
      client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
      client?.urlProtocolDidFinishLoading(self)
    case .hang:
      break
    }
  }

  /// Em dois pedaços, como uma rede de verdade entrega.
  private func send(_ status: Int, _ data: Data, type: String, headers: [String: String] = [:]) {
    var fields = headers
    fields["content-type"] = type
    let response = HTTPURLResponse(
      url: request.url!, statusCode: status, httpVersion: "HTTP/1.1", headerFields: fields)!
    client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
    let half = data.count / 2 + 1
    client?.urlProtocol(self, didLoad: data.prefix(half))
    if data.count > half { client?.urlProtocol(self, didLoad: data.dropFirst(half)) }
    client?.urlProtocolDidFinishLoading(self)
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
