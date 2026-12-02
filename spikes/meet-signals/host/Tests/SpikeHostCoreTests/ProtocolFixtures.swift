import Foundation

/// Localiza `Protocol/fixtures` a partir deste arquivo: spikes/meet-signals/host/Tests/SpikeHostCoreTests → raiz do repositório.
enum ProtocolFixtures {
  static let root: URL = {
    var url = URL(fileURLWithPath: #filePath)
    for _ in 0..<6 { url.deleteLastPathComponent() }
    return url.appendingPathComponent("Protocol/fixtures")
  }()

  static func data(_ relativePath: String) throws -> Data {
    try Data(contentsOf: root.appendingPathComponent(relativePath))
  }

  // MARK: manifesto de mensagens

  struct Manifest: Decodable {
    var fixtures: [Entry]
  }

  struct Entry: Decodable {
    var id: String
    var file: String
    var direction: String
    var expect: String
    var parse: Bool?
  }

  static func messageManifest() throws -> Manifest {
    try JSONDecoder().decode(Manifest.self, from: data("messages/manifest.json"))
  }

  /// Mensagem compacta, como trafega. As fixtures estão formatadas para leitura.
  static func compactMessage(_ entry: Entry) throws -> Data {
    let object = try JSONSerialization.jsonObject(with: data("messages/\(entry.file)"))
    return try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
  }

  // MARK: enquadramento

  struct Framing: Decodable {
    var limiteDoCorpoEmBytes: Int
    var cases: [Case]
  }

  struct Case: Decodable {
    var id: String
    var payloads: [Payload]?
    var chunking: Chunking
    var truncateAfterBytes: Int?
    var declaredLength: UInt32?
    var expect: Expect
  }

  struct Payload: Decodable {
    var fixture: String?
    var raw: String?
    var padded: Padded?
    struct Padded: Decodable { var totalBytes: Int }
  }

  struct Expect: Decodable {
    var messages: Int?
    var error: String?
  }

  enum Chunking: Decodable {
    case allAtOnce, byteByByte, sizes([Int])

    init(from decoder: Decoder) throws {
      let container = try decoder.singleValueContainer()
      if let text = try? container.decode(String.self) {
        self = text == "byte-by-byte" ? .byteByByte : .allAtOnce
      } else {
        self = .sizes(try container.decode([Int].self))
      }
    }
  }

  static func framing() throws -> Framing {
    try JSONDecoder().decode(Framing.self, from: data("framing.json"))
  }

  static func body(for payload: Payload) throws -> Data {
    if let fixture = payload.fixture {
      let object = try JSONSerialization.jsonObject(with: data("messages/\(fixture)"))
      return try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
    }
    if let raw = payload.raw { return Data(raw.utf8) }
    let total = payload.padded!.totalBytes
    let frame = #"{"v":1,"type":"ping","pad":""}"#.utf8.count
    return Data(#"{"v":1,"type":"ping","pad":"\#(String(repeating: "x", count: total - frame))"}"#.utf8)
  }

  static func stream(for testCase: Case) throws -> Data {
    if let declared = testCase.declaredLength {
      var length = declared
      return Data(bytes: &length, count: 4)
    }
    var stream = Data()
    for payload in testCase.payloads ?? [] { stream.append(SpikeHostCore.Framing.encode(try body(for: payload))) }
    if let cut = testCase.truncateAfterBytes { return stream.prefix(cut) }
    return stream
  }

  static func chunks(of stream: Data, _ chunking: Chunking) -> [Data] {
    switch chunking {
    case .allAtOnce: return [stream]
    case .byteByByte: return stream.map { Data([$0]) }
    case .sizes(let sizes):
      var result: [Data] = []
      var position = 0
      var index = 0
      while position < stream.count {
        let size = sizes[min(index, sizes.count - 1)]
        result.append(stream.subdata(in: position..<min(position + size, stream.count)))
        position += size
        index += 1
      }
      return result
    }
  }
}

import SpikeHostCore
