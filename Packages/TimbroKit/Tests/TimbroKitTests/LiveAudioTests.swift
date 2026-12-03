import AVFoundation
import Foundation
import Synchronization
import Testing

@testable import TimbroKit

/// Tudo o que a fila entrega até o fim.
private func drain(_ audio: LiveAudio) async -> [[Float]] {
  var pieces: [[Float]] = []
  for await piece in audio { pieces.append(piece) }
  return pieces
}

private func ramp(_ count: Int, from first: Int = 0) -> [Float] {
  (first..<first + count).map { Float($0 % 1_000) / 2_000 }
}

@Suite("Transcrição ao vivo: a fila entre o gravador e o motor")
struct LiveAudioFeedTests {
  @Test("entrega as amostras contíguas, em ordem, com o silêncio no lugar e pedaços de até 1 s")
  func deliversEverythingInOrder() async {
    let feed = LiveAudioFeed(queueBlocks: 100, blockFrames: 4_000)
    var frame: Int64 = 0
    var expected: [Float] = []
    // Pedaços de 100 ms, como o gravador entrega, um silêncio longo no meio e mais um pedaço.
    for index in 0..<7 {
      let piece = ramp(1_600, from: index * 1_600)
      feed.receive(TrackAudio(frame: frame, content: .samples(piece)))
      expected += piece
      frame += 1_600
    }
    feed.receive(TrackAudio(frame: frame, content: .silence(frames: 40_000)))
    expected += [Float](repeating: 0, count: 40_000)
    frame += 40_000
    feed.receive(TrackAudio(frame: frame, content: .samples(ramp(500))))
    expected += ramp(500)
    feed.finish()

    let pieces = await drain(feed.audio)

    #expect(!feed.hasLost)
    #expect(pieces.allSatisfy { $0.count <= 16_000 })
    #expect(pieces.flatMap { $0 } == expected)
  }

  @Test("cheia, descarta o mais antigo, avisa e nunca entrega um salto")
  func dropsTheOldestAndStopsAtTheGap() async {
    let feed = LiveAudioFeed(queueBlocks: 3, blockFrames: 1_000)
    for index in 0..<10 {
      feed.receive(TrackAudio(frame: Int64(index * 1_000), content: .samples(ramp(1_000))))
    }
    feed.finish()

    let pieces = await drain(feed.audio)

    #expect(feed.hasLost)
    // Os primeiros foram descartados: o consumidor não vê nada fora de ordem.
    #expect(pieces.isEmpty)
  }

  @Test("o que já foi consumido não conta como perdido, e depois da perda nada mais entra")
  func lossAfterConsumption() async {
    let feed = LiveAudioFeed(queueBlocks: 2, blockFrames: 1_000)
    feed.receive(TrackAudio(frame: 0, content: .samples(ramp(1_000))))
    var iterator = feed.audio.makeAsyncIterator()
    #expect(await iterator.next()?.count == 1_000)
    for index in 1..<8 {
      feed.receive(TrackAudio(frame: Int64(index * 1_000), content: .samples(ramp(1_000))))
    }
    feed.finish()

    #expect(feed.hasLost)
    #expect(await iterator.next() == nil)
  }

  @Test("um pedaço fora de posição vale como perda: os tempos não bateriam")
  func misplacedAudioCountsAsLoss() async {
    let feed = LiveAudioFeed(queueBlocks: 10, blockFrames: 1_000)
    feed.receive(TrackAudio(frame: 0, content: .samples(ramp(1_000))))
    feed.receive(TrackAudio(frame: 1_500, content: .samples(ramp(1_000))))
    feed.finish()

    #expect(feed.hasLost)
  }
}

@Suite("Gravador de faixa: o que ele entrega ao vivo")
struct TrackRecorderTapTests {
  private final class Collector: Sendable {
    private let pieces = Mutex<[TrackAudio]>([])
    func add(_ audio: TrackAudio) { pieces.withLock { $0.append(audio) } }
    var all: [TrackAudio] { pieces.withLock { $0 } }

    /// A faixa como se monta do que saiu, conferindo que as posições são contíguas.
    var track: [Float] {
      var samples: [Float] = []
      for piece in all {
        #expect(piece.frame == Int64(samples.count))
        switch piece.content {
        case .samples(let chunk): samples += chunk
        case .silence(let frames): samples += [Float](repeating: 0, count: frames)
        }
      }
      return samples
    }
  }

  private func read(_ url: URL) throws -> [Float] {
    let file = try AVAudioFile(forReading: url)
    let buffer = AVAudioPCMBuffer(
      pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length))!
    try file.read(into: buffer)
    return Array(
      UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength)))
  }

  @Test("o que sai ao vivo é o que vai ao arquivo: pausa descartada, queda em silêncio e o fim")
  func tapMatchesTheFile() throws {
    let url = FileManager.default.temporaryDirectory.appending(path: "timbro-\(UUID()).caf")
    defer { try? FileManager.default.removeItem(at: url) }
    let collector = Collector()
    let recorder = try TrackRecorder(url: url, origin: 100, onAudio: { collector.add($0) })
    func deliver(at start: Double, seconds: Double) {
      let samples = (0..<Int(seconds * 16_000)).map { 0.4 * Float(sin(Double($0) / 7)) }
      recorder.deliver(AudioChunk(hostTime: 100 + start, sampleRate: 16_000, samples: samples))
    }

    deliver(at: 0, seconds: 1)
    recorder.pause(atHost: 101)
    deliver(at: 1, seconds: 2)
    recorder.resume(atHost: 103)
    deliver(at: 3, seconds: 0.5)
    // A fonte falha 2 s: a faixa recebe silêncio no lugar.
    deliver(at: 5.5, seconds: 0.5)
    recorder.close(atHost: 108)
    _ = recorder.finish()

    let live = collector.track
    let file = try read(url)
    #expect(live.count == file.count)
    #expect(zip(live, file).allSatisfy { abs($0 - $1) <= 1.0 / 32_768 })
  }
}

@Suite("Transcrição ao vivo: emenda com o resto do arquivo")
struct TrackTailTests {
  private func segment(_ words: [(String, Double, Double)]) -> Segment {
    Segment(
      start: words.first!.1, end: words.last!.2,
      text: words.map(\.0).joined(separator: " "),
      words: words.enumerated().map { index, word in
        Segment.Word(start: word.1, end: word.2, text: (index == 0 ? "" : " ") + word.0)
      })
  }

  @Test("do rabo ficam só as palavras depois da marca, e o trecho se reescreve")
  func joinKeepsOnlyNewWords() {
    let saved = [segment([("um", 1, 1.4), ("dois", 8.6, 9.0)])]
    // O recorte começa nos 8 s: "dois" volta e "três" é novo.
    let tail = [segment([("dois", 0.6, 1.0), ("três", 1.4, 1.8)])]

    let joined = TrackTail.join(saved: saved, covered: 9, tail: tail, offset: 8)

    #expect(joined.map(\.text) == ["um dois", "três"])
    #expect(abs(joined[1].start - 9.4) < 0.001)
    #expect(abs(joined[1].end - 9.8) < 0.001)
    #expect(joined[1].words.map(\.text) == [" três"])
  }

  @Test("um trecho do rabo inteiramente antes da marca some, e um inteiramente depois fica")
  func joinDropsOrKeepsWholeSegments() {
    let saved = [segment([("um", 1, 2)])]
    let tail = [segment([("um", 0, 1)]), segment([("quatro", 3, 4), ("cinco", 4, 5)])]

    let joined = TrackTail.join(saved: saved, covered: 2, tail: tail, offset: 1)

    #expect(joined.map(\.text) == ["um", "quatro cinco"])
    #expect(joined[1].start == 4)
  }

  @Test("um motor sem tempo por palavra decide pelo meio do trecho")
  func joinWithoutWordTimes() {
    let saved = [Segment(start: 0, end: 4, text: "antes")]
    let tail = [
      Segment(start: 0, end: 1, text: "antes"), Segment(start: 2, end: 6, text: "depois"),
    ]

    let joined = TrackTail.join(saved: saved, covered: 4, tail: tail, offset: 3)

    #expect(joined.map(\.text) == ["antes", "depois"])
  }

  @Test("o recorte do arquivo começa onde se pede e vai até o fim")
  func writesTheRemainder() async throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: "timbro-\(UUID())")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let track = folder.appending(path: "microfone.caf")
    let writer = try TrackWriter(url: track)
    let samples = ramp(16_000 * 70)
    try writer.append(samples: samples)
    writer.finish()
    let tail = folder.appending(path: "microfone-restante.caf")

    try await TrackTail.write(of: track, from: 64.5, to: tail)

    #expect(abs(TrackFileProbe.duration(of: tail) - 5.5) < 0.001)
    let file = try AVAudioFile(forReading: tail)
    let buffer = AVAudioPCMBuffer(
      pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length))!
    try file.read(into: buffer)
    let first = buffer.floatChannelData![0][0]
    #expect(abs(first - samples[Int(64.5 * 16_000)]) <= 1.0 / 32_768)
  }
}

@Suite("Motor da Apple: faixa sem áudio")
struct EmptyTrackTests {
  @Test("uma faixa sem nenhum quadro não tem fala, e não prende o motor", .timeLimit(.minutes(1)))
  func emptyTrack() async throws {
    let url = FileManager.default.temporaryDirectory.appending(path: "timbro-\(UUID()).caf")
    defer { try? FileManager.default.removeItem(at: url) }
    try TrackWriter(url: url).finish()

    let segments = try await AppleSpeechTranscriber().transcribe(
      track: url, language: Locale(identifier: "pt-BR"), vocabulary: [])

    #expect(segments.isEmpty)
  }
}
