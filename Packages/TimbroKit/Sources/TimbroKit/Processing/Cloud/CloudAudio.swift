import AVFoundation
import Foundation

/// Compacta uma faixa em AAC mono antes do envio: uma hora de uma faixa cabe em cerca de 11 MB em
/// vez dos 115 MB do CAF. O arquivo mora na pasta da sessão e some depois do envio.
enum CloudAudio {
  /// Pedido ao codificador; em 16 kHz mono ele entrega de 21 a 25 kbps.
  static let bitRate = 24_000
  private static let blockFrames = AVAudioFrameCount(TrackFormat.sampleRate * 10)

  static func fileName(for role: TrackRole) -> String {
    switch role {
    case .microphone: "envio-microfone.m4a"
    case .remote: "envio-remota.m4a"
    }
  }

  @concurrent static func compress(_ track: URL, to destination: URL) async throws {
    try? FileManager.default.removeItem(at: destination)
    let source = try AVAudioFile(
      forReading: track, commonFormat: .pcmFormatFloat32, interleaved: false)
    let target = try AVAudioFile(
      forWriting: destination,
      settings: [
        AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: TrackFormat.sampleRate,
        AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: bitRate,
      ], commonFormat: .pcmFormatFloat32, interleaved: false)
    defer { target.close() }
    guard
      let buffer = AVAudioPCMBuffer(pcmFormat: source.processingFormat, frameCapacity: blockFrames)
    else { throw TrackWriterError.invalidFormat }
    while source.framePosition < source.length {
      try Task.checkCancellation()
      try source.read(into: buffer, frameCount: blockFrames)
      if buffer.frameLength == 0 { break }
      try target.write(from: buffer)
    }
  }
}
