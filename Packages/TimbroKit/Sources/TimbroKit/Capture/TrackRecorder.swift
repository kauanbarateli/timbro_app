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

/// Recebe os pedaços de áudio de uma fonte, de qualquer thread, e os leva ao arquivo da faixa:
/// reamostra para 16 kHz, posiciona pelo horário de host (`TrackPlacer`), escreve o silêncio das
/// quedas e mede o nível. O trabalho roda numa fila própria, para a thread de áudio da fonte não
/// esperar o disco.
public final class TrackRecorder: @unchecked Sendable {
  /// Abaixo disto (cerca de -70 dBFS) a faixa é considerada muda.
  public static let soundThreshold: Float = 0.0003

  private struct Flags {
    var heardSound = false
  }

  private let queue = DispatchQueue(label: "timbro.track-recorder", qos: .userInitiated)
  private let writer: TrackWriter
  private let origin: TimeInterval
  private let onLevel: (@Sendable (Float) -> Void)?
  private let flags = Mutex(Flags())

  // Confinado à fila.
  private var placer = TrackPlacer()
  private let resampler = ChunkResampler()
  private var end: TimeInterval?
  private var gaps: [TrackGap] = []
  private var resyncs = 0

  /// `origin` é o horário de host do início da gravação, o mesmo das duas faixas. `onLevel`
  /// recebe o RMS (0 a 1) de cada pedaço escrito, na fila do gravador.
  public init(url: URL, origin: TimeInterval, onLevel: (@Sendable (Float) -> Void)? = nil) throws {
    writer = try TrackWriter(url: url)
    self.origin = origin
    self.onLevel = onLevel
  }

  public var url: URL { writer.url }

  /// Verdadeiro depois que a faixa teve algum som. Serve à checagem de nível do início.
  public var heardSound: Bool { flags.withLock { $0.heardSound } }

  /// Chamada pela fonte, de qualquer thread.
  public func deliver(_ chunk: AudioChunk) {
    queue.async { self.process(chunk) }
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
        apply(placer.finish(duration: end - origin), samples: [])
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
    let mono: [Float]
    do {
      mono = try resampler.convert(chunk.samples, inputRate: chunk.sampleRate)
    } catch {
      Log.session.error("Reamostragem: \(error.localizedDescription, privacy: .private)")
      return
    }
    guard !mono.isEmpty else { return }
    apply(
      placer.place(hostStart: chunk.hostTime, frameCount: mono.count, origin: origin, end: end),
      samples: mono)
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
          try writer.appendSilence(frames: frames)
        case .samples(let range):
          let slice = Array(samples[range])
          try writer.append(samples: slice)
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
