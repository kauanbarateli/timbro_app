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
///
/// Se o dispositivo escolhido não existe, ou some no meio da gravação (o headset foi desligado),
/// a captura passa ao microfone padrão do sistema e avisa com `SourceEvent.microphoneSwitched`
/// (especificação, seção 6). O macOS avisa da mudança com `AVAudioEngineConfigurationChange`: o
/// motor parou sozinho, e a fonte refaz o motor no dispositivo que sobrou. Esse caminho só se
/// verifica com um dispositivo de verdade (`docs/evidencias/07/`).
public final class MicrophoneSource: AudioSource, @unchecked Sendable {
  private let deviceUID: String?
  private let queue = DispatchQueue(label: "com.kauanbarateli.timbro.microphone.control")

  // Tudo abaixo só é tocado na `queue`.
  private var engine: AVAudioEngine?
  private var sink: (any AudioSink)?
  private var clock: (any SessionClock)?
  private var activeUID: String?
  private var paused = false
  private var stopped = true
  private var observer: (any NSObjectProtocol)?

  /// `deviceUID` nulo usa o microfone padrão do sistema.
  public init(deviceUID: String? = nil) {
    self.deviceUID = deviceUID
  }

  public func start(sink: any AudioSink, clock: any SessionClock) async throws {
    try await onQueue { try self.begin(sink: sink, clock: clock) }
  }

  /// O microfone sai de cena: o indicador de microfone do macOS apaga durante a pausa.
  public func pause() async {
    try? await onQueue {
      self.paused = true
      self.engine?.pause()
    }
  }

  public func resume() async {
    try? await onQueue {
      self.paused = false
      guard let engine = self.engine else {
        // O dispositivo sumiu durante a pausa: tenta de novo com o que houver agora.
        self.reconfigure()
        return
      }
      do {
        try engine.start()
      } catch {
        self.reconfigure()
      }
    }
  }

  public func stop() async {
    try? await onQueue {
      self.stopped = true
      self.teardown()
      self.sink = nil
      self.clock = nil
    }
  }

  // MARK: Fila

  private func onQueue(_ work: @escaping @Sendable () throws -> Void) async throws {
    try await withCheckedThrowingContinuation {
      (continuation: CheckedContinuation<Void, any Error>) in
      queue.async {
        do {
          try work()
          continuation.resume()
        } catch {
          continuation.resume(throwing: error)
        }
      }
    }
  }

  private func begin(sink: any AudioSink, clock: any SessionClock) throws {
    self.sink = sink
    self.clock = clock
    stopped = false
    paused = false
    let built = try makeEngine(sink: sink, clock: clock, start: true)
    adopt(built)
    // O escolhido não existia: a captura já começou no padrão, e a sessão avisa.
    if let fallback = built.fallback { sink.report(MicrophoneSelection.switchEvent(to: fallback)) }
  }

  private struct Built {
    var engine: AVAudioEngine
    var activeUID: String?
    var fallback: MicrophoneDevice?
    var devices: [MicrophoneDevice]
  }

  /// Monta o motor no dispositivo que `MicrophoneSelection` indica, com o tap instalado. `start`
  /// falso deixa o motor parado (pausa).
  private func makeEngine(sink: any AudioSink, clock: any SessionClock, start: Bool) throws
    -> Built
  {
    let devices = MicrophoneDevices.available()
    let selection = MicrophoneSelection(
      chosenUID: deviceUID, available: devices, defaultUID: MicrophoneDevices.defaultUID())

    let engine = AVAudioEngine()
    let input = engine.inputNode
    // O padrão do sistema é o que o motor já usa. Só o escolhido, e presente, precisa de ajuste.
    if let deviceUID, selection.fallback == nil,
      let device = MicrophoneDevices.deviceID(forUID: deviceUID)
    {
      try input.auAudioUnit.setDeviceID(device)
    }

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
    if start {
      do {
        try engine.start()
      } catch {
        input.removeTap(onBus: 0)
        throw error
      }
    }
    return Built(
      engine: engine, activeUID: selection.activeUID, fallback: selection.fallback,
      devices: devices)
  }

  /// Passa a usar o motor novo e fica de olho nas mudanças de configuração dele.
  private func adopt(_ built: Built) {
    engine = built.engine
    activeUID = built.activeUID
    if let observer { NotificationCenter.default.removeObserver(observer) }
    observer = NotificationCenter.default.addObserver(
      forName: .AVAudioEngineConfigurationChange, object: built.engine, queue: nil
    ) { [weak self] _ in
      guard let self else { return }
      self.queue.async { self.reconfigure() }
    }
  }

  private func teardown() {
    if let observer { NotificationCenter.default.removeObserver(observer) }
    observer = nil
    engine?.inputNode.removeTap(onBus: 0)
    engine?.stop()
    engine = nil
  }

  /// O macOS mudou a configuração (o dispositivo sumiu, ou o padrão mudou): o motor parou. Refaz o
  /// motor no que sobrou e, se o dispositivo em uso mudou, avisa.
  private func reconfigure() {
    guard !stopped, let sink, let clock else { return }
    let previous = activeUID
    teardown()
    do {
      let built = try makeEngine(sink: sink, clock: clock, start: !paused)
      adopt(built)
      if built.activeUID != previous {
        let device = built.devices.first { $0.uid == built.activeUID }
        sink.report(MicrophoneSelection.switchEvent(to: device))
      }
    } catch {
      // Nenhum microfone agora. A vigília de quedas da sessão avisa em 3 s, e a captura volta
      // quando o macOS tiver um dispositivo e avisar de novo.
      activeUID = nil
      sink.report(SourceEvent(kind: "microphone-lost", detail: error.localizedDescription))
    }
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
