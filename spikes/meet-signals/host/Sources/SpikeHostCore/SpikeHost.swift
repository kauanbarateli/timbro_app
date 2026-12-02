import Foundation

/// O "app" simulado da Prova B: registra tudo e responde o mínimo do contrato v1 conforme o modo.
///
/// Mensagens fora do contrato, só da prova:
/// - `diag` com `event`: eventos da extensão (partida do background, visibilidade da aba). Vão para o `sinais.jsonl`.
///   Com `event: "scenario"`, trocam o cenário em curso.
/// - `dom.sample` e `dom.trace`: arquivos grandes. Vão para `<cenário>/dom/` e `<cenário>/trace/` e recebem `diag.ack`.
public struct SpikeHost {
  private let recorder: Recorder
  private let control: ControlStore
  private let now: @Sendable () -> Int64
  private var currentLinkId: String?

  public init(
    recorder: Recorder,
    control: ControlStore,
    now: @escaping @Sendable () -> Int64 = { Int64(Date().timeIntervalSince1970 * 1000) }
  ) {
    self.recorder = recorder
    self.control = control
    self.now = now
  }

  /// O timbro-bridge sem o app descobre o problema ao abrir o socket e avisa antes de qualquer mensagem.
  public func startupReplies() -> [Data] {
    control.load().mode == .appClosed ? [Self.encode(Self.bridgeError)] : []
  }

  public mutating func handle(frame: Data) -> [Data] {
    let receivedAt = now()
    var current = control.load()

    guard let parsed = try? JSONSerialization.jsonObject(with: frame) as? [String: Any] else {
      recorder.appendUnparseable(scenario: current.scenario, receivedAt: receivedAt, bytes: frame)
      return []
    }
    let type = parsed["type"] as? String ?? ""

    switch type {
    case "dom.sample", "dom.trace":
      return [saveArtifact(type: type, message: parsed, scenario: current.scenario, receivedAt: receivedAt)]
    case "diag":
      // A troca de cenário vale já para a própria mensagem: ela abre o sinais.jsonl do cenário novo.
      if parsed["event"] as? String == "scenario", let name = parsed["scenario"] as? String {
        try? control.setScenario(name)
        current = control.load()
        recorder.appendHostEvent(scenario: current.scenario, at: receivedAt, event: "scenario", detail: ["scenario": current.scenario])
      }
      recorder.appendReceived(scenario: current.scenario, receivedAt: receivedAt, message: frame)
      return []
    default:
      recorder.appendReceived(scenario: current.scenario, receivedAt: receivedAt, message: frame)
    }

    let replies = respond(to: parsed, type: type, control: current)
    for reply in replies {
      if let object = try? JSONSerialization.jsonObject(with: reply) {
        recorder.appendHostEvent(scenario: current.scenario, at: receivedAt, event: "reply", detail: ["message": object])
      }
    }
    return replies
  }

  // MARK: respostas do contrato v1

  private mutating func respond(to message: [String: Any], type: String, control: Control) -> [Data] {
    if control.mode == .appClosed { return [Self.encode(Self.bridgeError)] }

    // Regra 1 da seção 8.3: v diferente de 1 gera link.reject version.
    if let version = message["v"], (version as? Int) != 1 {
      let linkId = message["linkId"] as? String
      return [Self.encode(["v": 1, "type": "link.reject", "linkId": linkId as Any? ?? NSNull(), "reason": "version"])]
    }

    switch type {
    case "hello":
      let idle = control.mode == .idle
      return [Self.encode([
        "v": 1, "type": "status", "app": idle ? "idle" : "recording",
        "sessionId": idle ? NSNull() : control.sessionId as Any,
        "linkId": currentLinkId as Any? ?? NSNull(),
      ])]
    case "ping":
      return [Self.encode(["v": 1, "type": "pong"])]
    case "link.request":
      guard let linkId = message["linkId"] as? String else { return [] }
      if control.mode == .idle {
        return [Self.encode(["v": 1, "type": "link.reject", "linkId": linkId, "reason": "no_session"])]
      }
      currentLinkId = linkId
      return [Self.encode([
        "v": 1, "type": "link.ack", "linkId": linkId, "sessionId": control.sessionId, "collect": true, "captionText": true,
      ])]
    case "link.close":
      if let linkId = message["linkId"] as? String, linkId == currentLinkId { currentLinkId = nil }
      return []
    default:
      return []
    }
  }

  // MARK: arquivos grandes

  private func saveArtifact(type: String, message: [String: Any], scenario: String, receivedAt: Int64) -> Data {
    let stamp = Self.fileStamp(receivedAt)
    var path: String?
    if type == "dom.sample" {
      let html = (message["html"] as? String) ?? ""
      let url = recorder.writeArtifact(scenario: scenario, subdirectory: "dom", name: "\(stamp).html", data: Data(html.utf8))
      if let report = message["report"], let data = try? JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys]) {
        recorder.writeArtifact(scenario: scenario, subdirectory: "dom", name: "\(stamp).report.json", data: data)
      }
      path = url?.path
    } else {
      var body = message
      body["receivedAt"] = receivedAt
      if let data = try? JSONSerialization.data(withJSONObject: body) {
        path = recorder.writeArtifact(scenario: scenario, subdirectory: "trace", name: "\(stamp).json", data: data)?.path
      }
    }
    recorder.appendHostEvent(scenario: scenario, at: receivedAt, event: "artifact", detail: ["type": type, "path": path ?? ""])
    return Self.encode(["v": 1, "type": "diag.ack", "event": type, "path": path as Any? ?? NSNull()])
  }

  // MARK: utilidades

  private static var bridgeError: [String: Any] { ["v": 1, "type": "bridge.error", "code": "app_closed"] }

  private static func encode(_ object: [String: Any]) -> Data {
    (try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])) ?? Data("{}".utf8)
  }

  private static func fileStamp(_ epochMillis: Int64) -> String {
    let date = Date(timeIntervalSince1970: Double(epochMillis) / 1000)
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.dateFormat = "yyyyMMdd-HHmmss"
    return "\(formatter.string(from: date))-\(epochMillis % 1000)"
  }
}
