import AVFoundation
import Foundation
import Speech

/// **Motor provisório** (ticket 05): o `SpeechTranscriber` da Apple, do macOS 26, que roda no
/// Mac, sem dependência e sem rede, desde que o modelo do idioma esteja instalado. Vale enquanto
/// o ticket 04 (Prova A2) compara com WhisperKit e Parakeet e escolhe o motor definitivo. Se o
/// `supportedLocales` do Mac não tivesse pt-BR, o plano seria o WhisperKit.
///
/// Não baixa modelos sozinho. A instalação do modelo é um passo explícito do usuário.
public struct AppleSpeechTranscriber: Transcriber {
  public init() {}

  /// O idioma, como o Mac o chama, se o motor o aceita.
  public static func supportedLocale(for language: Locale) async -> Locale? {
    LocaleMatching.firstMatch(for: language, in: await SpeechTranscriber.supportedLocales)
  }

  public static func isModelInstalled(for locale: Locale) async -> Bool {
    LocaleMatching.firstMatch(for: locale, in: await SpeechTranscriber.installedLocales) != nil
  }

  /// As palavras do resultado com o tempo que o motor deu a cada uma (`.audioTimeRange`). Texto sem
  /// tempo, como o espaço entre palavras, vai junto da palavra anterior. É o que deixa a montagem
  /// dividir um trecho na fronteira entre dois falantes (ticket 09).
  static func words(in text: AttributedString) -> [Segment.Word] {
    var words: [Segment.Word] = []
    for run in text.runs {
      let piece = String(text[run.range].characters)
      if let range = run.audioTimeRange {
        words.append(
          Segment.Word(start: range.start.seconds, end: range.end.seconds, text: piece))
      } else if var last = words.popLast() {
        last.text += piece
        words.append(last)
      }
    }
    return words
  }

  public func transcribe(
    track: URL, language: Locale, vocabulary: [String],
    progress: @escaping @Sendable (Double) -> Void
  ) async throws -> [Segment] {
    let tag = language.identifier(.bcp47)
    guard SpeechTranscriber.isAvailable else { throw TranscriptionError.unavailable }
    guard let locale = await Self.supportedLocale(for: language) else {
      throw TranscriptionError.languageUnsupported(tag)
    }
    guard await Self.isModelInstalled(for: locale) else {
      throw TranscriptionError.modelMissing(tag)
    }

    do {
      let file = try AVAudioFile(forReading: track)
      let total = Double(file.length) / file.fileFormat.sampleRate
      // Sem `volatileResults`: só chegam resultados finais, cada um com o seu trecho do áudio.
      let transcriber = SpeechTranscriber(
        locale: locale, transcriptionOptions: [], reportingOptions: [],
        attributeOptions: [.audioTimeRange])
      let analyzer = SpeechAnalyzer(modules: [transcriber])

      async let collected: [Segment] = {
        var segments: [Segment] = []
        for try await result in transcriber.results {
          let range = result.range
          let text = String(result.text.characters).trimmingCharacters(in: .whitespacesAndNewlines)
          if !text.isEmpty {
            segments.append(
              Segment(
                start: range.start.seconds, end: range.end.seconds, text: text,
                words: Self.words(in: result.text)))
          }
          progress(TranscriptionProgress.fraction(processed: range.end.seconds, total: total))
        }
        return segments
      }()

      _ = try await analyzer.analyzeSequence(from: file)
      try await analyzer.finalizeAndFinishThroughEndOfInput()
      let segments = try await collected
      progress(1)
      return segments
    } catch let error as TranscriptionError {
      throw error
    } catch {
      throw TranscriptionError.failed(error.localizedDescription)
    }
  }
}
