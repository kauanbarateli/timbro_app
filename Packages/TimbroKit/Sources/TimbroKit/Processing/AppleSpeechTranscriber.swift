import AVFoundation
import Foundation
import Speech

/// **Motor provisório** (ticket 05): o `SpeechTranscriber` da Apple, do macOS 26, que roda no
/// Mac, sem dependência e sem rede, desde que o modelo do idioma esteja instalado. Vale enquanto
/// o ticket 04 (Prova A2) compara com WhisperKit e Parakeet e escolhe o motor definitivo. Se o
/// `supportedLocales` do Mac não tivesse pt-BR, o plano seria o WhisperKit.
///
/// Não baixa modelos sozinho. A instalação do modelo é um passo explícito do usuário.
///
/// Não passa o `vocabulary` ao motor: o `SpeechTranscriber` devolve o mesmo texto com a lista no
/// `AnalysisContext.contextualStrings`, por arquivo e ao vivo (ticket 38,
/// `docs/evidencias/38/medicoes.md`).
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

  /// O idioma como o motor o chama, com tudo o que a transcrição exige: o Mac oferece, o idioma é
  /// aceito e o modelo está instalado.
  private static func readyLocale(for language: Locale) async throws -> Locale {
    let tag = language.identifier(.bcp47)
    guard SpeechTranscriber.isAvailable else { throw TranscriptionError.unavailable }
    guard let locale = await supportedLocale(for: language) else {
      throw TranscriptionError.languageUnsupported(tag)
    }
    guard await isModelInstalled(for: locale) else {
      throw TranscriptionError.modelMissing(tag)
    }
    return locale
  }

  /// O mesmo motor para o arquivo e ao vivo. Sem `volatileResults`: só chegam resultados finais,
  /// cada um com o seu trecho do áudio.
  private static func makeTranscriber(_ locale: Locale) -> SpeechTranscriber {
    SpeechTranscriber(
      locale: locale, transcriptionOptions: [], reportingOptions: [],
      attributeOptions: [.audioTimeRange])
  }

  /// O trecho de um resultado, ou `nil` se não há texto nele.
  private static func segment(from result: SpeechTranscriber.Result) -> Segment? {
    let text = String(result.text.characters).trimmingCharacters(in: .whitespacesAndNewlines)
    guard !text.isEmpty else { return nil }
    return Segment(
      start: result.range.start.seconds, end: result.range.end.seconds, text: text,
      words: words(in: result.text))
  }

  public func transcribe(
    track: URL, language: Locale, vocabulary: [String],
    progress: @escaping @Sendable (Double) -> Void
  ) async throws -> [Segment] {
    // Sem nenhum quadro de áudio o `SpeechAnalyzer` nunca termina, e não há o que transcrever: o
    // caso de uma faixa em que nada chegou antes de uma queda (ticket 28).
    if let file = try? AVAudioFile(forReading: track), file.length == 0 {
      progress(1)
      return []
    }
    let locale = try await Self.readyLocale(for: language)

    do {
      let file = try AVAudioFile(forReading: track)
      let total = Double(file.length) / file.fileFormat.sampleRate
      let transcriber = Self.makeTranscriber(locale)
      let analyzer = SpeechAnalyzer(modules: [transcriber])

      async let collected: [Segment] = {
        var segments: [Segment] = []
        for try await result in transcriber.results {
          if let segment = Self.segment(from: result) { segments.append(segment) }
          progress(
            TranscriptionProgress.fraction(processed: result.range.end.seconds, total: total))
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

// MARK: Ao vivo (ticket 28)

extension AppleSpeechTranscriber: StreamingTranscriber {
  /// O mesmo `SpeechAnalyzer` do arquivo, alimentado à medida que o áudio chega
  /// (`start(inputSequence:)`). Só os resultados finais saem. O motor consome a entrada no ritmo
  /// dele, e o término vem do fim do áudio: `finalizeAndFinishThroughEndOfInput()` espera ele.
  public func transcribe(
    live audio: LiveAudio, language: Locale, vocabulary: [String],
    finalized: @escaping FinalizedSpeech
  ) async throws {
    let locale = try await Self.readyLocale(for: language)
    let transcriber = Self.makeTranscriber(locale)
    // O formato da faixa em 16 bits, como o arquivo: o motor converte um para um.
    guard
      let format = await transcriber.availableCompatibleAudioFormats.first(where: {
        $0.sampleRate == TrackFormat.sampleRate && $0.channelCount == 1
      })
    else { throw TranscriptionError.unavailable }
    let analyzer = SpeechAnalyzer(modules: [transcriber])
    let results = Task {
      for try await result in transcriber.results {
        await finalized(
          Self.segment(from: result).map { [$0] } ?? [], result.resultsFinalizationTime.seconds)
      }
    }
    do {
      try await withTaskCancellationHandler {
        try await analyzer.start(inputSequence: LiveAnalyzerInput(audio: audio, format: format))
        try await analyzer.finalizeAndFinishThroughEndOfInput()
        try await results.value
      } onCancel: {
        results.cancel()
        Task { await analyzer.cancelAndFinishNow() }
      }
      try Task.checkCancellation()
    } catch {
      results.cancel()
      await analyzer.cancelAndFinishNow()
      if error is CancellationError || Task.isCancelled { throw CancellationError() }
      if let error = error as? TranscriptionError { throw error }
      throw TranscriptionError.failed(error.localizedDescription)
    }
  }
}

/// O áudio ao vivo como o `SpeechAnalyzer` o pede: um `AnalyzerInput` por pedaço, já no formato do
/// motor. Sem horário explícito: a entrada é contígua desde o começo da faixa.
private struct LiveAnalyzerInput: AsyncSequence, Sendable {
  let audio: LiveAudio
  let format: AVAudioFormat

  struct AsyncIterator: AsyncIteratorProtocol {
    var samples: LiveAudio.AsyncIterator
    let format: AVAudioFormat
    var converter: AVAudioConverter?
    var delivered = false

    mutating func next() async throws -> AnalyzerInput? {
      var next = await samples.next()
      // Sem nenhum áudio o motor nunca termina: uma gravação que acaba antes do primeiro trecho
      // leva um instante de silêncio.
      if next == nil, !delivered { next = [Float](repeating: 0, count: Self.silentFrames) }
      guard let samples = next else { return nil }
      delivered = true
      let source = TrackFormat.processing
      if converter == nil { converter = AVAudioConverter(from: source, to: format) }
      guard let converter,
        let input = AVAudioPCMBuffer(
          pcmFormat: source, frameCapacity: AVAudioFrameCount(samples.count)),
        let output = AVAudioPCMBuffer(
          pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count))
      else { throw TrackWriterError.invalidFormat }
      input.frameLength = AVAudioFrameCount(samples.count)
      input.floatChannelData![0].update(from: samples, count: samples.count)
      // Sem mudar a taxa, a conversão é quadro a quadro: nada fica retido para o pedaço seguinte.
      try converter.convert(to: output, from: input)
      return AnalyzerInput(buffer: output)
    }

    private static let silentFrames = 160
  }

  func makeAsyncIterator() -> AsyncIterator {
    AsyncIterator(samples: audio.makeAsyncIterator(), format: format)
  }
}
