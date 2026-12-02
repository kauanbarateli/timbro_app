import AVFoundation
import Foundation

/// Lê o que há numa faixa CAF que sobrou no disco, como depois de o app cair no meio da gravação.
/// O CAF continua legível sem o cabeçalho final (especificação, seção 6): o tamanho vem do arquivo.
enum TrackFileProbe {
  /// Quantos quadros a faixa tem, ou 0 se o arquivo não existe ou não abre.
  static func frames(of url: URL) -> Int64 {
    guard let file = try? AVAudioFile(forReading: url) else { return 0 }
    return file.length
  }

  /// Segundos de áudio da faixa.
  static func duration(of url: URL) -> TimeInterval {
    TimeInterval(frames(of: url)) / TrackFormat.sampleRate
  }
}
