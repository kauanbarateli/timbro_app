import Foundation
import Testing

@testable import SpikeHostCore

@Suite("Enquadramento do Native Messaging")
struct FramingTests {
  @Test("as fixtures compartilhadas de enquadramento", arguments: try! ProtocolFixtures.framing().cases.map(\.id))
  func sharedFramingCases(id: String) throws {
    let framing = try ProtocolFixtures.framing()
    let testCase = try #require(framing.cases.first { $0.id == id })

    var decoder = FrameDecoder(maxPayload: framing.limiteDoCorpoEmBytes)
    var delivered = 0
    for chunk in ProtocolFixtures.chunks(of: try ProtocolFixtures.stream(for: testCase), testCase.chunking) {
      delivered += decoder.feed(chunk).count
    }
    decoder.finish()

    #expect(delivered == (testCase.expect.messages ?? 0))
    switch (decoder.failure, testCase.expect.error) {
    case (nil, nil): break
    case (.frameTooLarge, "frame_too_large"): break
    case (.truncated, "truncated"): break
    default: Issue.record("falha \(String(describing: decoder.failure)), esperado \(String(describing: testCase.expect.error))")
    }
  }

  @Test("o cabeçalho é de 4 bytes na ordem nativa e o corpo conta bytes, não caracteres")
  func encodeUsesNativeByteOrderAndByteCount() {
    let body = Data("Você 🙂".utf8)
    let frame = Framing.encode(body)
    #expect(frame.count == 4 + body.count)
    let declared = frame.prefix(4).withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) }
    #expect(declared == UInt32(body.count))
    #expect(frame.dropFirst(4) == body)
  }
}
