import AVFoundation
import Foundation
import Synchronization

public enum MicrophoneError: Error, Equatable, Sendable, LocalizedError {
  case noInputDevice
  case unsupportedFormat

  public var errorDescription: String? {
    switch self {
    case .noInputDevice: "Nenhum microfone está disponível."
    case .unsupportedFormat: "O formato de áudio do microfone não é aceito."
    }
  }
}

/// O microfone: `AVAudioEngine` no dispositivo escolhido, sem processamento de voz. Entrega o
/// áudio em mono, no formato e na taxa do dispositivo, com o horário de host de cada buffer; a
/// faixa o reamostra para 16 kHz. Abrir o microfone dispara o pedido de permissão do macOS se ela
/// ainda não foi respondida. Por isso a `Session` confere a permissão antes.
public final class MicrophoneSource: AudioSource {
  private let deviceUID: String?
  private let engine = Mutex<AVAudioEngine?>(nil)

  /// `deviceUID` nulo usa o microfone padrão do sistema.
  public init(deviceUID: String? = nil) {
    self.deviceUID = deviceUID
  }

  public func start(sink: any AudioSink, clock: any SessionClock) async throws {
    let engine = AVAudioEngine()
    let input = engine.inputNode
    if let deviceUID, let device = MicrophoneDevices.deviceID(forUID: deviceUID) {
      try input.auAudioUnit.setDeviceID(device)
    }
    // Se o dispositivo escolhido sumiu, grava no padrão do sistema. O aviso na interface
    // chega no ticket 07, com a troca de dispositivo.

    let format = input.outputFormat(forBus: 0)
    guard format.sampleRate > 0, format.channelCount > 0 else {
      throw MicrophoneError.noInputDevice
    }
    guard format.commonFormat == .pcmFormatFloat32 else {
      throw MicrophoneError.unsupportedFormat
    }

    // 2048 quadros a 48 kHz são cerca de 43 ms: a amplitude sai a uns 23 Hz, abaixo dos 30 Hz.
    input.installTap(onBus: 0, bufferSize: 2048, format: format) { buffer, time in
      guard let samples = Self.mono(buffer) else { return }
      let host =
        time.isHostTimeValid
        ? HostTime.seconds(fromMachTime: time.hostTime) : clock.hostTime()
      sink.deliver(
        AudioChunk(hostTime: host, sampleRate: buffer.format.sampleRate, samples: samples))
    }
    engine.prepare()
    do {
      try engine.start()
    } catch {
      input.removeTap(onBus: 0)
      throw error
    }
    self.engine.withLock { $0 = engine }
  }

  public func stop() async {
    let engine = engine.withLock { current -> AVAudioEngine? in
      defer { current = nil }
      return current
    }
    engine?.inputNode.removeTap(onBus: 0)
    engine?.stop()
  }

  /// Média dos canais. Estéreo com a mesma voz nos dois lados mantém o nível.
  static func mono(_ buffer: AVAudioPCMBuffer) -> [Float]? {
    let frames = Int(buffer.frameLength)
    guard frames > 0, let channels = buffer.floatChannelData else { return nil }
    let count = Int(buffer.format.channelCount)
    var mono = [Float](repeating: 0, count: frames)
    if count == 1 {
      mono.withUnsafeMutableBufferPointer {
        $0.baseAddress!.update(from: channels[0], count: frames)
      }
    } else {
      let scale = 1 / Float(count)
      for channel in 0..<count {
        for frame in 0..<frames { mono[frame] += channels[channel][frame] }
      }
      for frame in 0..<frames { mono[frame] *= scale }
    }
    return mono
  }
}
