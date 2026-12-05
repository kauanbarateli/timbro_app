import AVFoundation
import Foundation
import Synchronization
import Testing

@testable import TimbroKit

/// O que o preparo disse de cada faixa.
final class PreparationLog: Sendable {
  private let entries = Mutex<[String]>([])
  var tracks: [String] { entries.withLock { $0 } }
  func record(_ track: URL) { entries.withLock { $0.append(track.lastPathComponent) } }
}

/// Detector de voz de mentira: os mesmos trechos para qualquer faixa.
struct FixedSpeech: SpeechDetecting {
  var spans: [Range<Int>]
  func speech(in track: URL) async throws -> [Range<Int>] { spans }
}

/// Detector de voz de mentira que só acha fala nas faixas cujo nome começa com um dos dados.
struct SpeechOnlyIn: SpeechDetecting {
  var tracks: [String]
  func speech(in track: URL) async throws -> [Range<Int>] {
    tracks.contains { track.lastPathComponent.hasPrefix($0) } ? [0..<Int(Int32.max)] : []
  }
}

/// Fala de 1 a 3 s e de 30 a 33 s, numa faixa de 40 s: a cópia cortada fica com 6,1 s, o primeiro
/// pedaço de 0,64 a 3,2 s e o segundo de 29,76 a 33,3 s.
private let twoTurns = [16_000..<48_000, 480_000..<528_000]

/// O que o motor leu na cópia, 3 a 4 s: já no segundo pedaço.
private let afterThePause = Segment(
  start: 3, end: 4, text: "Depois da pausa.",
  words: [.init(start: 3, end: 3.5, text: "Depois "), .init(start: 3.5, end: 4, text: "da pausa.")])

/// Os quadros de cada cópia, anotados antes de o motor a ler.
final class LengthLog: Sendable {
  private let entries = Mutex<[Int]>([])
  var lengths: [Int] { entries.withLock { $0 } }
  func record(_ copy: URL?) {
    guard let copy, let reader = try? TrackReader(url: copy) else { return }
    entries.withLock { $0.append(reader.length) }
  }
}

@MainActor
func savedDocument(in bench: Bench) throws -> SessionDocument {
  let decoder = JSONDecoder()
  decoder.dateDecodingStrategy = .iso8601
  return try decoder.decode(
    SessionDocument.self,
    from: Data(contentsOf: bench.sessionFolder.appending(path: "documento.json")))
}

private func peak(of url: URL) throws -> Float {
  var reader = try TrackReader(url: url)
  var peak: Float = 0
  while let block = try reader.next() { peak = max(peak, block.map(abs).max() ?? 0) }
  return peak
}

@MainActor
@Suite("Sessão: o motor lê a cópia preparada")
struct SessionAudioPrepTests {
  @Test("com o filtro, o motor lê cópias, as faixas gravadas não mudam e as cópias somem")
  func filter() async throws {
    let bench = try Bench(transcriber: ScriptedTranscriber(segments: briefing))
    defer { bench.cleanUp() }
    bench.keepAudio = true
    bench.source = ScriptedSource(pieces: [.tone(from: 0, to: .infinity, amplitude: 0.02)])
    bench.remote = ScriptedSource(pieces: [.tone(from: 0, to: .infinity, amplitude: 0.3)])
    let log = PreparationLog()
    bench.preparation = AudioPreparation(filter: true)
    bench.preparation.onPrepared = { track, _ in log.record(track) }
    let session = bench.makeSession()

    await session.start(sourceApp: firefox)
    bench.clock.advance(20)
    await session.stop()

    #expect(session.state.kind == "saved")
    #expect(log.tracks == ["microfone.caf", "remota.caf"])
    #expect(
      bench.transcriber.receivedTracks.map(\.lastPathComponent)
        == ["microfone-preparada.caf", "remota-preparada.caf"])
    #expect(abs(try peak(of: bench.sessionFolder.appending(path: "microfone.caf")) - 0.02) < 0.001)
    #expect(abs(try peak(of: bench.sessionFolder.appending(path: "remota.caf")) - 0.3) < 0.001)
    let files = try FileManager.default.contentsOfDirectory(atPath: bench.sessionFolder.path)
    #expect(files.filter { $0.contains("preparada") || $0.contains("filtrada") } == [])
  }

  @Test("transcrever de novo passa pelo mesmo preparo, sobre as faixas gravadas")
  func retranscription() async throws {
    let bench = try Bench(transcriber: ScriptedTranscriber(segments: briefing))
    defer { bench.cleanUp() }
    bench.keepAudio = true
    bench.source = ScriptedSource(pieces: [.tone(from: 0, to: .infinity, amplitude: 0.02)])
    bench.remote = ScriptedSource(pieces: [.tone(from: 0, to: .infinity, amplitude: 0.3)])
    let log = PreparationLog()
    bench.preparation = AudioPreparation(filter: true)
    bench.preparation.onPrepared = { track, _ in log.record(track) }
    let session = bench.makeSession()
    await session.start(sourceApp: firefox)
    bench.clock.advance(20)
    await session.stop()

    await session.retranscribe(with: .apple)

    guard case .finished(_, let failed) = session.retranscription else {
      Issue.record("a nova transcrição não terminou")
      return
    }
    #expect(!failed)
    #expect(log.tracks == ["microfone.caf", "remota.caf", "microfone.caf", "remota.caf"])
    #expect(
      bench.transcriber.receivedTracks.map(\.lastPathComponent).suffix(2)
        == ["microfone-preparada.caf", "remota-preparada.caf"])
    #expect(abs(try peak(of: bench.sessionFolder.appending(path: "microfone.caf")) - 0.02) < 0.001)
    let files = try FileManager.default.contentsOfDirectory(atPath: bench.sessionFolder.path)
    #expect(files.filter { $0.contains("preparada") || $0.contains("filtrada") } == [])
  }

  @Test("com o corte, o motor lê a cópia sem as pausas, e as falas voltam aos instantes da faixa")
  func silenceCut() async throws {
    let bench = try Bench(transcriber: ScriptedTranscriber(segments: [afterThePause]))
    defer { bench.cleanUp() }
    bench.keepAudio = true
    bench.source = ScriptedSource(pieces: [.tone(from: 0, to: .infinity, amplitude: 0.1)])
    bench.remote = ScriptedSource(pieces: [.tone(from: 0, to: .infinity, amplitude: 0.1)])
    let copies = LengthLog()
    bench.preparation = AudioPreparation(speechDetector: FixedSpeech(spans: twoTurns))
    bench.preparation.onPrepared = { _, prepared in copies.record(prepared.url) }
    let session = bench.makeSession()

    await session.start(sourceApp: firefox)
    bench.clock.advance(40)
    await session.stop()

    #expect(session.state.kind == "saved")
    #expect(copies.lengths == [97_600, 97_600])
    let utterances = try savedDocument(in: bench).utterances
    #expect(!utterances.isEmpty)
    for utterance in utterances {
      #expect(abs(utterance.start - 30.2) < 0.001)
      #expect(abs(utterance.end - 31.2) < 0.001)
    }
    let files = try FileManager.default.contentsOfDirectory(atPath: bench.sessionFolder.path)
    #expect(files.filter { $0.contains("preparada") } == [])
  }

  @Test("uma faixa sem fala não vai ao motor")
  func silentTrack() async throws {
    let bench = try Bench(transcriber: ScriptedTranscriber(segments: briefing))
    defer { bench.cleanUp() }
    bench.source = ScriptedSource(pieces: [.tone(from: 0, to: .infinity, amplitude: 0.1)])
    bench.remote = ScriptedSource(pieces: [.tone(from: 0, to: .infinity, amplitude: 0.1)])
    let silent = LengthLog()
    bench.preparation = AudioPreparation(speechDetector: SpeechOnlyIn(tracks: ["microfone"]))
    bench.preparation.onPrepared = { track, prepared in
      if prepared.report.silent { silent.record(track) }
    }
    let session = bench.makeSession()

    await session.start(sourceApp: firefox)
    bench.clock.advance(20)
    await session.stop()

    #expect(session.state.kind == "saved")
    #expect(bench.transcriber.receivedTracks.map(\.lastPathComponent) == ["microfone.caf"])
    #expect(silent.lengths.count == 1)
  }

  @Test("transcrever de novo com o corte também devolve as falas aos instantes da faixa")
  func retranscriptionWithCut() async throws {
    let bench = try Bench(transcriber: ScriptedTranscriber(segments: [afterThePause]))
    defer { bench.cleanUp() }
    bench.keepAudio = true
    bench.source = ScriptedSource(pieces: [.tone(from: 0, to: .infinity, amplitude: 0.1)])
    bench.remote = ScriptedSource(pieces: [.tone(from: 0, to: .infinity, amplitude: 0.1)])
    bench.preparation = AudioPreparation(speechDetector: FixedSpeech(spans: twoTurns))
    let session = bench.makeSession()
    await session.start(sourceApp: firefox)
    bench.clock.advance(40)
    await session.stop()

    await session.retranscribe(with: .apple)

    guard case .finished(_, let failed) = session.retranscription else {
      Issue.record("a nova transcrição não terminou")
      return
    }
    #expect(!failed)
    let utterances = try savedDocument(in: bench).utterances
    #expect(!utterances.isEmpty)
    for utterance in utterances { #expect(abs(utterance.start - 30.2) < 0.001) }
  }

  @Test("sem preparo ligado, o motor lê as faixas gravadas e nada é anunciado")
  func off() async throws {
    let bench = try Bench(transcriber: ScriptedTranscriber(segments: briefing))
    defer { bench.cleanUp() }
    let log = PreparationLog()
    bench.preparation.onPrepared = { track, _ in log.record(track) }
    let session = bench.makeSession()

    await session.start(sourceApp: firefox)
    bench.clock.advance(10)
    await session.stop()

    #expect(log.tracks == [])
    #expect(
      bench.transcriber.receivedTracks.map(\.lastPathComponent) == ["microfone.caf", "remota.caf"])
  }
}
