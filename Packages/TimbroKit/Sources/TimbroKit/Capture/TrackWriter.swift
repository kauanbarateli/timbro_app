import AVFoundation
import Foundation
import Synchronization

public enum TrackWriterError: Error, Equatable, Sendable {
  case closed
  case invalidFormat
}

/// Grava uma faixa em CAF. A captura chama `append` da thread de áudio, e quem encerra a sessão
/// chama `finish` de outra, por isso o estado fica atrás de um `Mutex`.
public final class TrackWriter: Sendable {
  private struct State {
    var file: AVAudioFile?
    var frames: Int64 = 0
  }

  public let url: URL
  private let state: Mutex<State>

  public init(url: URL) throws {
    self.url = url
    let file = try AVAudioFile(
      forWriting: url, settings: TrackFormat.fileSettings,
      commonFormat: .pcmFormatFloat32, interleaved: false)
    state = Mutex(State(file: file))
  }

  /// Quadros já gravados.
  public var frames: Int64 { state.withLock { $0.frames } }

  /// Segundos já gravados.
  public var duration: TimeInterval { TimeInterval(frames) / TrackFormat.sampleRate }

  public func append(samples: [Float]) throws {
    guard !samples.isEmpty else { return }
    guard
      let buffer = AVAudioPCMBuffer(
        pcmFormat: TrackFormat.processing, frameCapacity: AVAudioFrameCount(samples.count))
    else { throw TrackWriterError.invalidFormat }
    buffer.frameLength = AVAudioFrameCount(samples.count)
    buffer.floatChannelData![0].update(from: samples, count: samples.count)
    try append(buffer)
  }

  /// Escreve `frames` quadros de silêncio. É o que ocupa o lugar de áudio que a fonte não entregou.
  public func appendSilence(frames: Int) throws {
    var remaining = frames
    let block = Int(TrackFormat.sampleRate)  // um segundo por vez
    while remaining > 0 {
      let count = min(remaining, block)
      guard
        let buffer = AVAudioPCMBuffer(
          pcmFormat: TrackFormat.processing, frameCapacity: AVAudioFrameCount(count))
      else { throw TrackWriterError.invalidFormat }
      buffer.frameLength = AVAudioFrameCount(count)
      buffer.floatChannelData![0].update(repeating: 0, count: count)
      try append(buffer)
      remaining -= count
    }
  }

  /// O buffer precisa estar no formato da faixa: Float32, mono, 16 kHz.
  public func append(_ buffer: AVAudioPCMBuffer) throws {
    guard buffer.format.sampleRate == TrackFormat.sampleRate, buffer.format.channelCount == 1,
      buffer.format.commonFormat == .pcmFormatFloat32
    else { throw TrackWriterError.invalidFormat }
    try state.withLock { state in
      guard let file = state.file else { throw TrackWriterError.closed }
      try file.write(from: buffer)
      state.frames += Int64(buffer.frameLength)
    }
  }

  /// Fecha o arquivo e devolve quantas amostras foram gravadas. Pode ser chamada de novo.
  @discardableResult
  public func finish() -> Int64 {
    state.withLock { state in
      state.file = nil  // o AVAudioFile fecha e atualiza o cabeçalho ao ser liberado.
      return state.frames
    }
  }
}
