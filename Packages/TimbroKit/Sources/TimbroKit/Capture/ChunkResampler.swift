import AVFoundation

/// Leva áudio mono Float32 de qualquer taxa à da faixa (16 kHz), guardando o estado do conversor
/// entre chamadas. Se a taxa de entrada mudar (troca de dispositivo), o conversor é refeito.
/// Recebe os pedaços em ordem, de uma fila só: a do gravador.
final class ChunkResampler {
  enum ResampleError: Error {
    case cannotCreateConverter(Double)
    case conversionFailed
  }

  private var converter: AVAudioConverter?
  private var currentRate: Double = 0

  func convert(_ input: [Float], inputRate: Double) throws -> [Float] {
    guard !input.isEmpty else { return [] }
    if inputRate == TrackFormat.sampleRate { return input }

    if converter == nil || currentRate != inputRate {
      guard
        let inputFormat = AVAudioFormat(
          commonFormat: .pcmFormatFloat32, sampleRate: inputRate, channels: 1, interleaved: false),
        let converter = AVAudioConverter(from: inputFormat, to: TrackFormat.processing)
      else { throw ResampleError.cannotCreateConverter(inputRate) }
      converter.sampleRateConverterQuality = .max
      self.converter = converter
      currentRate = inputRate
    }
    guard let converter else { throw ResampleError.cannotCreateConverter(inputRate) }

    guard
      let source = AVAudioPCMBuffer(
        pcmFormat: converter.inputFormat, frameCapacity: AVAudioFrameCount(input.count))
    else { throw ResampleError.conversionFailed }
    source.frameLength = AVAudioFrameCount(input.count)
    source.floatChannelData![0].update(from: input, count: input.count)

    let capacity =
      AVAudioFrameCount((Double(input.count) * TrackFormat.sampleRate / inputRate).rounded(.up))
      + 64
    guard let output = AVAudioPCMBuffer(pcmFormat: TrackFormat.processing, frameCapacity: capacity)
    else { throw ResampleError.conversionFailed }

    let supply = OneShot(source)
    var error: NSError?
    let status = converter.convert(to: output, error: &error) { _, inputStatus in
      supply.next(status: inputStatus)
    }
    if status == .error { throw error ?? ResampleError.conversionFailed }
    return Array(
      UnsafeBufferPointer(start: output.floatChannelData![0], count: Int(output.frameLength)))
  }
}

/// Entrega um buffer ao conversor e depois avisa que não há mais dados por enquanto.
private final class OneShot: @unchecked Sendable {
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
