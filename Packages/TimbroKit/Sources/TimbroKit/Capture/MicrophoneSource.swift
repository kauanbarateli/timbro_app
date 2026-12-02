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

/// O microfone: `AVAudioEngine` no dispositivo escolhido, sem processamento de voz, convertido
/// para a faixa (CAF, PCM 16 bits, mono, 16 kHz). Abrir o microfone dispara o pedido de permissão
/// do macOS se ela ainda não foi respondida. Por isso a `Session` confere a permissão antes.
public final class MicrophoneSource: AudioSource {
  private let deviceUID: String?
  private let engine = Mutex<AVAudioEngine?>(nil)

  /// `deviceUID` nulo usa o microfone padrão do sistema.
  public init(deviceUID: String? = nil) {
    self.deviceUID = deviceUID
  }

  public func start(
    writer: TrackWriter, clock: any SessionClock, onLevel: @escaping @Sendable (Float) -> Void
  ) async throws {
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
    guard let converter = TrackConverter(from: format) else {
      throw MicrophoneError.unsupportedFormat
    }

    let tap = Tap(converter: converter, writer: writer, onLevel: onLevel)
    // 2048 quadros a 48 kHz são cerca de 43 ms: a amplitude sai a uns 23 Hz, abaixo dos 30 Hz.
    input.installTap(onBus: 0, bufferSize: 2048, format: format) { buffer, _ in tap.handle(buffer) }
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
}

/// Recebe os buffers na thread de áudio. Só ela chama `handle`, então o conversor não precisa de
/// trava.
private final class Tap: @unchecked Sendable {
  private let converter: TrackConverter
  private let writer: TrackWriter
  private let onLevel: @Sendable (Float) -> Void

  init(converter: TrackConverter, writer: TrackWriter, onLevel: @escaping @Sendable (Float) -> Void)
  {
    self.converter = converter
    self.writer = writer
    self.onLevel = onLevel
  }

  func handle(_ buffer: AVAudioPCMBuffer) {
    guard let converted = try? converter.convert(buffer), converted.frameLength > 0 else { return }
    // Falha de disco aparece quando o ticket 07 tratar o disco cheio e as quedas da fonte.
    try? writer.append(converted)
    if let samples = converted.floatChannelData?[0] {
      onLevel(
        AudioLevel.rms(of: UnsafeBufferPointer(start: samples, count: Int(converted.frameLength))))
    }
  }
}
