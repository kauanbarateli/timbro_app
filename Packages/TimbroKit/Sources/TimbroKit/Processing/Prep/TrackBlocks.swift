import AVFoundation
import Foundation

/// Lê uma faixa (16 kHz, mono) em blocos, para uma reunião de horas não ir inteira para a memória.
struct TrackReader {
  /// Meio minuto por vez.
  static let block = Int(TrackFormat.sampleRate) * 30

  private let file: AVAudioFile
  let length: Int

  init(url: URL) throws {
    file = try AVAudioFile(forReading: url, commonFormat: .pcmFormatFloat32, interleaved: false)
    guard file.processingFormat.sampleRate == TrackFormat.sampleRate,
      file.processingFormat.channelCount == 1
    else { throw TrackWriterError.invalidFormat }
    length = Int(file.length)
  }

  /// Passa a ler a partir do quadro `frame` (ou do fim, se a faixa for mais curta).
  mutating func seek(to frame: Int) {
    file.framePosition = AVAudioFramePosition(min(max(0, frame), length))
  }

  /// Os próximos `count` quadros (menos no fim da faixa); `nil` depois do fim.
  mutating func next(_ count: Int = block) throws -> [Float]? {
    guard file.framePosition < file.length else { return nil }
    guard
      let buffer = AVAudioPCMBuffer(
        pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(count))
    else { throw TrackWriterError.invalidFormat }
    try file.read(into: buffer, frameCount: AVAudioFrameCount(count))
    guard buffer.frameLength > 0 else { return nil }
    return Array(
      UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength)))
  }
}

/// Um intermediário do preparo, em `Float32`, para o ganho depois não somar o ruído de uma segunda
/// quantização em 16 bits. A cópia que vai ao motor sai pelo `TrackWriter`, como a faixa.
struct IntermediateWriter {
  private let file: AVAudioFile

  init(url: URL) throws {
    var settings = TrackFormat.fileSettings
    settings[AVLinearPCMBitDepthKey] = 32
    settings[AVLinearPCMIsFloatKey] = true
    file = try AVAudioFile(
      forWriting: url, settings: settings, commonFormat: .pcmFormatFloat32, interleaved: false)
  }

  func write(_ samples: [Float]) throws {
    guard !samples.isEmpty else { return }
    guard
      let buffer = AVAudioPCMBuffer(
        pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(samples.count))
    else { throw TrackWriterError.invalidFormat }
    buffer.frameLength = AVAudioFrameCount(samples.count)
    buffer.floatChannelData![0].update(from: samples, count: samples.count)
    try file.write(from: buffer)
  }
}
