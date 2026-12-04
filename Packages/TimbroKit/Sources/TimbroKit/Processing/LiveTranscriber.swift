import Foundation

/// Um motor que transcreve a faixa enquanto ela chega (ticket 28).
public protocol StreamingTranscriber: Sendable {
  /// Transcreve `audio` à medida que ele chega. Chama `finalized`, em ordem, com os trechos que não
  /// mudam mais e até que segundo da faixa eles cobrem (trechos provisórios não entram). Volta
  /// quando o áudio acaba e todo o resto foi finalizado. Cancelar a tarefa encerra o motor.
  func transcribe(
    live audio: LiveAudio, language: Locale, vocabulary: [String],
    finalized: @escaping FinalizedSpeech
  ) async throws
}

/// Os trechos finais que um motor ao vivo entrega e até que segundo da faixa eles cobrem.
public typealias FinalizedSpeech =
  @Sendable @concurrent (_ segments: [Segment], _ through: TimeInterval) async -> Void

/// Os tamanhos e prazos da transcrição ao vivo. Os testes encurtam os prazos.
public struct LiveTranscriptionLimits: Sendable {
  /// Quantos blocos de meio segundo ou mais a fila guarda entre o gravador e o motor: cerca de um
  /// minuto.
  public var queueBlocks = 120
  /// De quanto em quanto tempo de gravação os trechos finais vão para o disco, em segundos.
  public var checkpointEvery: TimeInterval = 15
  /// De quanto em quanto tempo a sessão confere se há o que salvar.
  public var checkpointPoll = Duration.seconds(1)
  /// Quanto esperar, ao parar, o motor finalizar o resto antes de desistir e ler o arquivo.
  public var finishTimeout = Duration.seconds(60)
  /// Quanto antes da marca a recuperação recomeça a transcrição do arquivo, para o motor ter
  /// contexto, em segundos.
  public var tailLead: TimeInterval = 1

  public init() {}
}

/// Transcreve uma faixa enquanto ela é gravada (ticket 28). O gravador entrega o que escreveu
/// (`receive`) por uma fila limitada que nunca o bloqueia; o motor devolve os trechos finais, que
/// ficam aqui com a marca de até onde cobrem.
public actor LiveTranscriber {
  /// O que já é final, para o ponto de salvamento.
  public struct Checkpoint: Equatable, Sendable {
    public var segments: [Segment]
    /// Até que segundo da faixa os trechos cobrem.
    public var covered: TimeInterval
    /// Aumenta a cada novidade do motor.
    public var revision: Int
  }

  public enum Outcome: Equatable, Sendable {
    /// A faixa inteira transcrita.
    case complete([Segment])
    /// O motor não acompanhou e a fila perdeu um trecho.
    case lagged
    case failed
    /// O motor não terminou no prazo.
    case timedOut
  }

  private let feed: LiveAudioFeed
  private let finishTimeout: Duration
  private var segments: [Segment] = []
  private var covered: TimeInterval = 0
  private var revision = 0
  private var isAbandoned = false
  private var hasFailed = false
  /// Verdadeiro se o motor terminou sem erro.
  private var engine: Task<Bool, Never>?

  public init(
    engine transcriber: any StreamingTranscriber, language: Locale, vocabulary: [String],
    limits: LiveTranscriptionLimits = LiveTranscriptionLimits()
  ) async {
    feed = LiveAudioFeed(queueBlocks: limits.queueBlocks)
    finishTimeout = limits.finishTimeout
    let audio = feed.audio
    engine = Task {
      do {
        try await transcriber.transcribe(
          live: audio, language: language, vocabulary: vocabulary,
          finalized: { segments, through in await self.add(segments, through: through) })
        return true
      } catch is CancellationError {
        return false
      } catch {
        Log.session.error("Transcrição ao vivo: \(error.localizedDescription, privacy: .private)")
        self.fail()
        return false
      }
    }
  }

  /// Chamada pelo gravador, na fila dele. Não espera o motor.
  public nonisolated func receive(_ audio: TrackAudio) { feed.receive(audio) }

  /// O que já é final agora, ou `nil` se esta faixa já não serve ao vivo (atrasou ou falhou).
  public func checkpoint() -> Checkpoint? {
    guard !hasFailed, !feed.hasLost else { return nil }
    return Checkpoint(segments: segments, covered: covered, revision: revision)
  }

  /// A gravação acabou: entrega o resto ao motor e espera ele finalizar.
  public func finish() async -> Outcome {
    feed.finish()
    if feed.hasLost {
      cancel()
      return .lagged
    }
    guard let engine else { return .failed }
    let succeeded = await engine.value(within: finishTimeout)
    if feed.hasLost {
      cancel()
      return .lagged
    }
    switch succeeded {
    case true?: return .complete(segments)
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
    engine?.cancel()
  }

  private func add(_ new: [Segment], through: TimeInterval) {
    guard !isAbandoned else { return }
    segments += new
    covered = max(covered, through, new.last?.end ?? 0)
    revision += 1
  }

  private func fail() { hasFailed = true }

}

extension Task where Success: Sendable, Failure == Never {
  /// O resultado da tarefa, ou `nil` se o prazo passou antes. Uma tarefa que ignora o cancelamento
  /// não prende quem espera.
  func value(within timeout: Duration) async -> Success? {
    let (answers, continuation) = AsyncStream<Success?>.makeStream()
    Task<Void, Never> { continuation.yield(await self.value) }
    let timer = Task<Void, Never> {
      try? await Task<Never, Never>.sleep(for: timeout)
      continuation.yield(nil)
    }
    defer {
      timer.cancel()
      continuation.finish()
    }
    for await first in answers { return first }
    return nil
  }
}
