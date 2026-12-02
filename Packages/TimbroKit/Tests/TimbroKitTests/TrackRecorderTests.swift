import AVFoundation
import Foundation
import Testing

@testable import TimbroKit

private let origin = 5_000.0

private func tone(
  frequency: Double = 440, rate: Double = 16_000, seconds: Double, amplitude: Float = 0.5
) -> [Float] {
  (0..<Int(rate * seconds)).map { frame in
    amplitude * Float(sin(2 * .pi * frequency * Double(frame) / rate))
  }
}

private func temporaryFile(_ name: String) -> URL {
  FileManager.default.temporaryDirectory.appending(path: "timbro-\(UUID().uuidString)-\(name)")
}

/// Lê a faixa gravada de volta, em Float32.
private func readTrack(_ url: URL) throws -> [Float] {
  let file = try AVAudioFile(forReading: url, commonFormat: .pcmFormatFloat32, interleaved: false)
  let buffer = try #require(
    AVAudioPCMBuffer(
      pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)))
  try file.read(into: buffer)
  return Array(
    UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength)))
}

/// Energia média (RMS) de um trecho da faixa, em segundos da linha do tempo.
private func energy(of samples: [Float], from start: Double, to end: Double) -> Float {
  let lo = Int(start * 16_000)
  let hi = min(samples.count, Int(end * 16_000))
  return AudioLevel.rms(of: Array(samples[lo..<hi]))
}

/// Entrega `samples` em pedaços de 10 ms, a partir de `start` segundos da gravação.
private func deliver(
  _ samples: [Float], to recorder: TrackRecorder, at start: Double, rate: Double = 16_000
) {
  let step = Int(rate / 100)
  var index = 0
  while index < samples.count {
    let slice = Array(samples[index..<min(index + step, samples.count)])
    recorder.deliver(
      AudioChunk(
        hostTime: origin + start + Double(index) / rate, sampleRate: rate, samples: slice))
    index += step
  }
}

@Suite("Gravador de faixa")
struct TrackRecorderTests {
  @Test("o segundo N do arquivo é o segundo N da gravação, mesmo com início tardio e queda no meio")
  func timelineAlignment() throws {
    let url = temporaryFile("remota.caf")
    defer { try? FileManager.default.removeItem(at: url) }
    let recorder = try TrackRecorder(url: url, origin: origin)

    // A fonte começa 300 ms depois da origem, entrega 1,7 s, some por 300 ms e volta com um
    // tom que dura 0,5 s. Fim da gravação em 3 s.
    deliver(tone(seconds: 1.7), to: recorder, at: 0.3)
    deliver(tone(frequency: 880, seconds: 0.5), to: recorder, at: 2.3)
    recorder.close(atHost: origin + 3)
    let report = recorder.finish()

    #expect(abs(report.duration - 3) < 0.001)
    let samples = try readTrack(url)
    #expect(energy(of: samples, from: 0, to: 0.28) < 0.001)  // silêncio inicial
    #expect(energy(of: samples, from: 0.35, to: 1.95) > 0.3)  // primeira parte
    #expect(energy(of: samples, from: 2.02, to: 2.28) < 0.001)  // a queda
    #expect(energy(of: samples, from: 2.32, to: 2.78) > 0.3)  // depois da queda
    #expect(energy(of: samples, from: 2.82, to: 3) < 0.001)  // cauda sem áudio

    #expect(
      report.gaps == [
        TrackGap(kind: .startup, start: 0, duration: 0.3),
        TrackGap(kind: .interruption, start: 2, duration: 0.3),
        TrackGap(kind: .tail, start: 2.8, duration: 0.2),
      ])
  }

  @Test("duas faixas com inícios diferentes terminam com o mesmo tamanho")
  func twoTracksSameLength() throws {
    let microphoneURL = temporaryFile("microfone.caf")
    let remoteURL = temporaryFile("remota.caf")
    defer {
      try? FileManager.default.removeItem(at: microphoneURL)
      try? FileManager.default.removeItem(at: remoteURL)
    }
    let microphone = try TrackRecorder(url: microphoneURL, origin: origin)
    let remote = try TrackRecorder(url: remoteURL, origin: origin)

    // Atrasos típicos medidos na Prova A: microfone 0,2 s, tap 0,06 s. Cada um acaba em pontos
    // diferentes.
    deliver(tone(seconds: 4.7), to: microphone, at: 0.2)
    deliver(tone(frequency: 880, seconds: 4.6), to: remote, at: 0.06)
    microphone.close(atHost: origin + 5)
    remote.close(atHost: origin + 5)
    let microphoneReport = microphone.finish()
    let remoteReport = remote.finish()

    #expect(microphoneReport.frames == 80_000)
    #expect(remoteReport.frames == 80_000)
    // O mesmo instante da gravação cai na mesma posição das duas: um bipe de 1 s em 2 s.
    let microphoneSamples = try readTrack(microphoneURL)
    let remoteSamples = try readTrack(remoteURL)
    #expect(microphoneSamples.count == remoteSamples.count)
  }

  @Test("um beep em 2 s cai em 2 s nas duas faixas, com início e quedas diferentes")
  func beepLandsInTheSameInstant() throws {
    let microphoneURL = temporaryFile("microfone.caf")
    let remoteURL = temporaryFile("remota.caf")
    defer {
      try? FileManager.default.removeItem(at: microphoneURL)
      try? FileManager.default.removeItem(at: remoteURL)
    }
    let microphone = try TrackRecorder(url: microphoneURL, origin: origin)
    let remote = try TrackRecorder(url: remoteURL, origin: origin)

    func silence(_ seconds: Double) -> [Float] {
      [Float](repeating: 0, count: Int(16_000 * seconds))
    }
    let beep = tone(frequency: 1_000, seconds: 0.2)
    // Microfone: começa em 0,25 s e entrega contínuo. Remota: começa em 0,07 s, perde 400 ms
    // em 1 s e continua. O bipe sai em 2 s nas duas.
    deliver(silence(1.75) + beep + silence(0.5), to: microphone, at: 0.25)
    deliver(silence(0.93), to: remote, at: 0.07)
    deliver(silence(0.6) + beep + silence(0.5), to: remote, at: 1.4)
    microphone.close(atHost: origin + 3)
    remote.close(atHost: origin + 3)
    _ = microphone.finish()
    _ = remote.finish()

    let microphoneSamples = try readTrack(microphoneURL)
    let remoteSamples = try readTrack(remoteURL)
    for samples in [microphoneSamples, remoteSamples] {
      #expect(energy(of: samples, from: 2.01, to: 2.19) > 0.3)
      #expect(energy(of: samples, from: 1.8, to: 1.98) < 0.001)
      #expect(energy(of: samples, from: 2.22, to: 2.4) < 0.001)
    }
  }

  @Test("áudio de 48 kHz entra na faixa a 16 kHz, no tempo certo")
  func resamplesAtArrival() throws {
    let url = temporaryFile("remota.caf")
    defer { try? FileManager.default.removeItem(at: url) }
    let recorder = try TrackRecorder(url: url, origin: origin)

    deliver(tone(rate: 48_000, seconds: 2), to: recorder, at: 0, rate: 48_000)
    recorder.close(atHost: origin + 2)
    let report = recorder.finish()

    #expect(abs(report.duration - 2) < 0.01)
    #expect(report.gaps.isEmpty)
    #expect(energy(of: try readTrack(url), from: 0.1, to: 1.9) > 0.3)
  }

  @Test("heardSound só acende quando algo passa do limiar de som")
  func heardSound() throws {
    let url = temporaryFile("remota.caf")
    defer { try? FileManager.default.removeItem(at: url) }
    let recorder = try TrackRecorder(url: url, origin: origin)

    deliver([Float](repeating: 0, count: 16_000), to: recorder, at: 0)
    recorder.close(atHost: origin + 1)
    #expect(recorder.finish().heardSound == false)
    #expect(recorder.heardSound == false)

    let other = temporaryFile("remota2.caf")
    defer { try? FileManager.default.removeItem(at: other) }
    let loud = try TrackRecorder(url: other, origin: origin)
    deliver([Float](repeating: 0, count: 8_000), to: loud, at: 0)
    deliver(tone(seconds: 0.5, amplitude: 0.05), to: loud, at: 0.5)
    loud.close(atHost: origin + 1)
    #expect(loud.finish().heardSound)
  }

  @Test("o nível de cada pedaço chega a quem acompanha")
  func reportsLevels() throws {
    let url = temporaryFile("microfone.caf")
    defer { try? FileManager.default.removeItem(at: url) }
    let levels = LevelSink()
    let recorder = try TrackRecorder(url: url, origin: origin, onLevel: { levels.add($0) })

    deliver(tone(seconds: 0.5, amplitude: 0.5), to: recorder, at: 0)
    recorder.close(atHost: origin + 0.5)
    _ = recorder.finish()

    let seen = levels.values
    #expect(!seen.isEmpty)
    #expect(seen.allSatisfy { abs($0 - 0.354) < 0.02 })
  }

  @Test("depois de fechada, a faixa recusa pedaços atrasados sem quebrar")
  func lateChunksAreIgnored() throws {
    let url = temporaryFile("microfone.caf")
    defer { try? FileManager.default.removeItem(at: url) }
    let recorder = try TrackRecorder(url: url, origin: origin)

    deliver(tone(seconds: 1), to: recorder, at: 0)
    recorder.close(atHost: origin + 1)
    let report = recorder.finish()
    deliver(tone(seconds: 0.2), to: recorder, at: 1.2)  // chega depois do fim

    #expect(report.frames == 16_000)
  }
}

private final class LevelSink: @unchecked Sendable {
  private let lock = NSLock()
  private var storage: [Float] = []
  func add(_ value: Float) {
    lock.lock()
    storage.append(value)
    lock.unlock()
  }
  var values: [Float] {
    lock.lock()
    defer { lock.unlock() }
    return storage
  }
}
