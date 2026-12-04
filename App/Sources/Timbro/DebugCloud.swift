#if DEBUG
  import Foundation
  import Synchronization
  import TimbroKit

  /// A AssemblyAI do modo falso (ticket 34): um `URLProtocol` no lugar da rede, para o cliente de
  /// verdade, a compactação das faixas e a exclusão rodarem inteiros sem nada sair do Mac. Vale com
  /// `--fake-session`, `--preferences-suite` ou `TIMBRO_FAKE_CLOUD=<modo>`: assim um roteiro nunca
  /// fala com o serviço de verdade. A nuvem continua desligada até **Transcrever na nuvem** ser
  /// ligado (`settings cloud on`, ou a preferência `processing.cloudTranscription`).
  ///
  /// `ok` responde com um texto inventado que começa com "Nuvem:" (o da reunião do Meet falsa quando
  /// há sinais); `slow` deixa o pedido processando até `session cloud-ok`; `unauthorized` (401) e
  /// `limit` (429) recusam tudo; `timeout` aceita o pedido e nunca o termina (quem desiste é o
  /// prazo, 8 s; `TIMBRO_FAKE_CLOUD_DEADLINE=<s>` troca, e `slow` na abertura usa 600 s); `bad`
  /// responde algo que não é a transcrição; `offline` cai na rede, que também é o modo sem a
  /// variável. `session cloud-<modo>` troca em tempo real.
  ///
  /// O "serviço" guarda os pedidos em `<pasta de trabalho>/nuvem-falsa.json`: um Timbro aberto
  /// depois de um `kill -9`, com o mesmo `TIMBRO_FAKE_FOLDER`, encontra os mesmos pedidos. Cada
  /// pedido recebido fica em `pedidos-a-nuvem.jsonl`, sem texto nem chave.
  nonisolated final class DebugCloud: Sendable {
    enum Mode: String, Sendable {
      case ok, slow, unauthorized, limit, timeout, bad, offline
    }

    /// O modo pedido na abertura, se foi pedido.
    static let requested: Mode? = ProcessInfo.processInfo.environment["TIMBRO_FAKE_CLOUD"]
      .flatMap(Mode.init(rawValue:))

    static let shared: DebugCloud? =
      requested != nil || DebugPreferences.defaults != nil
      ? DebugCloud(mode: requested ?? .offline, folder: DebugFakes.workFolder) : nil

    /// O que o serviço falso guarda entre aberturas.
    private struct Server: Codable {
      struct Transcript: Codable {
        var speakerLabels: Bool
        /// A faixa remota de uma sessão com sinais do Meet (`session meet-signals`).
        var meeting: Bool
        var polls = 0
      }
      var serial = 0
      var transcripts: [String: Transcript] = [:]
      var deleted: [String] = []
    }

    private struct State {
      var mode: Mode
      var server: Server
      /// O que chegou nesta abertura, sem texto nem chave.
      var requests: [[String: any Sendable]] = []
    }

    private let folder: URL
    private let state: Mutex<State>

    private init(mode: Mode, folder: URL) {
      self.folder = folder
      let saved = (try? Data(contentsOf: folder.appending(path: "nuvem-falsa.json")))
        .flatMap { try? JSONDecoder().decode(Server.self, from: $0) }
      state = Mutex(State(mode: mode, server: saved ?? Server()))
    }

    var mode: Mode { state.withLock { $0.mode } }

    var configuration: URLSessionConfiguration {
      let configuration = URLSessionConfiguration.ephemeral
      configuration.protocolClasses = [DebugCloudProtocol.self]
      return configuration
    }

    /// Consultas curtas, e um prazo que um roteiro aguenta esperar.
    var limits: CloudLimits {
      var limits = CloudLimits()
      limits.pollInterval = .milliseconds(200)
      let deadline =
        ProcessInfo.processInfo.environment["TIMBRO_FAKE_CLOUD_DEADLINE"]
        .flatMap(Double.init) ?? (Self.requested == .slow ? 600 : 8)
      limits.minimumDeadline = .seconds(deadline)
      limits.baseDeadline = .seconds(deadline)
      limits.maximumDeadline = .seconds(deadline)
      return limits
    }

    /// `session cloud-<modo>`. Devolve `false` se a ação não é da nuvem falsa.
    func apply(_ action: String) -> Bool {
      guard action.hasPrefix("cloud-"),
        let mode = Mode(rawValue: String(action.dropFirst("cloud-".count)))
      else { return false }
      state.withLock { $0.mode = mode }
      return true
    }

    var debugInfo: [String: Any] {
      state.withLock {
        let server = $0.server
        return [
          "mode": $0.mode.rawValue, "calls": $0.requests.count, "requests": $0.requests,
          "transcripts": server.transcripts.count, "deleted": server.deleted.count,
          "kept": server.transcripts.keys.filter { !server.deleted.contains($0) }.count,
        ]
      }
    }

    // MARK: O serviço

    fileprivate struct Reply: Sendable {
      var status: Int
      var body: Data
      var headers: [String: String] = [:]

      static func json(_ status: Int, _ object: [String: Any], headers: [String: String] = [:])
        -> Reply
      {
        Reply(
          status: status,
          body: (try? JSONSerialization.data(withJSONObject: object)) ?? Data(), headers: headers)
      }
    }

    /// A resposta a um pedido, ou `nil` quando a rede cai.
    fileprivate func answer(_ request: URLRequest, body: Data) -> Reply? {
      let url = request.url
      let method = request.httpMethod ?? ""
      let path = url?.path() ?? ""
      let json = (try? JSONSerialization.jsonObject(with: body) as? [String: Any]) ?? [:]
      let sent = request.value(forHTTPHeaderField: "authorization")
      let stored = (try? AppCloud.vault.read()) ?? nil
      var entry: [String: any Sendable] = [
        "method": method, "path": path, "host": url?.host() ?? "", "bytes": body.count,
        "usedStoredKey": sent != nil && sent == stored,
      ]
      if method == "POST", path == "/v2/transcript" {
        entry["speakerLabels"] = json["speaker_labels"] as? Bool ?? false
        entry["language"] = json["language_code"] as? String ?? ""
        entry["models"] = json["speech_models"] as? [String] ?? []
        entry["terms"] = (json["keyterms_prompt"] as? [String])?.count ?? 0
      }
      let meeting = Self.hasMeetSignals(in: folder)
      let reply = state.withLock { state -> Reply? in
        let reply = Self.respond(
          &state.server, mode: state.mode, method: method, path: path, url: url, json: json,
          meeting: meeting)
        entry["status"] = reply?.status ?? 0
        state.requests.append(entry)
        save(state.server)
        append(entry)
        return reply
      }
      return reply
    }

    private static func respond(
      _ server: inout Server, mode: Mode, method: String, path: String, url: URL?,
      json: [String: Any], meeting: Bool
    ) -> Reply? {
      switch mode {
      case .offline: return nil
      case .unauthorized:
        return .json(401, ["error": "erro inventado pelo modo falso"])
      case .limit:
        return .json(
          429, ["error": "erro inventado pelo modo falso"], headers: ["retry-after": "0"])
      case .ok, .slow, .timeout, .bad: break
      }
      switch (method, path) {
      case ("POST", "/v2/upload"):
        server.serial += 1
        return .json(200, ["upload_url": "https://cdn.assemblyai.test/upload/\(server.serial)"])
      case ("POST", "/v2/transcript"):
        server.serial += 1
        let id = "pedido-\(server.serial)"
        let labels = json["speaker_labels"] as? Bool ?? false
        server.transcripts[id] = Server.Transcript(
          speakerLabels: labels, meeting: labels && meeting)
        return .json(200, ["id": id, "status": "queued"])
      case ("GET", "/v2/transcript"):
        return .json(200, ["page_details": [String: Any](), "transcripts": [Any]()])
      case ("DELETE", _):
        let id = url?.lastPathComponent ?? ""
        guard server.transcripts[id] != nil, !server.deleted.contains(id) else {
          return .json(404, ["error": "Transcript lookup error"])
        }
        server.deleted.append(id)
        return .json(200, ["id": id, "status": "completed"])
      case ("GET", _):
        let id = url?.lastPathComponent ?? ""
        guard var transcript = server.transcripts[id], !server.deleted.contains(id) else {
          return .json(404, ["error": "Transcript lookup error"])
        }
        transcript.polls += 1
        server.transcripts[id] = transcript
        if mode == .bad {
          return Reply(status: 200, body: Data("<html>nada disto é JSON</html>".utf8))
        }
        if mode == .slow || mode == .timeout || transcript.polls <= 2 {
          return .json(200, ["id": id, "status": "processing"])
        }
        return .json(200, completed(id: id, transcript))
      default:
        return .json(404, ["error": "desconhecido"])
      }
    }

    /// O que o serviço falso "ouve". Os tempos vão em milissegundos, como o de verdade, e cada
    /// frase começa com "Nuvem:" para o roteiro saber de onde o texto veio.
    private static func completed(id: String, _ transcript: Server.Transcript) -> [String: Any] {
      func words(_ text: String, _ start: Double, _ end: Double, speaker: String?)
        -> [[String: Any]]
      {
        let pieces = text.split(separator: " ").map(String.init)
        let step = (end - start) * 1_000 / Double(max(pieces.count, 1))
        return pieces.enumerated().map { index, piece in
          var word: [String: Any] = [
            "text": piece, "start": Int(start * 1_000 + Double(index) * step),
            "end": Int(start * 1_000 + Double(index + 1) * step) - 20, "confidence": 0.9,
          ]
          if let speaker { word["speaker"] = speaker }
          return word
        }
      }
      var body: [String: Any] = [
        "id": id, "status": "completed", "speaker_labels": transcript.speakerLabels,
      ]
      if transcript.speakerLabels {
        let lines: [(speaker: String, start: Double, end: Double, text: String)] =
          transcript.meeting
          ? DebugMeetScript.lines.map { line in
            // S1, S2 e S3 do diarizador falso viram A, B e C.
            let letter = ["S1": "A", "S2": "B", "S3": "C"][line.group] ?? line.group
            return (letter, line.start, line.end, "Nuvem: \(line.text)")
          }
          : [
            ("A", 2.4, 5.0, "Nuvem: bom dia, pode falar, estamos ouvindo."),
            ("B", 7.8, 10.5, "Nuvem: entendido, vou revisar o orçamento até sexta."),
          ]
        body["utterances"] = lines.map { line -> [String: Any] in
          [
            "speaker": line.speaker, "start": Int(line.start * 1_000),
            "end": Int(line.end * 1_000), "text": line.text, "confidence": 0.9,
            "words": words(line.text, line.start, line.end, speaker: line.speaker),
          ]
        }
        body["text"] = lines.map(\.text).joined(separator: " ")
      } else {
        let first = "Nuvem: bom dia a todos, vamos começar a reunião."
        let second = "Nuvem: preciso falar sobre o orçamento de dezembro."
        body["words"] = words(first, 1.2, 4.0, speaker: nil) + words(second, 6.5, 9.0, speaker: nil)
        body["text"] = "\(first) \(second)"
      }
      return body
    }

    /// Se a sessão mais nova do modo falso recebeu sinais do Meet.
    private static func hasMeetSignals(in folder: URL) -> Bool {
      let sessions = folder.appending(path: "Sessoes", directoryHint: .isDirectory)
      let folders =
        (try? FileManager.default.contentsOfDirectory(
          at: sessions, includingPropertiesForKeys: [.creationDateKey],
          options: .skipsHiddenFiles)) ?? []
      let newest = folders.filter(\.hasDirectoryPath).max {
        let left = (try? $0.resourceValues(forKeys: [.creationDateKey]))?.creationDate
        let right = (try? $1.resourceValues(forKeys: [.creationDateKey]))?.creationDate
        return (left ?? .distantPast) < (right ?? .distantPast)
      }
      guard let newest else { return false }
      return FileManager.default.fileExists(atPath: newest.appending(path: SignalLog.fileName).path)
    }

    private func save(_ server: Server) {
      guard let data = try? JSONEncoder().encode(server) else { return }
      try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
      try? data.write(to: folder.appending(path: "nuvem-falsa.json"), options: .atomic)
    }

    private func append(_ entry: [String: any Sendable]) {
      let file = folder.appending(path: "pedidos-a-nuvem.jsonl")
      guard var data = try? JSONSerialization.data(withJSONObject: entry, options: [.sortedKeys])
      else { return }
      data.append(0x0A)
      if let handle = try? FileHandle(forWritingTo: file) {
        defer { try? handle.close() }
        _ = try? handle.seekToEnd()
        try? handle.write(contentsOf: data)
      } else {
        try? data.write(to: file)
      }
    }
  }

  /// Responde pelo `DebugCloud`. `@unchecked`: o estado próprio é só o aviso de parada, protegido.
  nonisolated private final class DebugCloudProtocol: URLProtocol, @unchecked Sendable {
    private let stopped = Mutex(false)

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() { stopped.withLock { $0 = true } }

    override func startLoading() {
      guard let fake = DebugCloud.shared else { return fail(.notConnectedToInternet) }
      let request = request
      let pending = Pending(loading: self)
      let body = Self.body(of: request)
      Task.detached {
        // Um instante, como um serviço de verdade, para o painel mostrar a nuvem.
        try? await Task.sleep(for: .milliseconds(request.url?.path() == "/v2/upload" ? 600 : 100))
        pending.respond(fake.answer(request, body: body))
      }
    }

    /// Leva o pedido para a resposta que demora. `@unchecked`: depois do `startLoading`, só a
    /// resposta usa.
    private struct Pending: @unchecked Sendable {
      let loading: DebugCloudProtocol

      func respond(_ reply: DebugCloud.Reply?) {
        guard !loading.stopped.withLock({ $0 }) else { return }
        loading.respond(reply)
      }
    }

    private func respond(_ reply: DebugCloud.Reply?) {
      guard let reply else { return fail(.notConnectedToInternet) }
      guard let url = request.url,
        let response = HTTPURLResponse(
          url: url, statusCode: reply.status, httpVersion: "HTTP/1.1",
          headerFields: reply.headers.merging(["content-type": "application/json"]) { $1 })
      else { return fail(.badURL) }
      client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
      client?.urlProtocol(self, didLoad: reply.body)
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
      var buffer = [UInt8](repeating: 0, count: 65_536)
      while true {
        let read = stream.read(&buffer, maxLength: buffer.count)
        guard read > 0 else { break }
        result.append(buffer, count: read)
      }
      return result
    }
  }
#endif
