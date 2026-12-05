import Foundation
import Testing

@testable import TimbroKit

/// A porta pelo som do cancelamento de eco (ticket 41): só com a reunião repetida no microfone o
/// cancelador age. Sinais sintéticos, sem som.
@Suite("Vazamento do eco pelo som")
struct PrepEchoLeakTests {
  private static let rate = 16_000

  /// Um sorteio que se repete (SplitMix64).
  private struct Draw: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
      state &+= 0x9E37_79B9_7F4A_7C15
      var z = state
      z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
      z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
      return z ^ (z >> 31)
    }
  }

  /// Ruído em rajadas, como fala: 0,7 s de som e 0,5 s de silêncio, começando em `phase`.
  private static func voice(
    seconds: Double, seed: UInt64, level: Float = 0.1, phase: Double = 0
  ) -> [Float] {
    var draw = Draw(state: seed)
    return (0..<Int(seconds * Double(rate))).map { frame in
      let sample = Float.random(in: -level...level, using: &draw)
      let time = (Double(frame) / Double(rate) + phase).truncatingRemainder(dividingBy: 1.2)
      return time < 0.7 ? sample : 0
    }
  }

  /// O que o microfone ouve do alto-falante: atrasado e mais baixo.
  private static func echo(_ played: [Float], delay: Double, gain: Float) -> [Float] {
    let frames = Int(delay * Double(rate))
    return played.indices.map { $0 < frames ? 0 : played[$0 - frames] * gain }
  }

  private static func hum(_ count: Int) -> [Float] {
    (0..<count).map { frame in
      let time = Double(frame) / Double(rate)
      return Float(0.05 * sin(2 * .pi * 60 * time) + 0.02 * sin(2 * .pi * 120 * time))
    }
  }

  private static func sum(_ tracks: [Float]...) -> [Float] {
    var result = tracks[0]
    for track in tracks.dropFirst() {
      for index in result.indices where index < track.count { result[index] += track[index] }
    }
    return result
  }

  private struct Folder {
    let url = FileManager.default.temporaryDirectory.appending(
      path: "vazamento-\(UUID().uuidString)", directoryHint: .isDirectory)

    init() throws {
      try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    func track(_ name: String, _ samples: [Float]) throws -> URL {
      let file = url.appending(path: "\(name).caf")
      let writer = try TrackWriter(url: file)
      try writer.append(samples: samples)
      writer.finish()
      return file
    }

    func remove() { try? FileManager.default.removeItem(at: url) }
  }

  private func score(_ microphone: [Float], _ meeting: [Float], from start: Double = 0)
    async throws -> Double
  {
    let folder = try Folder()
    defer { folder.remove() }
    return try await EchoLeak.score(
      microphone: try folder.track("microphone", microphone),
      reference: try folder.track("meeting", meeting), referenceStart: start)
  }

  @Test("a reunião repetida no microfone é vazamento, mesmo com a pessoa falando por cima")
  func leaked() async throws {
    let meeting = Self.voice(seconds: 30, seed: 1)
    let heard = Self.echo(meeting, delay: 0.045, gain: 0.18)
    #expect(try await score(heard, meeting) > 0.8)
    let own = Self.voice(seconds: 30, seed: 2, phase: 0.2)
    #expect(try await score(Self.sum(heard, own), meeting) >= EchoLeak.threshold)
    // Um alto-falante lento (meio segundo ainda conta).
    #expect(
      try await score(Self.echo(meeting, delay: 0.45, gain: 0.18), meeting) >= EchoLeak.threshold)
  }

  @Test("vozes diferentes nas duas faixas não são vazamento, nem o zumbido que as duas têm")
  func headphones() async throws {
    let meeting = Self.voice(seconds: 30, seed: 1)
    let own = Self.voice(seconds: 30, seed: 2)
    #expect(try await score(own, meeting) < EchoLeak.threshold)
    let buzz = Self.hum(meeting.count)
    #expect(try await score(Self.sum(own, buzz), Self.sum(meeting, buzz)) < EchoLeak.threshold)
  }

  @Test("sem som na reunião, ou com pouco, não há o que julgar")
  func silence() async throws {
    let own = Self.voice(seconds: 30, seed: 2)
    #expect(try await score(own, [Float](repeating: 0, count: own.count)) == 0)
    let short = Self.voice(seconds: 8, seed: 1)
    #expect(try await score(short, short) == 0)
  }

  @Test("o resto de uma faixa é comparado a partir do seu começo na reunião")
  func tail() async throws {
    let meeting = Self.voice(seconds: 60, seed: 1)
    let rest = Array(Self.echo(meeting, delay: 0.045, gain: 0.18).dropFirst(30 * Self.rate))
    #expect(try await score(rest, meeting, from: 30) > 0.8)
    #expect(try await score(rest, meeting) < EchoLeak.threshold)
  }

  @Test("o preparo só cancela quando o som mostra vazamento")
  func gate() async throws {
    let folder = try Folder()
    defer { folder.remove() }
    let meeting = Self.voice(seconds: 20, seed: 1)
    let track = try folder.track("microphone", Self.voice(seconds: 20, seed: 2))
    let reference = try folder.track("meeting", meeting)
    let canceller = CopyingCanceller()

    let clean = try await AudioPreparation(echoCanceller: canceller)
      .prepare(track: track, reference: reference, in: folder.url)
    #expect(clean.url == track)
    #expect(clean.report.leak == false)
    #expect(!clean.report.echo)
    #expect(canceller.requests.isEmpty)

    let heard = try folder.track("alto-falante", Self.echo(meeting, delay: 0.045, gain: 0.18))
    let leaked = try await AudioPreparation(echoCanceller: canceller)
      .prepare(track: heard, reference: reference, in: folder.url)
    defer { leaked.discard() }
    #expect(leaked.report.leak == true)
    #expect(leaked.report.echo)
    #expect(canceller.requests.count == 1)
  }
}
