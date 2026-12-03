import AVFoundation
import Foundation

/// Continua uma faixa a partir da parte salva (ticket 28): recorta o arquivo de um pouco antes da
/// marca, para o motor ter contexto, e junta o rabo ao que já estava salvo sem repetir nem perder
/// palavra na emenda.
enum TrackTail {
  /// Escreve em `destination` o que a faixa tem de `seconds` em diante.
  @concurrent static func write(of track: URL, from seconds: TimeInterval, to destination: URL)
    async throws
  {
    let file = try AVAudioFile(
      forReading: track, commonFormat: .pcmFormatFloat32, interleaved: false)
    file.framePosition = min(
      file.length, AVAudioFramePosition((max(0, seconds) * TrackFormat.sampleRate).rounded()))
    let writer = try TrackWriter(url: destination)
    defer { writer.finish() }
    let block = AVAudioFrameCount(TrackFormat.sampleRate * 30)
    while file.framePosition < file.length {
      guard let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: block)
      else { throw TrackWriterError.invalidFormat }
      try file.read(into: buffer, frameCount: block)
      if buffer.frameLength == 0 { break }
      try writer.append(buffer)
    }
  }

  /// `saved` cobre a faixa até `covered` segundos, e `tail` é a transcrição de um recorte que começa
  /// em `offset`. Fica o que está salvo, e do rabo só as palavras que caem depois da marca (pelo
  /// meio delas): as de antes já estão salvas.
  static func join(
    saved: [Segment], covered: TimeInterval, tail: [Segment], offset: TimeInterval
  ) -> [Segment] {
    func isNew(_ start: TimeInterval, _ end: TimeInterval) -> Bool { (start + end) / 2 > covered }

    var joined = saved
    for var segment in tail {
      segment.start += offset
      segment.end += offset
      segment.words = segment.words.map {
        Segment.Word(start: $0.start + offset, end: $0.end + offset, text: $0.text)
      }
      guard !segment.words.isEmpty else {
        if isNew(segment.start, segment.end) { joined.append(segment) }
        continue
      }
      let words = segment.words.filter { isNew($0.start, $0.end) }
      guard let first = words.first else { continue }
      if words.count < segment.words.count {
        segment.start = first.start
        segment.words = words
        segment.text = words.map(\.text).joined().trimmingCharacters(in: .whitespacesAndNewlines)
      }
      joined.append(segment)
    }
    return joined
  }
}
