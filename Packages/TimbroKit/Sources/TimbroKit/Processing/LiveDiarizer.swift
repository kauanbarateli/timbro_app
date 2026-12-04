import AVFoundation
import Foundation

/// Os tamanhos e prazos da separação de vozes durante a gravação. Os testes encurtam as janelas.
public struct LiveDiarizationLimits: Sendable {
  public var windows = DiarizationWindows()
  /// Como as vozes das janelas são ligadas ao parar.
  public var linking = VoiceLinker.Rules()
  /// Quantos blocos de meio segundo ou mais a fila guarda entre o gravador e o separador: cerca de
  /// dez minutos, folga para uma janela num Mac ocupado.
  public var queueBlocks = 1_200
  /// Quanto esperar, ao parar, a janela em andamento e a última antes de desistir e ler o arquivo.
  public var finishTimeout = Duration.seconds(180)

  public init() {}
}

/// Separa as vozes da faixa remota enquanto ela é gravada (ticket 33). O gravador entrega o que
/// escreveu (`receive`) por uma fila limitada que nunca o bloqueia; cada janela cheia vai ao
/// separador, e o que ele acha fica aqui. Ao parar, só falta a última; ligar as vozes das janelas é
/// com o `VoiceLinker`.
public actor LiveDiarizer {
  public enum Outcome: Equatable, Sendable {
    /// A faixa inteira ouvida, em janelas.
    case complete([DiarizedWindow])
    /// O separador não acompanhou e a fila perdeu um trecho.
    case lagged
    case failed
    /// O separador não terminou no prazo.
    case timedOut
  }

  private let feed: LiveAudioFeed
  private let finishTimeout: Duration
  private var windows: [DiarizedWindow] = []
  private var hasFailed = false
  private var isAbandoned = false
  /// Verdadeiro se o separador ouviu tudo sem erro.
  private var worker: Task<Bool, Never>?

  public init(
    engine: any WindowDiarizer, limits: LiveDiarizationLimits = LiveDiarizationLimits()
  ) async {
    let feed = LiveAudioFeed(queueBlocks: limits.queueBlocks, name: "Separação de vozes ao vivo")
    self.feed = feed
    finishTimeout = limits.finishTimeout
    let shape = limits.windows
    // Prioridade baixa: durante a reunião, a gravação e a transcrição vêm antes. Quem espera o fim
    // ao parar a eleva.
    worker = Task(priority: .utility) {
      do {
        try await Self.listen(to: feed, windows: shape, engine: engine) { window in
          await self.add(window)
        }
        return true
      } catch is CancellationError {
        return false
      } catch {
        Log.session.error(
          "Separação de vozes ao vivo: \(error.localizedDescription, privacy: .private)")
        self.fail()
        return false
      }
    }
  }

  /// Chamada pelo gravador, na fila dele. Não espera o separador.
  public nonisolated func receive(_ audio: TrackAudio) { feed.receive(audio) }

  /// As janelas já separadas, para o ponto de salvamento, ou `nil` se esta faixa já não serve ao
  /// vivo (atrasou ou falhou).
  public func progress() -> [DiarizedWindow]? {
    guard !hasFailed, !feed.hasLost else { return nil }
    return windows
  }

  /// A gravação acabou: separa o resto e espera.
  public func finish() async -> Outcome {
    feed.finish()
    if feed.hasLost {
      cancel()
      return .lagged
    }
    guard let worker else { return .failed }
    let succeeded = await worker.value(within: finishTimeout)
    if feed.hasLost {
      cancel()
      return .lagged
    }
    switch succeeded {
    case true?: return .complete(windows)
    case false?: return .failed
    case nil:
      cancel()
      return .timedOut
    }
  }

  /// Abandona a faixa: a gravação não aconteceu, ou o resultado não interessa mais.
  public func cancel() {
    isAbandoned = true
    feed.finish()
    worker?.cancel()
  }

  private func add(_ window: DiarizedWindow) {
    guard !isAbandoned else { return }
    windows.append(window)
  }

  private func fail() { hasFailed = true }

  /// Corta a faixa que chega em janelas e entrega cada uma, em ordem, com o que o separador achou. A
  /// última só sai se o áudio acabou porque a gravação acabou.
  @concurrent private static func listen(
    to feed: LiveAudioFeed, windows: DiarizationWindows, engine: any WindowDiarizer,
    found: @Sendable (DiarizedWindow) async -> Void
  ) async throws {
    var slicer = WindowSlicer(windows)
    for await samples in feed.audio {
      try Task.checkCancellation()
      slicer.append(samples)
      while let slice = slicer.nextWindow() {
        await found(try await diarize(slice, with: engine))
      }
    }
    try Task.checkCancellation()
    guard !feed.hasLost, let slice = slicer.lastWindow() else { return }
    await found(try await diarize(slice, with: engine))
  }

  /// Completa, do arquivo, as janelas de uma faixa que parou no meio, como depois de uma queda: só o
  /// que falta é lido e separado.
  @concurrent public static func complete(
    _ done: [DiarizedWindow], track: URL, windows: DiarizationWindows,
    engine: any WindowDiarizer
  ) async throws -> [DiarizedWindow] {
    let file = try AVAudioFile(
      forReading: track, commonFormat: .pcmFormatFloat32, interleaved: false)
    let length = Int(file.length)
    var slicer = WindowSlicer(windows, after: done, frames: length)
    var all = done
    file.framePosition = AVAudioFramePosition(min(length, slicer.expectedFrame))
    let block = AVAudioFrameCount(TrackFormat.sampleRate)
    guard let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: block)
    else { throw TrackWriterError.invalidFormat }
    while file.framePosition < file.length {
      try Task.checkCancellation()
      try file.read(into: buffer, frameCount: block)
      guard buffer.frameLength > 0, let channel = buffer.floatChannelData?[0] else { break }
      slicer.append(Array(UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength))))
      while let slice = slicer.nextWindow() {
        all.append(try await diarize(slice, with: engine))
      }
    }
    if let slice = slicer.lastWindow() { all.append(try await diarize(slice, with: engine)) }
    return all
  }

  private static func diarize(_ slice: WindowSlicer.Slice, with engine: any WindowDiarizer)
    async throws -> DiarizedWindow
  {
    let found = try await engine.diarize(window: slice.samples)
    return DiarizedWindow(start: slice.start, count: slice.samples.count, found: found)
  }
}
