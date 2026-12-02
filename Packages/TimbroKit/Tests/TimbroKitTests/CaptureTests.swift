import AVFoundation
import Foundation
import Testing

@testable import TimbroKit

private func temporaryFile(_ name: String) -> URL {
  FileManager.default.temporaryDirectory.appending(path: "timbro-\(UUID().uuidString)-\(name)")
}

private func sine(frequency: Double, sampleRate: Double, seconds: Double, amplitude: Float = 0.5)
  -> [Float]
{
  (0..<Int(sampleRate * seconds)).map { frame in
    amplitude * Float(sin(2 * .pi * frequency * Double(frame) / sampleRate))
  }
}

@Suite("Faixa em CAF")
struct TrackWriterTests {
  @Test("grava CAF, PCM de 16 bits, mono, 16 kHz, e conta as amostras")
  func writesSpecifiedFormat() throws {
    let url = temporaryFile("microfone.caf")
    defer { try? FileManager.default.removeItem(at: url) }
    let samples = sine(frequency: 440, sampleRate: 16_000, seconds: 1.5)

    let writer = try TrackWriter(url: url)
    try writer.append(samples: samples)
    let frames = writer.finish()

    #expect(frames == Int64(samples.count))
    #expect(writer.duration == 1.5)
    let head = try Data(contentsOf: url).prefix(4)
    #expect(String(decoding: head, as: UTF8.self) == "caff")
    let file = try AVAudioFile(forReading: url)
    #expect(file.fileFormat.sampleRate == 16_000)
    #expect(file.fileFormat.channelCount == 1)
    #expect(file.fileFormat.settings[AVLinearPCMBitDepthKey] as? Int == 16)
    #expect(file.fileFormat.settings[AVLinearPCMIsFloatKey] as? Bool == false)
    #expect(file.length == Int64(samples.count))
  }

  @Test("o que se lê de volta é o que foi gravado, dentro do erro de 16 bits")
  func roundTrip() throws {
    let url = temporaryFile("microfone.caf")
    defer { try? FileManager.default.removeItem(at: url) }
    let samples = sine(frequency: 220, sampleRate: 16_000, seconds: 0.5)
    let writer = try TrackWriter(url: url)
    // Vários buffers, como a captura entrega.
    for chunk in stride(from: 0, to: samples.count, by: 1_000) {
      try writer.append(samples: Array(samples[chunk..<min(chunk + 1_000, samples.count)]))
    }
    writer.finish()

    let file = try AVAudioFile(forReading: url, commonFormat: .pcmFormatFloat32, interleaved: false)
    let buffer = try #require(
      AVAudioPCMBuffer(
        pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)))
    try file.read(into: buffer)
    let read = Array(
      UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength)))

    #expect(read.count == samples.count)
    let worstError = zip(read, samples).map { abs($0 - $1) }.max() ?? 1
    #expect(worstError < 0.001)
  }

  @Test("depois de fechada, a faixa recusa mais amostras")
  func refusesAfterFinish() throws {
    let url = temporaryFile("microfone.caf")
    defer { try? FileManager.default.removeItem(at: url) }
    let writer = try TrackWriter(url: url)
    writer.finish()

    #expect(throws: TrackWriterError.closed) { try writer.append(samples: [0.1]) }
  }

  @Test("fechar duas vezes devolve a mesma contagem")
  func finishTwice() throws {
    let url = temporaryFile("microfone.caf")
    defer { try? FileManager.default.removeItem(at: url) }
    let writer = try TrackWriter(url: url)
    try writer.append(samples: [Float](repeating: 0, count: 160))

    #expect(writer.finish() == 160)
    #expect(writer.finish() == 160)
  }
}

@Suite("Reamostragem para a taxa da faixa")
struct ChunkResamplerTests {
  @Test(
    "48 kHz, 44,1 kHz e 16 kHz chegam a 16 kHz com a mesma energia",
    arguments: [48_000.0, 44_100.0, 16_000.0])
  func convertsToTrackRate(rate: Double) throws {
    let input = sine(frequency: 440, sampleRate: rate, seconds: 1)
    let output = try ChunkResampler().convert(input, inputRate: rate)

    let expected = Int(16_000 * Double(input.count) / rate)
    #expect(abs(output.count - expected) <= 64)
    let skip = 200  // o filtro de reamostragem precisa de alguns quadros para estabilizar.
    let rms = AudioLevel.rms(of: Array(output.dropFirst(skip)))
    #expect(abs(rms - AudioLevel.rms(of: input)) < 0.03)
  }

  @Test("entregar o áudio em vários pedaços rende o mesmo total que um pedaço só")
  func streamingKeepsTotal() throws {
    let rate = 48_000.0
    let input = sine(frequency: 300, sampleRate: rate, seconds: 2)
    let resampler = ChunkResampler()

    var total = 0
    for start in stride(from: 0, to: input.count, by: 4_096) {
      total += try resampler.convert(
        Array(input[start..<min(start + 4_096, input.count)]), inputRate: rate
      ).count
    }

    #expect(abs(total - 32_000) <= 128)
  }

  @Test("trocar a taxa de entrada no meio refaz o conversor sem perder áudio")
  func rateChange() throws {
    let resampler = ChunkResampler()
    let first = try resampler.convert(
      sine(frequency: 300, sampleRate: 48_000, seconds: 0.5), inputRate: 48_000)
    let second = try resampler.convert(
      sine(frequency: 300, sampleRate: 44_100, seconds: 0.5), inputRate: 44_100)

    #expect(abs(first.count - 8_000) <= 64)
    #expect(abs(second.count - 8_000) <= 64)
  }
}

@Suite("Nível do áudio")
struct AudioLevelTests {
  @Test("silêncio e lista vazia dão zero")
  func silence() {
    #expect(AudioLevel.rms(of: [Float](repeating: 0, count: 100)) == 0)
    #expect(AudioLevel.rms(of: []) == 0)
  }

  @Test("o RMS de um seno de pico 1 é cerca de 0,707")
  func sineRMS() {
    let level = AudioLevel.rms(
      of: sine(frequency: 100, sampleRate: 16_000, seconds: 1, amplitude: 1))

    #expect(abs(level - 0.7071) < 0.005)
  }

  @Test("o nível nunca passa de 1, mesmo com amostras estouradas")
  func clamps() {
    #expect(AudioLevel.rms(of: [Float](repeating: 3, count: 10)) == 1)
  }
}

@Suite("Dispositivos de microfone")
struct MicrophoneDevicesTests {
  @Test("listar os dispositivos não pede permissão e cada um tem UID e nome")
  func listingIsSafe() {
    let devices = MicrophoneDevices.available()

    for device in devices {
      #expect(!device.uid.isEmpty)
      #expect(!device.name.isEmpty)
    }
    // O padrão, quando existe, está na lista de entradas.
    if let defaultUID = MicrophoneDevices.defaultUID() {
      #expect(devices.contains { $0.uid == defaultUID })
    }
  }
}
