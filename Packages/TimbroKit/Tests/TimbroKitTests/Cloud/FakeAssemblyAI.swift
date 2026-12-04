import Foundation
import Synchronization

@testable import TimbroKit

/// A AssemblyAI falsa: um `URLProtocol` que guarda os pedidos e responde como o serviço, sem rede
/// nenhuma. Cada servidor tem um host próprio, para os testes correrem em paralelo.
final class FakeAssemblyAI: Sendable {
  enum Mode: Sendable, Equatable {
    case ok
    /// O pedido fica processando até alguém trocar o modo.
    case hold
    case unauthorized
    case limit
    /// Nunca termina de processar: quem decide é o prazo.
    case timeout
    case bad
    case offline
    /// O serviço aceita o pedido, mas não consegue transcrever.
    case failedToTranscribe
  }

  struct Received: Sendable {
    var url: URL
    var method: String
    var headers: [String: String]
    var body: Data

    var path: String { url.path() }
    var json: [String: Any] {
      (try? JSONSerialization.jsonObject(with: body) as? [String: Any]) ?? [:]
    }
  }

  /// Um pedido de transcrição aceito.
  struct Transcript: Sendable {
    var id: String
    var audio: String
    var speakerLabels: Bool
    var polls = 0
  }

  private struct State {
    var mode: Mode
    /// Quantas consultas respondem "processing" antes do resultado, no modo `ok`.
    var pendingPolls: Int
    var requests: [Received] = []
    var uploads: [Data] = []
    var transcripts: [String: Transcript] = [:]
    var deleted: [String] = []
    /// Falhas de DELETE que ainda vão acontecer.
    var failingDeletes = 0
    var serial = 0
  }

  let host: String
  var baseURL: URL { URL(string: "https://\(host)")! }
  private let state: Mutex<State>

  init(_ mode: Mode = .ok, pendingPolls: Int = 1) {
    host = "assemblyai-\(UUID().uuidString.lowercased()).test"
    state = Mutex(State(mode: mode, pendingPolls: pendingPolls))
    Self.servers.withLock { $0[host] = self }
  }

  /// O mesmo serviço visto depois de o app reabrir: os pedidos continuam lá, as contagens são
  /// novas, e quem ficou para trás não interfere.
  func forked(_ mode: Mode = .ok) -> FakeAssemblyAI {
    let copy = FakeAssemblyAI(mode)
    let current = state.withLock { ($0.transcripts, $0.serial) }
    copy.state.withLock {
      $0.transcripts = current.0
      $0.serial = current.1
    }
    return copy
  }

  var mode: Mode {
    get { state.withLock { $0.mode } }
    set { state.withLock { $0.mode = newValue } }
  }

  var requests: [Received] { state.withLock { $0.requests } }
  var uploads: [Data] { state.withLock { $0.uploads } }
  var submits: [Received] {
    requests.filter { $0.method == "POST" && $0.path == "/v2/transcript" }
  }
  var transcripts: [Transcript] { state.withLock { Array($0.transcripts.values) } }
  var deleted: [String] { state.withLock { $0.deleted } }

  func failDeletes(_ count: Int) { state.withLock { $0.failingDeletes = count } }

  /// Os pedidos que o serviço ainda guarda.
  var kept: [String] {
    state.withLock { state in state.transcripts.keys.filter { !state.deleted.contains($0) }.sorted()
    }
  }

  static var configuration: URLSessionConfiguration {
    let configuration = URLSessionConfiguration.ephemeral
    configuration.protocolClasses = [FakeAssemblyAIProtocol.self]
    return configuration
  }

  /// O cliente de verdade, apontado para este serviço falso.
  func client(key: String = "chave-de-teste", settings: CloudSettings = CloudSettings())
    -> AssemblyAI
  {
    AssemblyAI(
      key: key, settings: settings, baseURL: baseURL, configuration: Self.configuration,
      backoff: .milliseconds(1))
  }

  private static let servers = Mutex<[String: FakeAssemblyAI]>([:])

  fileprivate static func server(for host: String) -> FakeAssemblyAI? {
    servers.withLock { $0[host] }
  }

  // MARK: Respostas

  fileprivate enum Response {
    case json(Int, String, headers: [String: String] = [:])
    case fail(URLError.Code)
  }

  fileprivate func answer(_ request: Received) -> Response {
    state.withLock { state in
      state.requests.append(request)
      switch state.mode {
      case .offline: return .fail(.notConnectedToInternet)
      case .unauthorized:
        return .json(401, #"{"error":"Authentication error, API token missing/invalid"}"#)
      case .limit:
        return .json(429, #"{"error":"Too many requests"}"#, headers: ["retry-after": "0"])
      case .ok, .hold, .timeout, .bad, .failedToTranscribe: break
      }
      switch (request.method, request.path) {
      case ("POST", "/v2/upload"):
        state.serial += 1
        state.uploads.append(request.body)
        return .json(200, #"{"upload_url":"https://cdn.assemblyai.test/upload/\#(state.serial)"}"#)
      case ("POST", "/v2/transcript"):
        state.serial += 1
        let id = "pedido-\(state.serial)"
        state.transcripts[id] = Transcript(
          id: id, audio: request.json["audio_url"] as? String ?? "",
          speakerLabels: request.json["speaker_labels"] as? Bool ?? false)
        return .json(200, #"{"id":"\#(id)","status":"queued"}"#)
      case ("GET", "/v2/transcript"):
        return .json(200, #"{"page_details":{},"transcripts":[]}"#)
      case ("DELETE", _):
        let id = request.url.lastPathComponent
        if state.failingDeletes > 0 {
          state.failingDeletes -= 1
          return .json(400, #"{"error":"ainda processando"}"#)
        }
        guard state.transcripts[id] != nil, !state.deleted.contains(id) else {
          return .json(404, #"{"error":"Transcript lookup error"}"#)
        }
        state.deleted.append(id)
        return .json(200, #"{"id":"\#(id)","status":"completed"}"#)
      case ("GET", _):
        let id = request.url.lastPathComponent
        guard var transcript = state.transcripts[id], !state.deleted.contains(id) else {
          return .json(404, #"{"error":"Transcript lookup error"}"#)
        }
        transcript.polls += 1
        state.transcripts[id] = transcript
        if state.mode == .bad { return .json(200, "<html>nada disto é JSON</html>") }
        if state.mode == .failedToTranscribe {
          return .json(200, #"{"id":"\#(id)","status":"error","error":"Transcoding failed."}"#)
        }
        if state.mode == .hold || state.mode == .timeout || transcript.polls <= state.pendingPolls {
          return .json(200, #"{"id":"\#(id)","status":"processing"}"#)
        }
        return .json(200, Self.completed(id: id, speakerLabels: transcript.speakerLabels))
      default:
        return .json(404, #"{"error":"desconhecido"}"#)
      }
    }
  }

  /// O que o serviço falso "ouve": frases diferentes das do motor local, para o teste saber de onde
  /// o texto veio. Os tempos são em milissegundos.
  static func completed(id: String, speakerLabels: Bool) -> String {
    func words(_ text: String, from: Int, to: Int, speaker: String) -> [[String: Any]] {
      let parts = text.split(separator: " ").map(String.init)
      let step = (to - from) / max(parts.count, 1)
      return parts.enumerated().map { index, word in
        [
          "text": word, "start": from + index * step, "end": from + (index + 1) * step - 20,
          "confidence": 0.9, "speaker": speaker,
        ]
      }
    }
    var body: [String: Any] = ["id": id, "status": "completed", "speaker_labels": speakerLabels]
    if speakerLabels {
      let utterances: [(String, Int, Int, String)] = [
        ("B", 6_100, 8_400, "Nuvem: bom dia, estamos ouvindo."),
        ("A", 16_000, 19_000, "Nuvem: vou revisar o orçamento até sexta."),
        ("B", 30_200, 33_000, "Nuvem: fechado, então."),
      ]
      body["utterances"] = utterances.map { speaker, start, end, text in
        [
          "speaker": speaker, "start": start, "end": end, "text": text,
          "words": words(text, from: start, to: end, speaker: speaker),
        ]
      }
      body["text"] = utterances.map(\.3).joined(separator: " ")
    } else {
      let text = "Nuvem: bom dia, vamos começar. Nuvem: obrigado a todos!"
      body["words"] =
        words("Nuvem: bom dia, vamos começar.", from: 2_900, to: 5_400, speaker: "")
        + words("Nuvem: obrigado a todos!", from: 41_700, to: 44_000, speaker: "")
      body["text"] = text
    }
    return String(decoding: try! JSONSerialization.data(withJSONObject: body), as: UTF8.self)
  }
}

private final class FakeAssemblyAIProtocol: URLProtocol {
  override class func canInit(with request: URLRequest) -> Bool { true }
  override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
  override func stopLoading() {}

  override func startLoading() {
    guard let url = request.url, let host = url.host(),
      let server = FakeAssemblyAI.server(for: host)
    else {
      client?.urlProtocol(self, didFailWithError: URLError(.cannotFindHost))
      return
    }
    let received = FakeAssemblyAI.Received(
      url: url, method: request.httpMethod ?? "",
      headers: Dictionary(
        uniqueKeysWithValues: (request.allHTTPHeaderFields ?? [:]).map {
          ($0.key.lowercased(), $0.value)
        }),
      body: Self.body(of: request))
    switch server.answer(received) {
    case .json(let status, let body, var headers):
      headers["content-type"] = "application/json"
      let response = HTTPURLResponse(
        url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: headers)!
      client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
      client?.urlProtocol(self, didLoad: Data(body.utf8))
      client?.urlProtocolDidFinishLoading(self)
    case .fail(let code):
      client?.urlProtocol(self, didFailWithError: URLError(code))
    }
  }

  /// Dentro do `URLProtocol` o corpo chega como stream.
  private static func body(of request: URLRequest) -> Data {
    if let body = request.httpBody { return body }
    guard let stream = request.httpBodyStream else { return Data() }
    stream.open()
    defer { stream.close() }
    var result = Data()
    var buffer = [UInt8](repeating: 0, count: 65_536)
    while true {
      let read = stream.read(&buffer, maxLength: buffer.count)
      guard read > 0 else { break }
      result.append(buffer, count: read)
    }
    return result
  }
}
