import Foundation
import Testing

@testable import TimbroKit

/// Casos de `Protocol/fixtures/framing.json`: leitura parcial, vários quadros por leitura, UTF-8
/// multibyte, limite de 64 KB e conexão cortada no meio.
@Suite("Enquadramento da ponte")
struct FramingTests {
  struct Catalog: Decodable {
    var limiteDoCorpoEmBytes: Int
    var cases: [Case]
  }

  struct Case: Decodable, CustomTestStringConvertible {
    var id: String
    var payloads: [Payload]?
    var chunking: Chunking
    var truncateAfterBytes: Int?
    var declaredLength: UInt32?
    var expect: Expectation
    var testDescription: String { id }
  }

  struct Payload: Decodable {
    var fixture: String?
    var raw: String?
    var padded: Padded?
    struct Padded: Decodable { var totalBytes: Int }
  }

  enum Chunking: Decodable {
    case allAtOnce
    case byteByByte
    case sizes([Int])

    init(from decoder: any Decoder) throws {
      let container = try decoder.singleValueContainer()
      if let name = try? container.decode(String.self) {
        switch name {
        case "all-at-once": self = .allAtOnce
        case "byte-by-byte": self = .byteByByte
        default: throw DecodingError.dataCorruptedError(in: container, debugDescription: name)
        }
      } else {
        self = .sizes(try container.decode([Int].self))
      }
    }
  }

  struct Expectation: Decodable {
    var messages: Int?
    var error: String?
  }

  private static let catalog: Catalog = {
    try! ProtocolFixtures.decode(Catalog.self, "../framing.json")
  }()

  private static var cases: [Case] { catalog.cases }

  /// O corpo de um caso: a fixture regravada compacta, o texto cru ou o `ping` com enchimento.
  private static func body(_ payload: Payload) throws -> Data {
    if let fixture = payload.fixture {
      let object = try JSONSerialization.jsonObject(
        with: ProtocolFixtures.data(fixture), options: [.fragmentsAllowed])
      return try JSONSerialization.data(withJSONObject: object, options: [.withoutEscapingSlashes])
    }
    if let raw = payload.raw { return Data(raw.utf8) }
    if let padded = payload.padded {
      let skeleton = Data(#"{"v":1,"type":"ping","pad":""}"#.utf8)
      let filler = String(repeating: "x", count: padded.totalBytes - skeleton.count)
      return Data(#"{"v":1,"type":"ping","pad":"\#(filler)"}"#.utf8)
    }
    throw CocoaError(.fileReadCorruptFile)
  }

  private static func stream(for testCase: Case) throws -> Data {
    var bytes = Data()
    if let declared = testCase.declaredLength {
      var length = declared
      bytes.append(Data(bytes: &length, count: 4))
    } else {
      for payload in testCase.payloads ?? [] {
        bytes.append(Framing.encode(try body(payload)))
      }
    }
    if let cut = testCase.truncateAfterBytes { bytes = bytes.prefix(cut) }
    return bytes
  }

  private static func chunks(of bytes: Data, _ chunking: Chunking) -> [Data] {
    switch chunking {
    case .allAtOnce:
      return [bytes]
    case .byteByByte:
      return bytes.map { Data([$0]) }
    case .sizes(let sizes):
      var result: [Data] = []
      var offset = 0
      var index = 0
      while offset < bytes.count {
        let size = max(1, sizes[min(index, sizes.count - 1)])
        result.append(Data(bytes.dropFirst(offset).prefix(size)))
        offset += size
        index += 1
      }
      return result
    }
  }

  @Test("o limite do catálogo é o do contrato")
  func limitMatchesContract() {
    #expect(Self.catalog.limiteDoCorpoEmBytes == Framing.contractMaxPayload)
  }

  @Test("cada caso do catálogo", arguments: cases)
  func catalogCase(_ testCase: Case) throws {
    var decoder = FrameDecoder()
    var delivered: [Data] = []
    for chunk in Self.chunks(of: try Self.stream(for: testCase), testCase.chunking) {
      delivered += decoder.feed(chunk)
    }
    decoder.finish()

    if let count = testCase.expect.messages {
      #expect(delivered.count == count, "quadros entregues")
    } else {
      #expect(delivered.isEmpty, "nenhum quadro esperado")
    }
    switch testCase.expect.error {
    case nil:
      #expect(decoder.failure == nil)
    case "frame_too_large":
      guard case .frameTooLarge = decoder.failure else {
        Issue.record("esperava frameTooLarge, veio \(String(describing: decoder.failure))")
        return
      }
      #expect(decoder.failure?.bridgeErrorCode == .frameTooLarge)
    case "truncated":
      #expect(decoder.failure == .truncated)
    case let other?:
      Issue.record("erro desconhecido no catálogo: \(other)")
    }
  }

  @Test("depois da falha, o decodificador não entrega mais nada")
  func nothingAfterFailure() throws {
    var decoder = FrameDecoder(maxPayload: 8)
    var huge = UInt32(9)
    #expect(decoder.feed(Data(bytes: &huge, count: 4)).isEmpty)
    #expect(decoder.failure == .frameTooLarge(declared: 9))
    #expect(decoder.feed(Framing.encode(Data("{}".utf8))).isEmpty)
  }

  @Test("o quadro leva o tamanho na ordem nativa, antes do corpo")
  func encodedHeader() {
    let frame = Framing.encode(Data("abc".utf8))
    #expect(frame.count == 7)
    #expect(frame.prefix(4).withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) } == 3)
    #expect(frame.suffix(3) == Data("abc".utf8))
  }
}
