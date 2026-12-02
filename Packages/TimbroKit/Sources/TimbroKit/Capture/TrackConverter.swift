import AVFoundation

/// Leva os buffers do dispositivo (por exemplo, 48 kHz estéreo) ao formato da faixa (16 kHz mono).
/// Guarda o estado do reamostrador entre chamadas, então deve receber os buffers em ordem, de uma
/// thread só: a de áudio.
public final class TrackConverter {
  private let inputFormat: AVAudioFormat
  private let resampler: AVAudioConverter?
  private let monoFormat: AVAudioFormat

  /// `nil` se o formato de entrada não é Float32 não intercalado, que é o que o microfone entrega.
  public init?(from inputFormat: AVAudioFormat) {
    guard inputFormat.commonFormat == .pcmFormatFloat32,
      !inputFormat.isInterleaved || inputFormat.channelCount == 1,
      inputFormat.channelCount >= 1
    else { return nil }
    self.inputFormat = inputFormat
    monoFormat = AVAudioFormat(
      commonFormat: .pcmFormatFloat32, sampleRate: inputFormat.sampleRate, channels: 1,
      interleaved: false)!
    if inputFormat.sampleRate == TrackFormat.sampleRate {
      resampler = nil
    } else {
      guard let converter = AVAudioConverter(from: monoFormat, to: TrackFormat.processing) else {
        return nil
      }
      resampler = converter
    }
  }

  public func convert(_ input: AVAudioPCMBuffer) throws -> AVAudioPCMBuffer? {
    guard input.frameLength > 0, let mono = downmix(input) else { return nil }
    guard let resampler else { return mono }

    let ratio = TrackFormat.sampleRate / inputFormat.sampleRate
    let capacity = AVAudioFrameCount((Double(mono.frameLength) * ratio).rounded(.up)) + 64
    guard let output = AVAudioPCMBuffer(pcmFormat: TrackFormat.processing, frameCapacity: capacity)
    else { return nil }

    let supply = OneShotInput(mono)
    var error: NSError?
    let status = resampler.convert(to: output, error: &error) { _, inputStatus in
      supply.next(status: inputStatus)
    }
    if status == .error { throw error ?? TrackWriterError.invalidFormat }
    return output
  }

  /// Média dos canais. Estéreo com a mesma voz nos dois lados mantém o nível.
  private func downmix(_ input: AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
    guard let channels = input.floatChannelData else { return nil }
    let frames = Int(input.frameLength)
    if input.format == monoFormat { return input }
    guard let mono = AVAudioPCMBuffer(pcmFormat: monoFormat, frameCapacity: input.frameLength)
    else { return nil }
    mono.frameLength = input.frameLength
    let target = mono.floatChannelData![0]
    let count = Int(input.format.channelCount)
    if count == 1 {
      target.update(from: channels[0], count: frames)
    } else {
      let scale = 1 / Float(count)
      for frame in 0..<frames {
        var sum: Float = 0
        for channel in 0..<count { sum += channels[channel][frame] }
        target[frame] = sum * scale
      }
    }
    return mono
  }
}

/// Entrega um buffer ao conversor e depois avisa que não há mais dados por enquanto.
private final class OneShotInput: @unchecked Sendable {
  private let buffer: AVAudioPCMBuffer
  private var delivered = false

  init(_ buffer: AVAudioPCMBuffer) { self.buffer = buffer }

  func next(status: UnsafeMutablePointer<AVAudioConverterInputStatus>) -> AVAudioBuffer? {
    if delivered {
      status.pointee = .noDataNow
      return nil
    }
    delivered = true
    status.pointee = .haveData
    return buffer
  }
}
