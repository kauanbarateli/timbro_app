import AVFoundation
import Foundation
import Synchronization
import Testing

@testable import TimbroKit

/// Teste **opcional** do ticket 28, com o `SpeechTranscriber` de verdade. O `make test` não o roda:
/// ele precisa das faixas sintéticas da prova A2, que não vão para o git, e do modelo de pt-BR no
/// Mac. Não toca som nem abre microfone: entrega as amostras do arquivo direto ao código, em pedaços
/// de 100 ms, como o gravador entrega. Ligue por variáveis de ambiente:
///
///     TIMBRO_LIVE_AUDIO=<pasta com 1voz.caf, 1voz-ruido.caf, 3vozes.caf, 3vozes-ruido.caf, longa.caf,
///                        hora.caf e os .txt>
///     TIMBRO_LIVE_OUT=<pasta onde gravar os relatórios>                        (opcional)
///     TIMBRO_LIVE_DIARIZATION_MODELS=<pasta que contém speaker-diarization/>   (opcional)
///
/// `~/TimbroProvas/A2/sintetico/` serve. Os testes ficam numa suíte só, serializada: com a máquina
/// quieta o motor é determinístico, mas outro `SpeechAnalyzer` ou uma compilação ao lado mudam até
/// 2% das palavras, **também no caminho por arquivo**. Por isso cada comparação lê o arquivo duas
/// vezes: o que as duas leituras mudam entre si é o ruído daquela rodada, e o ao vivo não pode mudar
/// mais que ele (nem mais que 1 ponto de WER e 100 ms, com a máquina quieta).
private enum RealLive {
  static let environment = ProcessInfo.processInfo.environment
  static var audio: URL? {
    environment["TIMBRO_LIVE_AUDIO"].map { URL(filePath: $0, directoryHint: .isDirectory) }
  }
  static var output: URL? {
    environment["TIMBRO_LIVE_OUT"].map { URL(filePath: $0, directoryHint: .isDirectory) }
  }
  static var diarizationModels: URL? {
    environment["TIMBRO_LIVE_DIARIZATION_MODELS"].map {
      URL(filePath: $0, directoryHint: .isDirectory)
    }
  }
  static let language = Locale(identifier: "pt-BR")

  static let tracks: [(name: String, reference: String)] = [
    ("1voz", "1voz"), ("1voz-ruido", "1voz"), ("3vozes", "3vozes"), ("3vozes-ruido", "3vozes"),
    ("longa", "longa"),
  ]

  static func samples(_ name: String) throws -> [Float] {
    let url = try #require(audio).appending(path: "\(name).caf")
    let file = try AVAudioFile(forReading: url, commonFormat: .pcmFormatFloat32, interleaved: false)
    let buffer = try #require(
      AVAudioPCMBuffer(
        pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)))
    try file.read(into: buffer)
    try #require(file.processingFormat.sampleRate == 16_000)
    return Array(
      UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength)))
  }

  static func reference(_ name: String) throws -> String {
    try String(contentsOf: try #require(audio).appending(path: "\(name).txt"), encoding: .utf8)
  }

  static func wer(_ reference: String, _ segments: [Segment]) -> Double {
    RealParakeetSupport.wer(reference: reference, hypothesis: text(segments)).rate
  }

  static func text(_ segments: [Segment]) -> String {
    segments.map(\.text).joined(separator: " ")
  }

  /// Quantas palavras mudam de uma transcrição para a outra (normalizadas, como no WER).
  static func wordEdits(_ a: [Segment], _ b: [Segment]) -> Int {
    RealParakeetSupport.wer(reference: text(a), hypothesis: text(b)).errors
  }

  static func report(_ name: String, _ lines: [String]) throws {
    for line in lines { print("Ao vivo · \(line)") }
    guard let output else { return }
    try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
    try (lines.joined(separator: "\n") + "\n").write(
      to: output.appending(path: name), atomically: true, encoding: .utf8)
  }

  static func percent(_ rate: Double) -> String { String(format: "%.2f%%", rate * 100) }
}

/// Uma palavra com o seu tempo, para comparar os dois caminhos.
private struct TimedWord {
  var key: String
  var start: Double
  var end: Double

  static func all(_ segments: [Segment]) -> [TimedWord] {
    segments.flatMap(\.words).compactMap { word in
      let key = word.text.lowercased().filter { $0.isLetter || $0.isNumber }
      return key.isEmpty ? nil : TimedWord(key: key, start: word.start, end: word.end)
    }
  }

  /// O maior desvio de tempo entre as palavras que os dois lados têm (subsequência comum), e
  /// quantas são.
  static func worstSkew(_ a: [TimedWord], _ b: [TimedWord]) -> (skew: Double, matched: Int) {
    let n = a.count
    let m = b.count
    guard n > 0, m > 0 else { return (0, 0) }
    var length = [[Int32]](repeating: [Int32](repeating: 0, count: m + 1), count: n + 1)
    for i in stride(from: n - 1, through: 0, by: -1) {
      for j in stride(from: m - 1, through: 0, by: -1) {
        length[i][j] =
          a[i].key == b[j].key
          ? length[i + 1][j + 1] + 1 : max(length[i + 1][j], length[i][j + 1])
      }
    }
    var i = 0
    var j = 0
    var worst = 0.0
    var matched = 0
    while i < n, j < m {
      if a[i].key == b[j].key {
        worst = max(worst, abs(a[i].start - b[j].start), abs(a[i].end - b[j].end))
        matched += 1
        i += 1
        j += 1
      } else if length[i + 1][j] >= length[i][j + 1] {
        i += 1
      } else {
        j += 1
      }
    }
    return (worst, matched)
  }
}

/// Como ficou a junção de uma recuperação: as primeiras palavras que o resto trouxe contra as que o
/// arquivo inteiro tem depois da marca. A parte salva é o começo dele, palavra por palavra.
private enum Seam: Equatable {
  case clean
  case repeated(Int)
  case lost(Int)
  /// O motor escolheu outras palavras no começo do resto.
  case differs

  static func of(saved: Int, full: [String], joined: [String]) -> Seam {
    if full.count == saved, joined.count == saved { return .clean }
    func matches(_ shift: Int) -> Bool {
      let from = saved + shift
      guard from >= 0, from <= full.count else { return false }
      let length = min(3, full.count - from, joined.count - saved)
      return length > 0
        && Array(full[from..<from + length]) == Array(joined[saved..<saved + length])
    }
    if matches(0) { return .clean }
    for shift in 1...4 {
      if matches(-shift) { return .repeated(shift) }
      if matches(shift) { return .lost(shift) }
    }
    return .differs
  }
}

/// O motor da Apple, guardando cada leva de trechos finais: é o que o ponto de salvamento teria no
/// disco naquele momento.
private final class RecordingAppleEngine: StreamingTranscriber {
  struct Save: Sendable {
    var segments: [Segment]
    var covered: Double
  }

  private let saves = Mutex<[Save]>([])
  var all: [Save] { saves.withLock { $0 } }

  func transcribe(
    live audio: LiveAudio, language: Locale, vocabulary: [String],
    finalized: @escaping FinalizedSpeech
  ) async throws {
    try await AppleSpeechTranscriber().transcribe(
      live: audio, language: language, vocabulary: vocabulary,
      finalized: { segments, through in
        if !segments.isEmpty {
          self.saves.withLock {
            let before = $0.last?.segments ?? []
            $0.append(
              Save(segments: before + segments, covered: max(through, segments.last?.end ?? 0)))
          }
        }
        await finalized(segments, through)
      })
  }
}

/// Uma fonte falsa que entrega o áudio sintético conforme o relógio manual anda, em pedaços de
/// 100 ms.
private final class SyntheticSource: AudioSource {
  private let samples: [Float]
  private let running = Mutex(false)

  init(_ samples: [Float]) { self.samples = samples }

  func start(sink: any AudioSink, clock: any SessionClock) async throws {
    running.withLock { $0 = true }
    let origin = clock.hostTime()
    (clock as? ManualClock)?.onAdvance { [self] from, to in
      guard running.withLock({ $0 }) else { return }
      var index = Int(((from - origin) * 16_000).rounded())
      let end = min(samples.count, Int(((to - origin) * 16_000).rounded()))
      while index < end {
        let count = min(1_600, end - index)
        sink.deliver(
          AudioChunk(
            hostTime: origin + Double(index) / 16_000, sampleRate: 16_000,
            samples: Array(samples[index..<index + count])))
        index += count
      }
    }
  }

  func stop() async { running.withLock { $0 = false } }
}

/// O caminho por arquivo, contando quantas faixas leu.
private final class CountingFileTranscriber: Transcriber {
  private let count = Mutex(0)
  var tracks: Int { count.withLock { $0 } }

  func transcribe(
    track: URL, language: Locale, vocabulary: [String],
    progress: @escaping @Sendable (Double) -> Void
  ) async throws -> [Segment] {
    count.withLock { $0 += 1 }
    return try await AppleSpeechTranscriber().transcribe(
      track: track, language: language, vocabulary: vocabulary, progress: progress)
  }
}

@Suite(
  "Transcrição ao vivo com o motor da Apple (opcional)",
  .enabled(if: RealLive.audio != nil, "defina TIMBRO_LIVE_AUDIO"), .serialized,
  .timeLimit(.minutes(10)))
struct RealLiveTranscriptionTests {
  /// Uma faixa gravada como no app: o gravador recebe pedaços de 100 ms, escreve o CAF e entrega o
  /// mesmo ao vivo. `pause` e `drop` são segundos do áudio de origem.
  private func record(
    _ samples: [Float], into folder: URL, name: String = "microfone.caf",
    engine: any StreamingTranscriber, pause: ClosedRange<Double>? = nil,
    drop: ClosedRange<Double>? = nil
  ) async throws -> (url: URL, outcome: LiveTranscriber.Outcome) {
    var limits = LiveTranscriptionLimits()
    // A entrega é muito mais rápida que o tempo real: a fila precisa caber tudo.
    limits.queueBlocks = 1_000_000
    limits.finishTimeout = .seconds(300)
    let live = await LiveTranscriber(
      engine: engine, language: RealLive.language, vocabulary: [], limits: limits)
    let url = folder.appending(path: name)
    let recorder = try TrackRecorder(url: url, origin: 0, onAudio: { live.receive($0) })
    let chunk = 1_600
    var paused = false
    for index in stride(from: 0, to: samples.count, by: chunk) {
      let time = Double(index) / 16_000
      if let pause {
        if !paused, time >= pause.lowerBound, time < pause.upperBound {
          recorder.pause(atHost: time)
          paused = true
        } else if paused, time >= pause.upperBound {
          recorder.resume(atHost: time)
          paused = false
        }
      }
      if let drop, drop.contains(time) { continue }
      recorder.deliver(
        AudioChunk(
          hostTime: time, sampleRate: 16_000,
          samples: Array(samples[index..<min(index + chunk, samples.count)])))
    }
    recorder.close(atHost: Double(samples.count) / 16_000)
    _ = recorder.finish()
    return (url, await live.finish())
  }

  private func folder() throws -> URL {
    let folder = FileManager.default.temporaryDirectory.appending(
      path: "timbro-ao-vivo-\(UUID().uuidString)", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    return folder
  }

  private func byFile(_ url: URL) async throws -> [Segment] {
    try await AppleSpeechTranscriber().transcribe(
      track: url, language: RealLive.language, vocabulary: [])
  }

  /// O caminho por arquivo duas vezes: a primeira leitura é a comparada, a segunda mede o ruído.
  private func byFileTwice(_ url: URL) async throws -> (file: [Segment], noise: Noise) {
    let first = try await byFile(url)
    let second = try await byFile(url)
    return (
      first,
      Noise(
        edits: RealLive.wordEdits(first, second),
        skew: TimedWord.worstSkew(TimedWord.all(first), TimedWord.all(second)).skew)
    )
  }

  private struct Noise {
    var edits: Int
    var skew: Double
  }

  private func segments(_ outcome: LiveTranscriber.Outcome) throws -> [Segment] {
    guard case .complete(let segments) = outcome else {
      Issue.record("o ao vivo não completou: \(outcome)")
      throw TranscriptionError.failed("ao vivo incompleto")
    }
    return segments
  }

  @Test("WER e tempos ao vivo iguais aos do caminho por arquivo, nas faixas sintéticas")
  func qualityMatchesTheFile() async throws {
    var lines = [
      "faixa | WER ao vivo | WER por arquivo | palavras diferentes | maior desvio de tempo | palavras comparadas | arquivo contra arquivo: palavras, desvio"
    ]
    for track in RealLive.tracks {
      let folder = try folder()
      defer { try? FileManager.default.removeItem(at: folder) }
      let samples = try RealLive.samples(track.name)
      let (url, outcome) = try await record(samples, into: folder, engine: RecordingAppleEngine())
      let live = try segments(outcome)
      let (file, noise) = try await byFileTwice(url)
      let reference = try RealLive.reference(track.reference)
      let liveRate = RealLive.wer(reference, live)
      let fileRate = RealLive.wer(reference, file)
      let skew = TimedWord.worstSkew(TimedWord.all(live), TimedWord.all(file))
      let edits = RealLive.wordEdits(file, live)
      lines.append(
        "\(track.name) | \(RealLive.percent(liveRate)) | \(RealLive.percent(fileRate)) | \(edits) | \(String(format: "%.0f ms", skew.skew * 1_000)) | \(skew.matched) | \(noise.edits), \(String(format: "%.0f ms", noise.skew * 1_000))"
      )
      let referenceWords = Double(RealParakeetSupport.words(reference).count)
      #expect(
        abs(liveRate - fileRate) <= max(0.01, Double(noise.edits) / referenceWords),
        "\(track.name)")
      #expect(skew.skew <= max(0.1, noise.skew), "\(track.name)")
      #expect(skew.matched > 0)
    }
    try RealLive.report("qualidade.txt", lines)
  }

  @Test("com pausa e queda no meio, o ao vivo bate com o arquivo")
  func pauseAndDropMatchTheFile() async throws {
    let folder = try folder()
    defer { try? FileManager.default.removeItem(at: folder) }
    let samples = Array(try RealLive.samples("longa").prefix(16_000 * 200))
    let (url, outcome) = try await record(
      samples, into: folder, engine: RecordingAppleEngine(), pause: 60...90, drop: 120...135)
    let live = try segments(outcome)
    let (file, noise) = try await byFileTwice(url)
    let skew = TimedWord.worstSkew(TimedWord.all(live), TimedWord.all(file))
    let edits = RealLive.wordEdits(file, live)

    try RealLive.report(
      "pausa-e-queda.txt",
      [
        "200 s da faixa longa, pausa de 60 a 90 s, queda da fonte de 120 a 135 s",
        "duração gravada: \(String(format: "%.1f", TrackFileProbe.duration(of: url))) s",
        "palavras diferentes do caminho por arquivo: \(edits)",
        "maior desvio de tempo: \(String(format: "%.0f", skew.skew * 1_000)) ms em \(skew.matched) palavras",
        "arquivo contra arquivo na mesma rodada: \(noise.edits) palavras, \(String(format: "%.0f", noise.skew * 1_000)) ms",
      ])
    #expect(abs(TrackFileProbe.duration(of: url) - 170) < 0.5)
    #expect(edits <= noise.edits)
    #expect(skew.skew <= max(0.1, noise.skew))
  }

  @Test("sem nenhum áudio, o ao vivo termina em vez de prender a parada", .timeLimit(.minutes(1)))
  func emptyAudioEnds() async throws {
    let folder = try folder()
    defer { try? FileManager.default.removeItem(at: folder) }
    let (_, outcome) = try await record([], into: folder, engine: AppleSpeechTranscriber())
    #expect(outcome == .complete([]))
  }

  @Test("recuperar em qualquer marca não repete nem perde palavra na emenda")
  func recoverySeams() async throws {
    let folder = try folder()
    defer { try? FileManager.default.removeItem(at: folder) }
    let engine = RecordingAppleEngine()
    let (url, outcome) = try await record(
      try RealLive.samples("longa"), into: folder, engine: engine)
    _ = try segments(outcome)
    let full = try await byFile(url)
    let fullWords = TimedWord.all(full).map(\.key)
    let reference = try RealLive.reference("longa")
    let fullRate = RealLive.wer(reference, full)
    let duration = TrackFileProbe.duration(of: url)
    // Uma queda depois de cada segundo salvamento, mais uma com quase nada a transcrever.
    var saves = engine.all.enumerated().filter { $0.offset % 2 == 0 }.map(\.element)
    saves.append(.init(segments: full, covered: duration - 0.3))
    var lines = [
      "faixa longa (\(Int(duration)) s), caminho por arquivo: WER \(RealLive.percent(fullRate)), \(saves.count) marcas",
      "a parte salva é o começo do arquivo, palavra por palavra, em todas as marcas: {prefix}",
      "recuo antes da marca | emendas limpas, com palavra repetida, perdida, com outras palavras | palavras diferentes no resto (total, pior marca) | WER pior",
    ]
    var isPrefix = true
    var contexts: [String] = []
    for lead in [0.0, 1.0, 2.0] {
      var total = 0
      var worst = 0
      var worstRate = 0.0
      var counts = (clean: 0, repeated: 0, lost: 0, differs: 0)
      for save in saves {
        let tail = folder.appending(path: "restante.caf")
        let start = max(0, save.covered - lead)
        try await TrackTail.write(of: url, from: start, to: tail)
        let joined = TrackTail.join(
          saved: save.segments, covered: save.covered, tail: try await byFile(tail), offset: start)
        try FileManager.default.removeItem(at: tail)
        let savedWords = TimedWord.all(save.segments).map(\.key)
        let joinedWords = TimedWord.all(joined).map(\.key)
        isPrefix = isPrefix && Array(fullWords.prefix(savedWords.count)) == savedWords
        let seam = Seam.of(saved: savedWords.count, full: fullWords, joined: joinedWords)
        switch seam {
        case .clean: counts.clean += 1
        case .repeated: counts.repeated += 1
        case .lost: counts.lost += 1
        case .differs: counts.differs += 1
        }
        if seam != .clean {
          let from = savedWords.count
          contexts.append(
            "recuo \(Int(lead)) s, marca \(String(format: "%.1f", save.covered)) s, \(seam): salvas «\(savedWords.suffix(5).joined(separator: " "))» | resto «\(joinedWords.dropFirst(from).prefix(7).joined(separator: " "))» | arquivo «\(fullWords.dropFirst(from).prefix(7).joined(separator: " "))»"
          )
        }
        let edits = RealLive.wordEdits(full, joined)
        total += edits
        worst = max(worst, edits)
        let rate = RealLive.wer(reference, joined)
        worstRate = max(worstRate, rate)
        if lead == LiveTranscriptionLimits().tailLead {
          #expect(rate - fullRate <= 0.01, "marca \(save.covered)")
          if case .repeated = seam { Issue.record("repetiu palavra na marca \(save.covered)") }
          if case .lost = seam { Issue.record("perdeu palavra na marca \(save.covered)") }
        }
      }
      lines.append(
        "\(Int(lead)) s | \(counts.clean), \(counts.repeated), \(counts.lost), \(counts.differs) | \(total), \(worst) | \(RealLive.percent(worstRate))"
      )
    }
    lines[1] = lines[1].replacingOccurrences(of: "{prefix}", with: isPrefix ? "sim" : "não")
    try RealLive.report("emendas.txt", lines)
    try RealLive.report("emendas-contexto.txt", contexts)
  }

  @Test("duas faixas ao mesmo tempo, como numa reunião, não pioram o texto no total")
  func twoTracksAtOnce() async throws {
    let folder = try folder()
    defer { try? FileManager.default.removeItem(at: folder) }
    async let first = record(
      try RealLive.samples("longa"), into: folder, name: "microfone.caf",
      engine: RecordingAppleEngine())
    async let second = record(
      try RealLive.samples("3vozes"), into: folder, name: "remota.caf",
      engine: RecordingAppleEngine())
    let results = try await [("longa", first), ("3vozes", second)]
    var lines = [
      "faixa | WER ao vivo, as duas juntas | WER por arquivo, sozinha | palavras diferentes"
    ]
    var liveErrors = 0
    var fileErrors = 0
    var words = 0
    for (name, result) in results {
      let live = try segments(result.outcome)
      let file = try await byFile(result.url)
      let reference = try RealLive.reference(name)
      let liveScore = RealParakeetSupport.wer(reference: reference, hypothesis: RealLive.text(live))
      let fileScore = RealParakeetSupport.wer(reference: reference, hypothesis: RealLive.text(file))
      liveErrors += liveScore.errors
      fileErrors += fileScore.errors
      words += liveScore.referenceWords
      lines.append(
        "\(name) | \(RealLive.percent(liveScore.rate)) | \(RealLive.percent(fileScore.rate)) | \(RealLive.wordEdits(file, live))"
      )
    }
    let liveRate = Double(liveErrors) / Double(words)
    let fileRate = Double(fileErrors) / Double(words)
    lines.append(
      "as duas somadas | \(RealLive.percent(liveRate)) | \(RealLive.percent(fileRate)) |")
    #expect(liveRate - fileRate <= 0.01)
    try RealLive.report("duas-faixas.txt", lines)
  }

  /// Grava 30 min falsos, em duas faixas, alimentando 40 vezes mais rápido que o tempo real, para
  /// e mede quanto leva até o documento salvo.
  @MainActor
  private func sessionWait(minutes: Int, live: Bool) async throws -> Wait {
    let root = FileManager.default.temporaryDirectory.appending(
      path: "timbro-espera-\(UUID().uuidString)", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(
      at: root.appending(path: "Documentos"), withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let seconds = minutes * 60
    let audio = try RealLive.samples("hora")
    let microphone = SyntheticSource(Array(audio[0..<16_000 * seconds]))
    let meeting = SyntheticSource(Array(audio[(audio.count - 16_000 * seconds)...]))
    let clock = ManualClock()
    let file = CountingFileTranscriber()
    let diarizer = RealLive.diarizationModels.map {
      FluidAudioDiarizer(models: DiarizationModels(directory: $0))
    }
    // A entrega é 40 vezes mais rápida que o tempo real: a fila precisa caber um engasgo do motor.
    var limits = LiveTranscriptionLimits()
    limits.queueBlocks = 1_000_000
    let session = Session(
      configuration: SessionConfiguration(
        clock: clock, permissions: FakePermissions(status: .granted),
        makeMicrophone: { _ in microphone }, makeMeetingAudio: { _, _ in meeting },
        stallCheck: StallCheck(pollInterval: .seconds(3_600)),
        diskCheck: DiskCheck(freeBytes: { 50_000_000_000 }),
        transcriber: file, liveTranscriber: AppleSpeechTranscriber(), transcribesLive: { live },
        liveLimits: limits, diarizer: diarizer, storageRoot: root.appending(path: "Sessoes"),
        destination: { root.appending(path: "Documentos/Reuniões") }, timeZone: sessionTimeZone))
    await session.start(sourceApp: firefox)
    for _ in 0..<seconds {
      clock.advance(1)
      try await Task.sleep(for: .milliseconds(25))
    }
    // Deixa o motor alcançar o que já recebeu, como numa reunião em tempo real.
    try await Task.sleep(for: .seconds(3))
    var steps: [(name: String, at: ContinuousClock.Instant)] = []
    session.onStateChange = { state in
      let name = if case .processing(let step, _) = state { "\(step)" } else { state.kind }
      if steps.last?.name != name { steps.append((name, ContinuousClock.now)) }
    }
    let began = ContinuousClock.now
    await session.stop()
    let ended = ContinuousClock.now
    #expect(session.state.kind == "saved")
    var spent: [String: Double] = [:]
    for (index, step) in steps.enumerated() {
      let next = index + 1 < steps.count ? steps[index + 1].at : ended
      spent[step.name, default: 0] += Self.seconds(step.at.duration(to: next))
    }
    return Wait(
      total: Self.seconds(began.duration(to: ended)), steps: spent, fileReads: file.tracks)
  }

  private struct Wait {
    var total: Double
    var steps: [String: Double]
    var fileReads: Int

    var description: String {
      let parts = steps.filter { $0.key != "saved" && $0.value >= 0.05 }.sorted {
        $0.value > $1.value
      }
      .map { String(format: "%@ %.1f s", $0.key, $0.value) }
      return String(format: "%.1f s", total) + " (\(parts.joined(separator: ", ")))"
    }
  }

  private static func seconds(_ duration: Duration) -> Double {
    Double(duration.components.seconds) + Double(duration.components.attoseconds) / 1e18
  }

  @Test("numa gravação de 30 min, do parar ao documento leva segundos")
  func waitAfterStopping() async throws {
    let live = try await sessionWait(minutes: 30, live: true)
    let before = try await sessionWait(minutes: 30, live: false)
    try RealLive.report(
      "espera.txt",
      [
        "30 min em duas faixas (da faixa sintética de 1 h), entrega 40 vezes mais rápida que o tempo real",
        "separação de vozes: \(RealLive.diarizationModels == nil ? "sem o modelo (não medida)" : "com o modelo real")",
        "ao vivo (padrão): \(live.description) do parar ao documento; faixas lidas do disco: \(live.fileReads)",
        "só ao parar (antes): \(before.description); faixas lidas do disco: \(before.fileReads)",
      ])
    #expect(live.fileReads == 0)
    #expect(before.fileReads == 2)
    // Ao vivo, a transcrição não espera nada além do fim da última janela; o que sobra é a separação
    // de vozes, que continua depois de parar.
    #expect(live.steps["transcribing", default: 0] < 5)
    #expect(live.total < 60)
    #expect(live.total < before.total * 0.7)
  }
}
