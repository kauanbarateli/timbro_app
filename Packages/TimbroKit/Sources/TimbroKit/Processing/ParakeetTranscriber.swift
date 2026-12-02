import AVFoundation
import FluidAudio
import Foundation

/// O segundo motor local (ticket 23): Parakeet TDT 0,6B v3 (NVIDIA), pelo FluidAudio 0.18.5, todo
/// no Mac. Na Prova A2 (voz sintética) ficou entre 2,4% e 7,7% de WER, contra 17,2% e 20,1% da Apple
/// nas faixas de 3 vozes, e processa 1 hora em 8 s (`docs/provas/RESULTADOS-A2.md`).
///
/// Nunca baixa o modelo: sem ele, falha com `TranscriptionError.engineModelMissing`. Ainda não usa
/// o idioma escolhido nem o vocabulário: o v3 reconhece o idioma sozinho, e o reforço de termos
/// pede um segundo modelo.
public struct ParakeetTranscriber: Transcriber {
  public let models: ParakeetModels

  public init(models: ParakeetModels = ParakeetModels()) {
    self.models = models
  }

  /// Faixas mais curtas que isto (o motor exige ao menos 300 ms de áudio) não têm fala a
  /// transcrever, e isso não é uma falha.
  private static let shortestTrack: TimeInterval = 0.5

  @concurrent
  public func transcribe(
    track: URL, language: Locale, vocabulary: [String],
    progress: @escaping @Sendable (Double) -> Void
  ) async throws -> [Segment] {
    let engine = TranscriptionEngine.parakeet.name
    guard models.isInstalled else { throw TranscriptionError.engineModelMissing(engine) }
    // Nem o conserto automático de um modelo corrompido pode abrir a rede aqui.
    ModelHub.offlineMode = true

    let manager = AsrManager(config: .default)
    do {
      // Um modelo que está no disco e não carrega é um modelo que falta: precisa de novo download.
      let loaded = try AsrModels.loadLocal(from: models.repository, version: .v3)
      try await manager.loadModels(loaded)
    } catch {
      Log.session.error("Parakeet: \(error.localizedDescription, privacy: .private)")
      throw TranscriptionError.engineModelMissing(engine)
    }

    do {
      let file = try AVAudioFile(forReading: track)
      let duration = Double(file.length) / file.fileFormat.sampleRate
      guard duration >= Self.shortestTrack else {
        progress(1)
        return []
      }

      let updates = await manager.transcriptionProgressStream
      let consumer = Task {
        do {
          for try await fraction in updates { progress(min(max(fraction, 0), 1)) }
        } catch {}
      }
      defer { consumer.cancel() }

      var state = TdtDecoderState.make(decoderLayers: await manager.decoderLayerCount)
      let result = try await manager.transcribe(track, decoderState: &state)
      progress(1)
      return Self.segments(from: result, duration: duration)
    } catch let error as TranscriptionError {
      throw error
    } catch {
      throw TranscriptionError.failed(error.localizedDescription)
    }
  }

  /// Os trechos de um resultado: pelos tempos dos tokens, ou um só com o texto inteiro se o motor
  /// não os deu.
  static func segments(from result: ASRResult, duration: TimeInterval) -> [Segment] {
    if let timings = result.tokenTimings, !timings.isEmpty {
      return ParakeetSegmenter().segments(from: buildWordTimings(from: timings))
    }
    let text = result.text.trimmingCharacters(in: .whitespacesAndNewlines)
    return text.isEmpty ? [] : [Segment(start: 0, end: duration, text: text)]
  }
}
