import AVFoundation
import Foundation
import Speech
import Testing

@testable import TimbroKit

/// A medida dos termos no motor da Apple (ticket 38), no corpus do ticket 36: sem lista e com listas
/// de 5, 30 e 100 termos pelo `AnalysisContext`, por arquivo e ao vivo, as condições intercaladas no
/// mesmo processo. **Opcional**:
///
///     TIMBRO_APPLE_TERMS_CORPUS=~/TimbroProvas/36
///     TIMBRO_APPLE_TERMS_OUT=<arquivo .md>
///     TIMBRO_APPLE_TERMS_REPEATS=3
private enum Study {
  static let environment = ProcessInfo.processInfo.environment
  static var corpus: URL? {
    environment["TIMBRO_APPLE_TERMS_CORPUS"].map { URL(filePath: $0, directoryHint: .isDirectory) }
  }
  static var repeats: Int { environment["TIMBRO_APPLE_TERMS_REPEATS"].flatMap(Int.init) ?? 3 }
  static let language = Locale(identifier: "pt-BR")
}

/// O motor da Apple com os termos no contexto do analisador. Igual ao `AppleSpeechTranscriber`, mais
/// o `setContext`: é o que se mede antes de mudar o app.
private enum AppleWithContext {
  private static func transcriber() async throws -> SpeechTranscriber {
    guard let locale = await AppleSpeechTranscriber.supportedLocale(for: Study.language) else {
      throw TranscriptionError.unavailable
    }
    return SpeechTranscriber(
      locale: locale, transcriptionOptions: [], reportingOptions: [],
      attributeOptions: [.audioTimeRange])
  }

  static func context(_ terms: [String]) -> AnalysisContext {
    let context = AnalysisContext()
    context.contextualStrings[.general] = terms
    return context
  }

  private static func segment(_ result: SpeechTranscriber.Result) -> Segment? {
    let text = String(result.text.characters).trimmingCharacters(in: .whitespacesAndNewlines)
    guard !text.isEmpty else { return nil }
    return Segment(
      start: result.range.start.seconds, end: result.range.end.seconds, text: text,
      words: AppleSpeechTranscriber.words(in: result.text))
  }

  static func file(_ track: URL, terms: [String]) async throws -> [Segment] {
    let file = try AVAudioFile(forReading: track)
    if file.length == 0 { return [] }
    let transcriber = try await transcriber()
    let analyzer = SpeechAnalyzer(modules: [transcriber])
    if !terms.isEmpty { try await analyzer.setContext(context(terms)) }
    async let collected: [Segment] = {
      var segments: [Segment] = []
      for try await result in transcriber.results {
        if let segment = Self.segment(result) { segments.append(segment) }
      }
      return segments
    }()
    _ = try await analyzer.analyzeSequence(from: file)
    try await analyzer.finalizeAndFinishThroughEndOfInput()
    return try await collected
  }

  /// Por arquivo, com a lista dada já na criação do analisador, em vez do `setContext`.
  static func fileWithContextAtCreation(_ track: URL, terms: [String]) async throws -> [Segment] {
    let file = try AVAudioFile(forReading: track)
    if file.length == 0 { return [] }
    let transcriber = try await transcriber()
    let analyzer = try await SpeechAnalyzer(
      inputAudioFile: file, modules: [transcriber], analysisContext: context(terms),
      finishAfterFile: true)
    var segments: [Segment] = []
    for try await result in transcriber.results {
      if let segment = segment(result) { segments.append(segment) }
    }
    withExtendedLifetime(analyzer) {}
    return segments
  }

  /// O motor ao vivo com contexto, pelo caminho do app (`TrackRecorder` e `LiveTranscriber`).
  struct Streaming: StreamingTranscriber {
    func transcribe(
      live audio: LiveAudio, language: Locale, vocabulary: [String],
      finalized: @escaping FinalizedSpeech
    ) async throws {
      let transcriber = try await AppleWithContext.transcriber()
      guard
        let format = await transcriber.availableCompatibleAudioFormats.first(where: {
          $0.sampleRate == TrackFormat.sampleRate && $0.channelCount == 1
        })
      else { throw TranscriptionError.unavailable }
      let analyzer = SpeechAnalyzer(modules: [transcriber])
      if !vocabulary.isEmpty { try await analyzer.setContext(AppleWithContext.context(vocabulary)) }
      let results = Task {
        for try await result in transcriber.results {
          await finalized(
            AppleWithContext.segment(result).map { [$0] } ?? [],
            result.resultsFinalizationTime.seconds)
        }
      }
      try await analyzer.start(inputSequence: ProbeInput(audio: audio, format: format))
      try await analyzer.finalizeAndFinishThroughEndOfInput()
      try await results.value
    }
  }

  private struct ProbeInput: AsyncSequence, Sendable {
    let audio: LiveAudio
    let format: AVAudioFormat

    struct AsyncIterator: AsyncIteratorProtocol {
      var samples: LiveAudio.AsyncIterator
      let format: AVAudioFormat
      var converter: AVAudioConverter?

      mutating func next() async throws -> AnalyzerInput? {
        guard let samples = await samples.next() else { return nil }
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
        try converter.convert(to: output, from: input)
        return AnalyzerInput(buffer: output)
      }
    }

    func makeAsyncIterator() -> AsyncIterator {
      AsyncIterator(samples: audio.makeAsyncIterator(), format: format)
    }
  }

  static func live(_ track: URL, terms: [String]) async throws -> [Segment] {
    let samples = try EvalEngines.samples(of: track)
    let folder = FileManager.default.temporaryDirectory.appending(
      path: "timbro-t38-\(UUID().uuidString)", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    var limits = LiveTranscriptionLimits()
    limits.queueBlocks = 1_000_000
    limits.finishTimeout = .seconds(900)
    let live = await LiveTranscriber(
      engine: Streaming(), language: Study.language, vocabulary: terms, limits: limits)
    let recorder = try TrackRecorder(
      url: folder.appending(path: "faixa.caf"), origin: 0, onAudio: { live.receive($0) })
    for index in stride(from: 0, to: samples.count, by: 1_600) {
      recorder.deliver(
        AudioChunk(
          hostTime: Double(index) / 16_000, sampleRate: 16_000,
          samples: Array(samples[index..<min(index + 1_600, samples.count)])))
    }
    recorder.close(atHost: Double(samples.count) / 16_000)
    _ = recorder.finish()
    guard case .complete(let segments) = await live.finish() else {
      throw EvalError.setup("o ao vivo não completou")
    }
    return segments
  }
}

@Suite("Termos no motor da Apple (opcional)", .enabled(if: Study.corpus != nil), .serialized)
struct AppleTermsStudyTests {
  /// Nomes que ninguém diz, para encher a lista até o tamanho de uma de verdade.
  private static let filler = """
    Alberto Bianca Caetano Danilo Eduarda Fabrício Giovana Heitor Isadora Joaquim Kelvin Larissa
    Murilo Natália Otávio Priscila Rafaela Samuel Tainá Valentina Wesley Yago Zuleide Amazon Slack
    Notion Jira Trello Asana Stripe Shopify Twilio Snowflake Databricks Terraform Ansible Jenkins
    GitLab Bitbucket Cloudflare Sentry Prometheus Redis Postgres MongoDB Elastic Kafka RabbitMQ
    Pipedrive HubSpot Salesforce Looker Metabase Airflow Retool Zapier Webflow Linear Miro Canva
    Loom Mixpanel Amplitude Segment Intercom Freshdesk Pagar.me Iugu Datadog Zendesk Grafana
    Vercel Supabase Kubernetes Araponga Mercúrio Ubatuba Tamoio Guarani Jequitibá
    """.split(whereSeparator: \.isWhitespace).map(String.init)

  private static let sizes = [0, 5, 30, 100]

  /// A lista de um tamanho: primeiro os termos do clipe que são ditos nele, depois os outros da lista
  /// e o enchimento.
  private static func list(_ size: Int, for clip: EvalClip) -> [String] {
    guard size > 0 else { return [] }
    let words = Set(
      EvalNormalizer.plainWords(clip.reference(.microphone) + " " + clip.reference(.meeting)))
    let said = clip.termos.filter { term in
      EvalNormalizer.plainWords(term).allSatisfy(words.contains)
    }
    var seen: Set<String> = []
    let all = (said + clip.lista + filler).filter { seen.insert($0.lowercased()).inserted }
    return Array(all.prefix(size))
  }

  private struct Tally {
    var wer = EvalWER()
    var cleanWER = EvalWER()
    var allTerms = EvalTermTally()
    /// Só os cinco termos da lista curta, para comparar a mesma coisa em todas as condições.
    var five = EvalTermTally()
    var seconds: [Double] = []
  }

  @Test("sem lista e com 5, 30 e 100 termos, por arquivo e ao vivo")
  func study() async throws {
    let corpus = try #require(Study.corpus)
    let wanted = ["termos-a", "termos-b", "termos-c", "limpo", "numeros", "t31-a", "t31-b"]
    let clips = try EvalClip.load(from: corpus).filter { wanted.contains($0.clipe) }
    try #require(clips.count == wanted.count, "faltam clipes; rode Eval/gerar.py")
    _ = try await AppleWithContext.file(clips[0].url(.microphone), terms: ["Timbro"])

    var tallies: [String: Tally] = [:]
    var lines: [String] = []
    var texts: [String: [String]] = [:]
    for (clipIndex, clip) in clips.enumerated() {
      var seconds: [String: [Double]] = [:]
      var heard: [String: [EvalTrack: [Segment]]] = [:]
      var conditions: [(path: String, size: Int)] = []
      for path in ["arquivo", "ao-vivo"] {
        for size in Self.sizes { conditions.append((path, size)) }
      }
      for repetition in 0..<Study.repeats {
        let order = (repetition + clipIndex).isMultiple(of: 2) ? conditions : conditions.reversed()
        for condition in order {
          let key = "\(condition.path) \(condition.size)"
          let terms = Self.list(condition.size, for: clip)
          let start = ContinuousClock.now
          var segments: [EvalTrack: [Segment]] = [:]
          for track in EvalTrack.allCases {
            segments[track] =
              condition.path == "arquivo"
              ? try await AppleWithContext.file(clip.url(track), terms: terms)
              : try await AppleWithContext.live(clip.url(track), terms: terms)
          }
          let duration = start.duration(to: .now)
          seconds[key, default: []].append(
            Double(duration.components.seconds) + Double(duration.components.attoseconds) / 1e18)
          if repetition == 0 { heard[key] = segments }
          if repetition > 0, let first = heard[key] {
            let same = EvalTrack.allCases.allSatisfy {
              first[$0]?.map(\.text) == segments[$0]?.map(\.text)
            }
            if !same {
              texts[key, default: []].append("\(clip.clipe) mudou na repetição \(repetition)")
            }
          }
        }
      }
      for condition in conditions {
        let key = "\(condition.path) \(condition.size)"
        let segments = try #require(heard[key])
        var tally = tallies[key] ?? Tally()
        let list = Self.list(condition.size, for: clip)
        var clipWER = EvalWER()
        var clipTerms = EvalTermTally()
        for track in EvalTrack.allCases {
          let reference = clip.reference(track)
          let text = (segments[track] ?? []).map(\.text).joined(separator: " ")
          clipWER = clipWER + .score(reference: reference, hypothesis: text)
          clipTerms.add(
            reference: reference, hypothesis: text, terms: clip.termos, list: clip.lista + list)
          tally.five.add(
            reference: reference, hypothesis: text,
            terms: Self.list(5, for: clip).filter { clip.termos.contains($0) }, list: [])
        }
        tally.wer = tally.wer + clipWER
        if clip.clipe == "limpo" { tally.cleanWER = tally.cleanWER + clipWER }
        tally.allTerms = tally.allTerms + clipTerms
        tally.seconds.append(EvalReport.median(seconds[key] ?? []))
        tallies[key] = tally
        lines.append(
          "| \(clip.clipe) | \(condition.path) | \(condition.size) | \(EvalReport.percent(clipWER.rate)) "
            + "| \(clipTerms.hits)/\(clipTerms.spoken) | \(clipTerms.excess) "
            + "| \(String(format: "%.1f", EvalReport.median(seconds[key] ?? []))) s |")
        print(
          "Apple com termos · \(clip.clipe) · \(key): WER \(EvalReport.percent(clipWER.rate)), termos \(clipTerms.hits)/\(clipTerms.spoken)"
        )
      }
    }

    var table = [
      "## Somado por condição (\(Study.repeats) repetições, tempo: soma das medianas)", "",
      "| caminho | lista | WER (todos) | WER limpo | termos ditos certos | os 5 da lista curta | sobra | tempo |",
      "|---|---|---|---|---|---|---|---|",
    ]
    for path in ["arquivo", "ao-vivo"] {
      for size in Self.sizes {
        let tally = try #require(tallies["\(path) \(size)"])
        table.append(
          "| \(path) | \(size) | \(EvalReport.percent(tally.wer.rate)) | \(EvalReport.percent(tally.cleanWER.rate)) "
            + "| \(tally.allTerms.hits)/\(tally.allTerms.spoken) | \(tally.five.hits)/\(tally.five.spoken) "
            + "| \(tally.allTerms.excess) | \(String(format: "%.1f", tally.seconds.reduce(0, +))) s |"
        )
      }
    }
    table += [
      "", "## Por clipe", "", "| clipe | caminho | lista | WER | termos | sobra | tempo |",
      "|---|---|---|---|---|---|---|",
    ]
    table += lines
    let changed = texts.values.flatMap { $0 }
    table += [
      "",
      "Textos que mudaram entre repetições: \(changed.isEmpty ? "nenhum" : changed.joined(separator: "; "))",
    ]
    try (table.joined(separator: "\n") + "\n").write(
      toFile: try #require(Study.environment["TIMBRO_APPLE_TERMS_OUT"]), atomically: true,
      encoding: .utf8)
  }

  /// A lista pelas duas portas do SDK, com o texto comparado palavra por palavra com o sem lista.
  @Test("o SpeechTranscriber muda o texto com a lista, no setContext ou na criação?")
  func textWithAndWithoutTheList() async throws {
    let corpus = try #require(Study.corpus)
    let clips = try EvalClip.load(from: corpus).filter {
      ["termos-a", "termos-b", "termos-c", "t31-a", "t31-b"].contains($0.clipe)
    }
    for clip in clips {
      for track in EvalTrack.allCases {
        let list = Self.list(30, for: clip)
        let plain = try await AppleWithContext.file(clip.url(track), terms: []).map(\.text)
        let set = try await AppleWithContext.file(clip.url(track), terms: list).map(\.text)
        let created = try await AppleWithContext.fileWithContextAtCreation(
          clip.url(track), terms: list
        ).map(\.text)
        print(
          "Apple com termos · \(clip.clipe) \(track.rawValue): \(plain.joined().count) letras; igual ao sem lista: setContext \(set == plain), na criação \(created == plain)"
        )
      }
    }
  }

  /// O `DictationTranscriber`, só para responder se é ele quem usa a lista. Só roda com o modelo de
  /// ditado em pt-BR já instalado no Mac: a medida não baixa nada.
  @Test("o DictationTranscriber usa a lista?")
  func dictation() async throws {
    let installed = await DictationTranscriber.installedLocales
    guard let locale = LocaleMatching.firstMatch(for: Study.language, in: installed) else {
      print("Apple com termos · DictationTranscriber pt-BR não instalado: não medido")
      return
    }
    let corpus = try #require(Study.corpus)
    let clips = try EvalClip.load(from: corpus).filter {
      ["termos-a", "termos-b"].contains($0.clipe)
    }
    var tallies: [Int: (EvalWER, EvalTermTally)] = [:]
    for clip in clips {
      for size in [0, 30] {
        for track in EvalTrack.allCases {
          let file = try AVAudioFile(forReading: clip.url(track))
          let transcriber = DictationTranscriber(locale: locale, preset: .timeIndexedLongDictation)
          let analyzer = SpeechAnalyzer(modules: [transcriber])
          if size > 0 {
            try await analyzer.setContext(AppleWithContext.context(Self.list(size, for: clip)))
          }
          async let collected: String = {
            var parts: [String] = []
            for try await result in transcriber.results {
              parts.append(String(result.text.characters))
            }
            return parts.joined(separator: " ")
          }()
          _ = try await analyzer.analyzeSequence(from: file)
          try await analyzer.finalizeAndFinishThroughEndOfInput()
          let text = try await collected
          var tally = tallies[size] ?? (EvalWER(), EvalTermTally())
          tally.0 = tally.0 + .score(reference: clip.reference(track), hypothesis: text)
          tally.1.add(
            reference: clip.reference(track), hypothesis: text, terms: clip.termos, list: clip.lista
          )
          tallies[size] = tally
        }
      }
    }
    for size in [0, 30] {
      let tally = try #require(tallies[size])
      print(
        "Apple com termos · DictationTranscriber, lista de \(size): WER \(EvalReport.percent(tally.0.rate)), termos \(tally.1.hits)/\(tally.1.spoken), sobra \(tally.1.excess)"
      )
    }
  }
}
