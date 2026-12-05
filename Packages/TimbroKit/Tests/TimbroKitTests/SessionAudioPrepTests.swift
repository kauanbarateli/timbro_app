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
