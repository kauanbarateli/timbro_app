import AVFoundation
import FluidAudio
import Foundation

/// O segundo motor local: o Parakeet Ultra (ticket 31), ou o Parakeet TDT 0,6B v3 (ticket 23) de
/// quem o baixou antes e ainda não tem o Ultra. Tudo no Mac, pelo FluidAudio 0.18.5. As medidas em
/// pt-BR, com voz sintética, estão em `docs/evidencias/31/`.
///
/// Cada faixa usa o modelo congelado na sessão em que está (`ParakeetModels.version(forTrack:)`).
/// Nunca baixa o modelo: sem ele, falha com `TranscriptionError.engineModelMissing`. Reconhece o
/// idioma sozinho, e com o Ultra reforça os **Nomes e termos preferidos** (`ParakeetVocabulary`).
public struct ParakeetTranscriber: ParakeetTranscribing {
  public let models: ParakeetModels

  public init(models: ParakeetModels = ParakeetModels()) {
    self.models = models
  }

  public var versionForNewRecording: ParakeetVersion { models.versionForNewRecording }
  public var installedVersion: ParakeetVersion? { models.currentVersion }

  /// Faixas mais curtas que isto (o motor exige ao menos 300 ms de áudio) não têm fala a
  /// transcrever, e isso não é uma falha.
  private static let shortestTrack: TimeInterval = 0.5

  @concurrent
  public func transcribe(
    track: URL, language: Locale, vocabulary: [String],
    progress: @escaping @Sendable (Double) -> Void
  ) async throws -> [Segment] {
    let engine = TranscriptionEngine.parakeet.name
    guard let version = models.version(forTrack: track) else {
      throw TranscriptionError.engineModelMissing(engine)
    }
    // Nem o conserto automático de um modelo corrompido pode abrir a rede aqui.
    ModelHub.offlineMode = true

    let manager = AsrManager(config: .default)
    do {
      // Um modelo que está no disco e não carrega é um modelo que falta: precisa de novo download.
      let loaded =
        switch version {
        case .v3: try AsrModels.loadLocal(from: models.folder(of: .v3), version: .v3)
        case .ultra: try AsrModels.loadLocal(from: models.folder(of: .ultra), version: .ultra)
        }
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

      // Os termos só chegam ao Ultra; a barra reserva a metade final para o reforço.
      let boosts = version == .ultra && !vocabulary.isEmpty
      let share = boosts ? Self.recognitionShare : 1
      let updates = await manager.transcriptionProgressStream
      let consumer = Task {
        do {
          for try await fraction in updates { progress(min(max(fraction, 0), 1) * share) }
        } catch {}
      }
      defer { consumer.cancel() }

      var state = TdtDecoderState.make(decoderLayers: await manager.decoderLayerCount)
      let result = try await manager.transcribe(track, decoderState: &state)
      consumer.cancel()
      progress(share)
      let boosted =
        boosts
        ? try await boostedSegments(result, track: track, terms: vocabulary) { fraction in
          progress(share + fraction * (1 - share))
        } : nil
      progress(1)
      return boosted ?? Self.segments(from: result, duration: duration)
    } catch let error as TranscriptionError {
      throw error
    } catch is CancellationError {
      throw CancellationError()
    } catch {
      throw TranscriptionError.failed(error.localizedDescription)
    }
  }

  /// Onde a barra está quando o texto sai e o reforço dos termos começa.
  private static let recognitionShare = 0.5

  /// Os trechos com os termos reforçados, ou `nil` para ficar com o texto do motor: o reforço nunca
  /// faz a transcrição falhar.
  private func boostedSegments(
    _ result: ASRResult, track: URL, terms: [String], progress: @Sendable (Double) -> Void
  ) async throws -> [Segment]? {
    guard let timings = result.tokenTimings, !timings.isEmpty else { return nil }
    do {
      let ctc = try await CtcModels.loadDirect(from: models.folder(of: .vocabulary))
      let words = try await ParakeetVocabulary.boost(
        timings, track: track, terms: terms, models: ctc, progress: progress)
      return ParakeetSegmenter().segments(from: words)
    } catch is CancellationError {
      throw CancellationError()
    } catch {
      Log.session.error("Parakeet, termos: \(error.localizedDescription, privacy: .private)")
      return nil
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
