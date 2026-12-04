import Foundation
import Synchronization

/// O áudio de uma faixa em gravação, para quem transcreve ao vivo: mono, Float32, 16 kHz, contíguo
/// desde o começo da faixa, silêncios incluídos, em pedaços de até 1 s. Acaba quando a gravação
/// acaba, ou antes, se um trecho se perdeu na fila: dali em diante os tempos não bateriam.
///
/// Quem consome pede no ritmo dele. É um consumidor só.
public struct LiveAudio: AsyncSequence, Sendable {
  public typealias Element = [Float]

  fileprivate let blocks: AsyncStream<LiveAudioFeed.Block>

  public struct AsyncIterator: AsyncIteratorProtocol {
    private var blocks: AsyncStream<LiveAudioFeed.Block>.AsyncIterator
    /// A posição que o próximo bloco tem de ter.
    private var expected: Int64 = 0
    /// O que falta entregar do bloco em andamento.
    private var current: LiveAudioFeed.Block?

    fileprivate init(blocks: AsyncStream<LiveAudioFeed.Block>.AsyncIterator) {
      self.blocks = blocks
    }

    public mutating func next() async -> [Float]? {
      if current == nil {
        guard let block = await blocks.next(isolation: #isolation), block.frame == expected else {
          return nil
        }
        expected = block.frame + Int64(block.count)
        current = block
      }
      guard var block = current else { return nil }
      let count = Swift.min(block.count, Self.chunkFrames)
      let samples = block.take(count)
      current = block.count > 0 ? block : nil
      return samples
    }

    private static let chunkFrames = Int(TrackFormat.sampleRate)
  }

  public func makeAsyncIterator() -> AsyncIterator {
    AsyncIterator(blocks: blocks.makeAsyncIterator())
  }
}

/// A fila entre o gravador e quem ouve a faixa ao vivo: o transcritor (ticket 28) ou o separador de
/// vozes (ticket 33). É limitada e **nunca bloqueia** quem entrega: cheia, descarta o bloco mais
/// antigo, e dali em diante a faixa está atrasada (`hasLost`) e o arquivo é a fonte da verdade.
public final class LiveAudioFeed: Sendable {
  fileprivate struct Block: Sendable {
    var frame: Int64
    /// Vazio num silêncio, que ocupa a fila sem ocupar memória.
    var samples: [Float]
    var silence: Int
    /// Quantos quadros ainda faltam entregar.
    var count: Int { silence > 0 ? silence : samples.count - offset }
    private var offset = 0

    init(frame: Int64, samples: [Float]) {
      self.frame = frame
      self.samples = samples
      silence = 0
    }

    init(frame: Int64, silence: Int) {
      self.frame = frame
      samples = []
      self.silence = silence
    }

    /// Tira os próximos `length` quadros.
    mutating func take(_ length: Int) -> [Float] {
      if silence > 0 {
        silence -= length
        return [Float](repeating: 0, count: length)
      }
      defer { offset += length }
      return Array(samples[offset..<offset + length])
    }
  }

  private struct State {
    /// O que ainda não completou um bloco.
    var pending: [Float] = []
    var pendingFrame: Int64 = 0
    /// A posição que o próximo pedaço entregue tem de ter.
    var next: Int64 = 0
    var isFinished = false
    var hasLost = false
  }

  public let audio: LiveAudio
  private let continuation: AsyncStream<Block>.Continuation
  private let blockFrames: Int
  /// Quem consome a fila, para o log.
  private let name: String
  private let state = Mutex(State())

  /// `queueBlocks` é quantos blocos esperam o consumidor; cada um junta ao menos `blockFrames`
  /// quadros (meio segundo).
  public init(queueBlocks: Int, blockFrames: Int = 8_000, name: String = "Transcrição ao vivo") {
    let (stream, continuation) = AsyncStream<Block>.makeStream(
      bufferingPolicy: .bufferingNewest(max(1, queueBlocks)))
    audio = LiveAudio(blocks: stream)
    self.continuation = continuation
    self.blockFrames = blockFrames
    self.name = name
  }

  /// Algum trecho se perdeu: o consumidor não acompanhou.
  public var hasLost: Bool { state.withLock { $0.hasLost } }

  /// Chamada pelo gravador, na fila dele. Copia as amostras e volta.
  public func receive(_ chunk: TrackAudio) {
    state.withLock { state in
      guard !state.isFinished, !state.hasLost else { return }
      guard chunk.frame == state.next else {
        lose(&state)
        return
      }
      switch chunk.content {
      case .samples(let samples):
        if state.pending.isEmpty { state.pendingFrame = chunk.frame }
        state.pending += samples
        state.next += Int64(samples.count)
        if state.pending.count >= blockFrames { flush(&state) }
      case .silence(let frames):
        guard frames > 0 else { return }
        flush(&state)
        yield(Block(frame: chunk.frame, silence: frames), &state)
        state.next += Int64(frames)
      }
    }
  }

  /// A faixa acabou: entrega o que sobrou e fecha. Pode ser chamada de novo.
  public func finish() {
    state.withLock { state in
      guard !state.isFinished else { return }
      if !state.hasLost { flush(&state) }
      state.isFinished = true
      continuation.finish()
    }
  }

  private func flush(_ state: inout State) {
    guard !state.pending.isEmpty else { return }
    yield(Block(frame: state.pendingFrame, samples: state.pending), &state)
    state.pending = []
  }

  private func yield(_ block: Block, _ state: inout State) {
    guard !state.hasLost else { return }
    if case .dropped = continuation.yield(block) { lose(&state) }
  }

  private func lose(_ state: inout State) {
    state.hasLost = true
    state.pending = []
    let seconds = Double(state.next) / TrackFormat.sampleRate
    Log.session.notice(
      "\(self.name, privacy: .public): a fila encheu em \(seconds, privacy: .public) s")
    continuation.finish()
  }
}
