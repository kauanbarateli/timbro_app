import AVFoundation

/// O formato das faixas: CAF, PCM de 16 bits, mono, 16 kHz, um arquivo por faixa
/// (especificação, seção 6). O CAF continua legível se o processo cair no meio.
public enum TrackFormat {
  public static let sampleRate: Double = 16_000

  /// O que a captura manipula em memória: Float32, mono, 16 kHz. O arquivo guarda 16 bits.
  public static var processing: AVAudioFormat {
    AVAudioFormat(
      commonFormat: .pcmFormatFloat32, sampleRate: sampleRate, channels: 1, interleaved: false)!
  }

  static var fileSettings: [String: Any] {
    [
      AVFormatIDKey: kAudioFormatLinearPCM,
      AVSampleRateKey: sampleRate,
      AVNumberOfChannelsKey: 1,
      AVLinearPCMBitDepthKey: 16,
      AVLinearPCMIsFloatKey: false,
      AVLinearPCMIsBigEndianKey: false,
      AVLinearPCMIsNonInterleaved: false,
    ]
  }
}
