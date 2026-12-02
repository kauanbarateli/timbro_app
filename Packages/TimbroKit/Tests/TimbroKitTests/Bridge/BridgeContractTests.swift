import Foundation
import Testing

@testable import TimbroKit

/// Testes de contrato com as fixtures de `Protocol/fixtures/messages`, as mesmas que a extensão
/// em TypeScript lê.
@Suite("Contrato v1 da ponte")
struct BridgeContractTests {
  struct Entry: Decodable, CustomTestStringConvertible {
    var id: String
    var file: String
    var direction: String
    var expect: String
    var rule: String?
    var parse: Bool?
    var testDescription: String { id }
  }

  struct Manifest: Decodable { var fixtures: [Entry] }

  private static let entries: [Entry] = try! ProtocolFixtures.decode(Manifest.self, "manifest.json")
    .fixtures

  static let validToApp = entries.filter {
    $0.expect == "valid" && $0.direction == "extension_to_app"
  }
  static let validToExtension = entries.filter {
    $0.expect == "valid" && $0.direction == "app_to_extension"
  }
  static let invalidToApp = entries.filter {
    $0.expect == "invalid" && $0.direction == "extension_to_app"
  }
  static let invalidToExtension = entries.filter {
    $0.expect == "invalid" && $0.direction == "app_to_extension"
  }

  @Test("o manifesto cobre os dois sentidos e as fixtures inválidas")
  func manifestIsNotEmpty() {
    #expect(Self.validToApp.count >= 10)
    #expect(Self.validToExtension.count >= 10)
    #expect(Self.invalidToApp.count >= 20)
    #expect(!Self.invalidToExtension.isEmpty)
  }

  // MARK: Extensão para o app

  @Test("mensagem válida da extensão é lida nos dois modos", arguments: validToApp)
  func validExtensionMessage(_ entry: Entry) throws {
    let data = try ProtocolFixtures.data(entry.file)
    let strict = try BridgeCodec.decodeConformingExtensionMessage(data)
    #expect(BridgeCodec.decodeIncoming(data) == .message(strict))
  }

  @Test("mensagem inválida da extensão é recusada pelo modo estrito", arguments: invalidToApp)
  func invalidExtensionMessage(_ entry: Entry) throws {
    let data = try ProtocolFixtures.data(entry.file)
    #expect(throws: (any Error).self, "\(entry.rule ?? "")") {
      try BridgeCodec.decodeConformingExtensionMessage(data)
    }
  }

  @Test(
    "o modo tolerante nunca falha: devolve mensagem, versão ou malformada", arguments: invalidToApp)
  func toleratedExtensionMessage(_ entry: Entry) throws {
    let data = try ProtocolFixtures.data(entry.file)
    switch BridgeCodec.decodeIncoming(data) {
    case .versionMismatch:
      #expect(entry.rule == "versao")
    case .malformed:
      // A decisão do que fazer com ela está nos cenários de `Protocol/fixtures/scenarios`.
      break
    case .message:
      break
    }
  }

  @Test("v diferente de 1 vira versionMismatch, com o linkId quando é um UUID")
  func versionMismatch() {
    let withLink = Data(
      #"{"v":2,"type":"link.request","linkId":"6f1d2c3a-8b4e-4f5a-9c7d-0e1f2a3b4c5d"}"#.utf8)
    #expect(
      BridgeCodec.decodeIncoming(withLink)
        == .versionMismatch(linkID: "6f1d2c3a-8b4e-4f5a-9c7d-0e1f2a3b4c5d"))
    #expect(
      BridgeCodec.decodeIncoming(Data(#"{"v":2,"type":"hello"}"#.utf8))
        == .versionMismatch(linkID: nil))
    #expect(
      BridgeCodec.decodeIncoming(Data(#"{"v":"1","type":"ping"}"#.utf8))
        == .versionMismatch(linkID: nil))
    #expect(
      BridgeCodec.decodeIncoming(Data(#"{"v":2,"type":"x","linkId":"não é uuid"}"#.utf8))
        == .versionMismatch(linkID: nil))
  }

  @Test("sem v, sem type ou fora de um objeto, a mensagem é malformada")
  func malformed() {
    for text in [#"{"type":"ping"}"#, #"{"v":1}"#, "[]", "42", "null", "não é json", ""] {
      #expect(BridgeCodec.decodeIncoming(Data(text.utf8)) == .malformed, "\(text)")
    }
  }

  // MARK: App para a extensão

  @Test("mensagem válida do app é lida e regravada igual", arguments: validToExtension)
  func validAppMessage(_ entry: Entry) throws {
    let original = try ProtocolFixtures.data(entry.file)
    let message = try BridgeCodec.decodeAppMessage(original)
    let encoded = BridgeCodec.encode(message)

    let expected = try JSONDecoder().decode(JSONValue.self, from: original)
    let actual = try JSONDecoder().decode(JSONValue.self, from: encoded)
    #expect(actual == expected)
    #expect(try BridgeCodec.decodeAppMessage(encoded) == message)
  }

  @Test("mensagem inválida do app é recusada", arguments: invalidToExtension)
  func invalidAppMessage(_ entry: Entry) throws {
    let data = try ProtocolFixtures.data(entry.file)
    #expect(throws: (any Error).self) { try BridgeCodec.decodeAppMessage(data) }
  }

  @Test("o contrato lido pelo app não aceita uma mensagem do outro sentido")
  func directionsAreNotInterchangeable() throws {
    let toApp = try ProtocolFixtures.data("valid/hello-firefox.json")
    #expect(throws: (any Error).self) { try BridgeCodec.decodeAppMessage(toApp) }
    let toExtension = try ProtocolFixtures.data("valid/status-idle.json")
    #expect(throws: (any Error).self) {
      try BridgeCodec.decodeConformingExtensionMessage(toExtension)
    }
  }

  @Test("o JSON enviado é compacto e tem as chaves em ordem estável")
  func compactStableEncoding() {
    let text = String(
      decoding: BridgeCodec.encode(.collect(linkID: "x", enabled: false)), as: UTF8.self)
    #expect(text == #"{"enabled":false,"linkId":"x","type":"collect","v":1}"#)
  }

  @Test("os valores nulos do status seguem no JSON, como o esquema exige")
  func nullsAreWritten() {
    let text = String(
      decoding: BridgeCodec.encode(.status(app: .idle, sessionID: nil, linkID: nil)), as: UTF8.self)
    #expect(text.contains(#""linkId":null"#))
    #expect(text.contains(#""sessionId":null"#))
  }
}

@Suite("Nome de exibição")
struct DisplayNameTests {
  @Test(
    "normaliza como a regra 6",
    arguments: [
      (raw: "  Ana  ", expected: "Ana"),
      (raw: "An\u{07}a", expected: "Ana"),
      (raw: "\u{07} Bia ", expected: "Bia"),
      (raw: "João\u{00A0}", expected: "João"),
      (raw: "a b", expected: "a b"),
      (raw: "Ana\tSilva", expected: "AnaSilva"),
      (raw: String(repeating: "🙂", count: 100), expected: String(repeating: "🙂", count: 100)),
    ])
  func normalizes(raw: String, expected: String) {
    #expect(DisplayName.normalize(raw) == expected)
  }

  @Test(
    "recusa o que fica vazio ou passa de 100 pontos de código",
    arguments: [
      "", "   ", "\u{07}\u{07}", String(repeating: "x", count: 101),
      String(repeating: "🙂", count: 101),
    ])
  func rejects(raw: String) {
    #expect(DisplayName.normalize(raw) == nil)
  }

  @Test("corta a legenda em 500 pontos de código, sem partir um emoji")
  func truncatesCaption() {
    let text = String(repeating: "🙂", count: 600)
    let cut = DisplayName.truncatedCaption(text)
    #expect(cut.unicodeScalars.count == 500)
    #expect(cut == String(repeating: "🙂", count: 500))
    #expect(DisplayName.truncatedCaption("curta") == "curta")
  }
}
