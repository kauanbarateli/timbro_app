import Foundation
import Synchronization

/// Trecho em que a faixa deveria ter áudio e a fonte não entregou, como o manifesto o registra.
public struct TrackGap: Equatable, Sendable, Codable {
  public enum Kind: String, Equatable, Sendable, Codable {
    /// A fonte só começou a entregar depois da origem.
    case startup
    /// A fonte parou de entregar no meio da gravação.
    case interruption
    /// A fonte parou de entregar antes do fim.
    case tail
  }

  public var kind: Kind
  /// Segundos da linha do tempo.
  public var start: TimeInterval
  public var duration: TimeInterval

  public init(kind: Kind, start: TimeInterval, duration: TimeInterval) {
    self.kind = kind
    self.start = start
    self.duration = duration
  }

  public var end: TimeInterval { start + duration }
}

/// O que sobrou de uma faixa depois de fechada.
public struct TrackReport: Equatable, Sendable {
  public var fileName: String
  public var frames: Int64
  /// Segundos da linha do tempo.
  public var duration: TimeInterval
  /// Todo silêncio inserido a partir de 100 ms (especificação, seção 6).
  public var gaps: [TrackGap]
  /// Correções pequenas de relógio, abaixo do limiar de lacuna.
  public var resyncs: Int
  /// Se a faixa teve som em algum momento.
  public var heardSound: Bool
}

/// O que o gravador acabou de escrever numa faixa, na ordem do arquivo: o que vai à transcrição ao
/// vivo (ticket 28). Já sem as pausas e com o silêncio das quedas no lugar.
public struct TrackAudio: Sendable {
  public enum Content: Sendable {
    /// Mono, Float32, 16 kHz.
    case samples([Float])
    /// Silêncio inserido no lugar do que a fonte não entregou.
    case silence(frames: Int)
  }

  /// A posição na faixa, em quadros desde o início dela.
  public var frame: Int64
  public var content: Content

  public init(frame: Int64, content: Content) {
    self.frame = frame
    self.content = content
  }
}

/// Recebe os pedaços de áudio de uma fonte, de qualquer thread, e os leva ao arquivo da faixa:
/// reamostra para 16 kHz, posiciona pelo horário de host (`TrackPlacer`), escreve o silêncio das
/// quedas e mede o nível. O trabalho roda numa fila própria, para a thread de áudio da fonte não
/// esperar o disco.
///
/// A pausa não grava nada: o que cai dentro dela é descartado pelo horário de host, entregue ou não
/// pela fonte, e a faixa segue do ponto em que parou. Para o posicionador, o relógio simplesmente
/// não andou, então a pausa não vira lacuna.
public final class TrackRecorder: @unchecked Sendable {
  /// Abaixo disto (cerca de -70 dBFS) a faixa é considerada muda.
  public static let soundThreshold: Float = 0.0003

  private struct Flags {
    var heardSound = false
    /// Horário de host do fim do último pedaço entregue pela fonte.
    var lastDeliveryEnd: TimeInterval?
  }

  /// Um intervalo de pausa em horário de host. `end` é `nil` enquanto dura.
  private struct PausedSpan {
    var start: TimeInterval
    var end: TimeInterval?
  }

  private let queue = DispatchQueue(label: "timbro.track-recorder", qos: .userInitiated)
  private let writer: TrackWriter
  private let origin: TimeInterval
  private let onLevel: (@Sendable (Float) -> Void)?
  private let onAudio: (@Sendable (TrackAudio) -> Void)?
  private let flags = Mutex(Flags())

  // Confinado à fila.
  private var placer = TrackPlacer()
  private let resampler = ChunkResampler()
  private var end: TimeInterval?
  private var gaps: [TrackGap] = []
  private var resyncs = 0
  private var pauses: [PausedSpan] = []

  /// `origin` é o horário de host do início da gravação, o mesmo das duas faixas. `onLevel`
  /// recebe o RMS (0 a 1) de cada pedaço escrito, e `onAudio` o próprio pedaço, os dois na fila do
  /// gravador: quem os recebe não pode demorar.
  public init(
    url: URL, origin: TimeInterval, onLevel: (@Sendable (Float) -> Void)? = nil,
    onAudio: (@Sendable (TrackAudio) -> Void)? = nil
  ) throws {
    writer = try TrackWriter(url: url)
    self.origin = origin
    self.onLevel = onLevel
    self.onAudio = onAudio
  }

  public var url: URL { writer.url }

  /// Verdadeiro depois que a faixa teve algum som. Serve à checagem de nível do início.
  public var heardSound: Bool { flags.withLock { $0.heardSound } }

  /// O fim do último pedaço que a fonte entregou, em horário de host, ou `nil` se ainda não
  /// entregou nenhum. É o que a vigília de quedas compara com o relógio.
  public var lastDeliveryEnd: TimeInterval? { flags.withLock { $0.lastDeliveryEnd } }

  /// Os silêncios que o gravador já inseriu, como `finish` os devolverá. A sessão os leva ao
  /// manifesto durante a gravação, para uma queda do app não perdê-los.
  public var gapsSoFar: [TrackGap] { queue.sync { gaps } }

  /// Chamada pela fonte, de qualquer thread.
  public func deliver(_ chunk: AudioChunk) {
    let end = chunk.hostTime + Double(chunk.samples.count) / chunk.sampleRate
    flags.withLock { $0.lastDeliveryEnd = max($0.lastDeliveryEnd ?? end, end) }
    queue.async { self.process(chunk) }
  }

  /// A pausa começa em `host`. Ignorada se já está pausada. Volta quando a fila já a registrou.
  public func pause(atHost host: TimeInterval) {
    queue.sync {
      guard pauses.last.map({ $0.end != nil }) ?? true else { return }
      pauses.append(PausedSpan(start: host, end: nil))
    }
  }

  /// A pausa termina em `host`. Ignorada se não está pausada.
  public func resume(atHost host: TimeInterval) {
    queue.sync {
      guard let last = pauses.last, last.end == nil else { return }
      pauses[pauses.count - 1].end = max(host, last.start)
    }
  }

  /// Marca o fim da gravação. O que chegar depois dele é cortado.
  public func close(atHost end: TimeInterval) {
    queue.sync { self.end = end }
  }

  /// Completa a faixa com silêncio até o fim marcado em `close`, fecha o arquivo e devolve o
  /// resumo. Chamar depois de a fonte parar.
  public func finish() -> TrackReport {
    queue.sync {
      if let end {
        apply(placer.finish(duration: shifted(end) - origin), samples: [])
      }
      let frames = writer.finish()
      return TrackReport(
        fileName: writer.url.lastPathComponent, frames: frames,
        duration: Double(frames) / TrackFormat.sampleRate, gaps: gaps, resyncs: resyncs,
        heardSound: heardSound)
    }
  }

  // MARK: Fila

  private func process(_ chunk: AudioChunk) {
    let hostEnd = chunk.hostTime + Double(chunk.samples.count) / chunk.sampleRate
    // Pedaço inteiro dentro da pausa: nem chega a ser reamostrado.
    let active = activeIntervals(from: chunk.hostTime, to: hostEnd)
    guard !active.isEmpty else { return }

    let mono: [Float]
    do {
      mono = try resampler.convert(chunk.samples, inputRate: chunk.sampleRate)
    } catch {
      Log.session.error("Reamostragem: \(error.localizedDescription, privacy: .private)")
      return
    }
    guard !mono.isEmpty else { return }
    let rate = TrackFormat.sampleRate
    for interval in active {
      // O que está fora da pausa, no horário de host, vira um trecho do pedaço reamostrado.
      let lo = interval.start <= chunk.hostTime ? 0 : frameIndex(interval.start - chunk.hostTime)
      let hi =
        interval.end >= hostEnd
        ? mono.count : min(mono.count, frameIndex(interval.end - chunk.hostTime))
      guard hi > lo else { continue }
      let slice = lo == 0 && hi == mono.count ? mono : Array(mono[lo..<hi])
      // O horário vai para a linha do tempo da gravação, sem as pausas anteriores.
      let hostStart = chunk.hostTime + Double(lo) / rate
      apply(
        placer.place(
          hostStart: shifted(hostStart), frameCount: slice.count, origin: origin,
          end: end.map(shifted)),
        samples: slice)
    }
  }

  private func frameIndex(_ seconds: TimeInterval) -> Int {
    Int((seconds * TrackFormat.sampleRate).rounded())
  }

  /// Os trechos de `[start, end)`, em horário de host, que ficam fora das pausas.
  private func activeIntervals(from start: TimeInterval, to end: TimeInterval) -> [(
    start: TimeInterval, end: TimeInterval
  )] {
    var intervals: [(start: TimeInterval, end: TimeInterval)] = []
    var cursor = start
    for span in pauses {
      let spanEnd = span.end ?? .infinity
      guard span.start < end, spanEnd > cursor else { continue }
      if span.start > cursor { intervals.append((cursor, span.start)) }
      cursor = max(cursor, spanEnd)
    }
    if cursor < end { intervals.append((cursor, end)) }
    return intervals
  }

  /// Um horário de host na linha do tempo da gravação: sem o tempo parado até ele, mas ainda na
  /// base do host (somar `origin` a ele dá a mesma posição que `Timeline.recordingTime`).
  private func shifted(_ host: TimeInterval) -> TimeInterval {
    var paused: TimeInterval = 0
    for span in pauses {
      let spanEnd = min(span.end ?? host, host)
      if spanEnd > span.start { paused += spanEnd - span.start }
    }
    return host - paused
  }

  private func apply(_ result: TrackPlacer.Result, samples: [Float]) {
    let rate = TrackFormat.sampleRate
    for event in result.events {
      switch event.kind {
      case .resync:
        resyncs += 1
      case .leadIn, .gap, .tail:
        // O posicionador só gera estes eventos para saltos acima da tolerância; o manifesto só
        // guarda os de 100 ms ou mais.
        guard Double(event.frames) / rate >= placer.gapThreshold else { continue }
        let kind: TrackGap.Kind =
          switch event.kind {
          case .leadIn: .startup
          case .tail: .tail
          default: .interruption
          }
        gaps.append(
          TrackGap(
            kind: kind, start: Double(event.atFrame) / rate, duration: Double(event.frames) / rate))
      }
    }

    do {
      for op in result.ops {
        switch op {
        case .silence(let frames):
          let position = writer.frames
          try writer.appendSilence(frames: frames)
          onAudio?(TrackAudio(frame: position, content: .silence(frames: frames)))
        case .samples(let range):
          let slice = Array(samples[range])
          let position = writer.frames
          try writer.append(samples: slice)
          onAudio?(TrackAudio(frame: position, content: .samples(slice)))
          let level = AudioLevel.rms(of: slice)
          if level >= Self.soundThreshold { flags.withLock { $0.heardSound = true } }
          onLevel?(level)
        }
      }
    } catch TrackWriterError.closed {
      // Pedaço atrasado, depois de a faixa fechar.
    } catch {
      Log.session.error("Escrita da faixa: \(error.localizedDescription, privacy: .private)")
    }
  }
}
