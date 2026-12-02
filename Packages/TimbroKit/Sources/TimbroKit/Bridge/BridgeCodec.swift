import Foundation

/// Uma mensagem que o remetente não montou conforme o esquema (só no modo estrito).
public struct ContractViolation: Error, Equatable, CustomStringConvertible, Sendable {
  public let reason: String
  public var description: String { reason }

  init(_ reason: String) { self.reason = reason }
}

/// O resultado de ler um quadro vindo da extensão no modo tolerante, o do app.
public enum IncomingMessage: Equatable, Sendable {
  case message(ExtensionMessage)
  /// `v` diferente de 1 (regra 1). O `linkId`, quando a mensagem tinha um UUID, volta no
  /// `link.reject`.
  case versionMismatch(linkID: String?)
  /// Não é JSON, não é objeto, não tem `v` e `type` ou é uma mensagem que o app não conhece.
  case malformed
}

/// Leitura e escrita das mensagens do contrato v1.
///
/// Há dois modos de ler. O **tolerante** é o do app (seção 8.3): exige só o que precisa para agir
/// e deixa as regras de nome, texto e limites para o Vínculo. O **estrito** confere a
/// conformidade com o esquema, campo por campo, e é o que os testes de contrato usam para provar
/// que estes tipos dizem o mesmo que `Protocol/timbro-bridge.v1.schema.json`.
public enum BridgeCodec {
  // MARK: Da extensão para o app

  public static func decodeIncoming(_ data: Data) -> IncomingMessage {
    guard let value = try? JSONDecoder().decode(JSONValue.self, from: data),
      case .object(let object) = value
    else { return .malformed }

    guard let version = object["v"] else { return .malformed }
    if version.integer != 1 {
      let linkID = object["linkId"]?.string.flatMap { isUUID($0) ? $0 : nil }
      return .versionMismatch(linkID: linkID)
    }
    guard let message = try? parseExtensionMessage(object, strict: false) else { return .malformed }
    return .message(message)
  }

  /// O quadro é um objeto JSON? É o que a ponte confere antes de repassar: o resto é do app.
  public static func isJSONObject(_ data: Data) -> Bool {
    if case .object? = try? JSONDecoder().decode(JSONValue.self, from: data) { return true }
    return false
  }

  /// Confere a conformidade com o esquema `fromExtension`.
  public static func decodeConformingExtensionMessage(_ data: Data) throws -> ExtensionMessage {
    let object = try conformingObject(data)
    return try parseExtensionMessage(object, strict: true)
  }

  // MARK: Do app para a extensão

  /// Confere a conformidade com o esquema `fromApp`.
  public static func decodeAppMessage(_ data: Data) throws -> AppMessage {
    let object = try conformingObject(data)
    return try parseAppMessage(object)
  }

  public static func encode(_ message: AppMessage) -> Data {
    var object: [String: Any] = ["v": 1]
    switch message {
    case .status(let app, let sessionID, let linkID, let sourceBrowser):
      object["type"] = "status"
      object["app"] = app.rawValue
      object["sessionId"] = sessionID ?? NSNull()
      object["linkId"] = linkID ?? NSNull()
      // Ao contrário dos dois acima, não vai `null`: sem navegador de origem o campo não existe.
      if let sourceBrowser { object["sourceBrowser"] = sourceBrowser.rawValue }
    case .linkAck(let linkID, let sessionID, let collect, let captionText):
      object["type"] = "link.ack"
      object["linkId"] = linkID
      object["sessionId"] = sessionID
      object["collect"] = collect
      object["captionText"] = captionText
    case .linkReject(let linkID, let reason):
      object["type"] = "link.reject"
      object["linkId"] = linkID ?? NSNull()
      object["reason"] = reason.rawValue
    case .collect(let linkID, let enabled):
      object["type"] = "collect"
      object["linkId"] = linkID
      object["enabled"] = enabled
    case .linkRevoked(let linkID, let reason):
      object["type"] = "link.revoked"
      object["linkId"] = linkID
      object["reason"] = reason.rawValue
    case .pong:
      object["type"] = "pong"
    case .bridgeError(let code):
      object["type"] = "bridge.error"
      object["code"] = code.rawValue
    }
    // Um dicionário só de textos, números e booleanos sempre serializa.
    return
      (try? JSONSerialization.data(
        withJSONObject: object, options: [.sortedKeys, .withoutEscapingSlashes])) ?? Data()
  }

  // MARK: Leitura

  private static func conformingObject(_ data: Data) throws -> [String: JSONValue] {
    guard let value = try? JSONDecoder().decode(JSONValue.self, from: data) else {
      throw ContractViolation("não é JSON")
    }
    guard case .object(let object) = value else { throw ContractViolation("não é um objeto") }
    guard object["v"]?.integer == 1 else { throw ContractViolation("v precisa ser 1") }
    return object
  }

  private static func parseExtensionMessage(_ object: [String: JSONValue], strict: Bool) throws
    -> ExtensionMessage
  {
    guard let type = object["type"]?.string else { throw ContractViolation("type ausente") }
    switch type {
    case "hello":
      if strict { try only(object, ["v", "type", "browser", "extensionVersion"]) }
      let browser = object["browser"]?.string.flatMap(BrowserKind.init(rawValue:))
      let version = object["extensionVersion"]?.string
      if strict {
        guard browser != nil else { throw ContractViolation("browser desconhecido") }
        guard let version, matches(version, "^[0-9]+(\\.[0-9]+){1,3}\\z") else {
          throw ContractViolation("extensionVersion inválida")
        }
      }
      return .hello(.init(browser: browser, extensionVersion: version))

    case "ping":
      if strict { try only(object, ["v", "type"]) }
      return .ping

    case "link.request":
      if strict {
        try only(
          object, ["v", "type", "linkId", "tabId", "meetingCode", "meetingTitle", "observedAt"])
      }
      guard let linkID = object["linkId"]?.string, isUUID(linkID) else {
        throw ContractViolation("linkId ausente ou inválido")
      }
      let tabID = object["tabId"]?.integer.flatMap { Int(exactly: $0) }
      let meetingCode = object["meetingCode"]?.string
      let meetingTitle = object["meetingTitle"]?.string
      let observedAt = object["observedAt"]?.integer
      if strict {
        guard let tabID, tabID >= 0 else { throw ContractViolation("tabId inválido") }
        guard let meetingCode, matches(meetingCode, "^[A-Za-z0-9_-]{1,64}\\z") else {
          throw ContractViolation("meetingCode inválido")
        }
        if object["meetingTitle"] != nil {
          guard let meetingTitle, meetingTitle.unicodeScalars.count <= 200 else {
            throw ContractViolation("meetingTitle inválido")
          }
        }
        guard let observedAt, (0...maxSafeInteger).contains(observedAt) else {
          throw ContractViolation("observedAt inválido")
        }
      }
      return .linkRequest(
        .init(
          linkID: linkID, tabID: tabID, meetingCode: meetingCode, meetingTitle: meetingTitle,
          observedAt: observedAt))

    case "link.close":
      if strict { try only(object, ["v", "type", "linkId", "reason"]) }
      guard let linkID = object["linkId"]?.string else { throw ContractViolation("linkId ausente") }
      let reason = object["reason"]?.string.flatMap(LinkCloseReason.init(rawValue:))
      if strict {
        guard isUUID(linkID) else { throw ContractViolation("linkId inválido") }
        guard reason != nil else { throw ContractViolation("reason inválido") }
      }
      return .linkClose(.init(linkID: linkID, reason: reason))

    case "signal":
      return .signal(try parseSignal(object, strict: strict))

    default:
      throw ContractViolation("type desconhecido: \(type)")
    }
  }

  private static func parseSignal(_ object: [String: JSONValue], strict: Bool) throws
    -> ExtensionMessage.Signal
  {
    guard let linkID = object["linkId"]?.string, let sessionID = object["sessionId"]?.string,
      let seq = object["seq"]?.integer, let observedAt = object["observedAt"]?.integer,
      let kind = object["kind"]?.string
    else { throw ContractViolation("campos do sinal ausentes ou de tipo errado") }

    let payload: ExtensionMessage.Signal.Payload
    var allowed: Set<String> = ["v", "type", "linkId", "sessionId", "seq", "observedAt", "kind"]
    switch kind {
    case "speaking":
      allowed.formUnion(["name", "state"])
      guard let name = object["name"]?.string,
        let state = object["state"]?.string.flatMap(SpeakingState.init(rawValue:))
      else { throw ContractViolation("speaking sem name ou com state inválido") }
      if strict && !DisplayName.conforms(name) { throw ContractViolation("nome fora do padrão") }
      payload = .speaking(name: name, state: state)
    case "caption":
      allowed.formUnion(["name", "text"])
      guard let name = object["name"]?.string else { throw ContractViolation("caption sem name") }
      let text = object["text"]?.string
      if strict {
        if !DisplayName.conforms(name) { throw ContractViolation("nome fora do padrão") }
        if object["text"] != nil {
          guard let text, text.unicodeScalars.count <= DisplayName.maxCaptionLength else {
            throw ContractViolation("text inválido")
          }
        }
      }
      payload = .caption(name: name, text: text)
    case "participants":
      allowed.formUnion(["names"])
      guard case .array(let items)? = object["names"] else {
        throw ContractViolation("participants sem names")
      }
      let names = items.map(\.string)
      if strict {
        guard items.count <= DisplayName.maxParticipants else {
          throw ContractViolation("names acima de 100")
        }
        guard names.allSatisfy({ $0.map(DisplayName.conforms) ?? false }) else {
          throw ContractViolation("nome fora do padrão na lista")
        }
      }
      payload = .participants(names: names)
    default:
      throw ContractViolation("kind desconhecido: \(kind)")
    }

    if strict {
      try only(object, allowed)
      guard isUUID(linkID), isUUID(sessionID) else { throw ContractViolation("id inválido") }
      guard (1...maxSafeInteger).contains(seq) else { throw ContractViolation("seq inválido") }
      guard (0...maxSafeInteger).contains(observedAt) else {
        throw ContractViolation("observedAt inválido")
      }
    }
    return .init(
      linkID: linkID, sessionID: sessionID, seq: seq, observedAt: observedAt, payload: payload)
  }

  private static func parseAppMessage(_ object: [String: JSONValue]) throws -> AppMessage {
    guard let type = object["type"]?.string else { throw ContractViolation("type ausente") }

    func uuid(_ key: String) throws -> String {
      guard let value = object[key]?.string, isUUID(value) else {
        throw ContractViolation("\(key) ausente ou inválido")
      }
      return value
    }
    func nullableUUID(_ key: String) throws -> String? {
      guard let value = object[key] else { throw ContractViolation("\(key) ausente") }
      if case .null = value { return nil }
      guard let text = value.string, isUUID(text) else {
        throw ContractViolation("\(key) inválido")
      }
      return text
    }
    func boolean(_ key: String) throws -> Bool {
      guard case .bool(let value)? = object[key] else { throw ContractViolation("\(key) inválido") }
      return value
    }
    func enumeration<Value: RawRepresentable>(_ key: String, as: Value.Type) throws -> Value
    where Value.RawValue == String {
      guard let raw = object[key]?.string, let value = Value(rawValue: raw) else {
        throw ContractViolation("\(key) inválido")
      }
      return value
    }

    switch type {
    case "status":
      try only(object, ["v", "type", "app", "sessionId", "linkId", "sourceBrowser"])
      return .status(
        app: try enumeration("app", as: AppPhase.self), sessionID: try nullableUUID("sessionId"),
        linkID: try nullableUUID("linkId"),
        sourceBrowser: try object["sourceBrowser"] == nil
          ? nil : enumeration("sourceBrowser", as: BrowserKind.self))
    case "link.ack":
      try only(object, ["v", "type", "linkId", "sessionId", "collect", "captionText"])
      return .linkAck(
        linkID: try uuid("linkId"), sessionID: try uuid("sessionId"),
        collect: try boolean("collect"), captionText: try boolean("captionText"))
    case "link.reject":
      try only(object, ["v", "type", "linkId", "reason"])
      return .linkReject(
        linkID: try nullableUUID("linkId"),
        reason: try enumeration("reason", as: LinkRejectReason.self))
    case "collect":
      try only(object, ["v", "type", "linkId", "enabled"])
      return .collect(linkID: try uuid("linkId"), enabled: try boolean("enabled"))
    case "link.revoked":
      try only(object, ["v", "type", "linkId", "reason"])
      return .linkRevoked(
        linkID: try uuid("linkId"), reason: try enumeration("reason", as: LinkRevokeReason.self))
    case "pong":
      try only(object, ["v", "type"])
      return .pong
    case "bridge.error":
      try only(object, ["v", "type", "code"])
      return .bridgeError(try enumeration("code", as: BridgeErrorCode.self))
    default:
      throw ContractViolation("type desconhecido: \(type)")
    }
  }

  // MARK: Pequenas conferências

  static let maxSafeInteger: Int64 = 9_007_199_254_740_991

  private static func only(_ object: [String: JSONValue], _ allowed: Set<String>) throws {
    if let extra = Set(object.keys).subtracting(allowed).sorted().first {
      throw ContractViolation("campo extra: \(extra)")
    }
  }

  static func isUUID(_ text: String) -> Bool {
    matches(text, "^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}\\z")
  }

  private static func matches(_ text: String, _ pattern: String) -> Bool {
    text.range(of: pattern, options: .regularExpression) != nil
  }
}

/// JSON lido sem esquema, para o modo estrito distinguir `1` de `1.5` e `true` de `1`.
enum JSONValue: Equatable, Sendable, Decodable {
  case null
  case bool(Bool)
  case int(Int64)
  case double(Double)
  case string(String)
  case array([JSONValue])
  case object([String: JSONValue])

  init(from decoder: any Decoder) throws {
    let container = try decoder.singleValueContainer()
    if container.decodeNil() {
      self = .null
    } else if let value = try? container.decode(Bool.self) {
      self = .bool(value)
    } else if let value = try? container.decode(Int64.self) {
      self = .int(value)
    } else if let value = try? container.decode(Double.self) {
      self = .double(value)
    } else if let value = try? container.decode(String.self) {
      self = .string(value)
    } else if let value = try? container.decode([JSONValue].self) {
      self = .array(value)
    } else {
      self = .object(try container.decode([String: JSONValue].self))
    }
  }

  var string: String? {
    if case .string(let value) = self { value } else { nil }
  }

  /// Número inteiro, no sentido do JSON Schema: `3` e `3.0` contam, `3.5` não.
  var integer: Int64? {
    switch self {
    case .int(let value):
      value
    case .double(let value):
      value.rounded() == value && abs(value) <= Double(BridgeCodec.maxSafeInteger)
        ? Int64(value) : nil
    default:
      nil
    }
  }
}
