import AVFoundation
import Foundation
import Testing

@testable import TimbroKit

/// Teste **opcional**, com os modelos reais do Parakeet (o v3 de quem o baixou antes, o Ultra e o CTC
/// do reforço de termos, ticket 31) pelo caminho do app. O `make test` não o roda: ele precisa dos
/// pesos no disco e das faixas sintéticas, que não vão para o git. Ligue por variáveis de ambiente:
///
///     TIMBRO_PARAKEET_MODELS=<pasta com parakeet-tdt-0.6b-v3/, parakeet-ultra/ e parakeet-ctc-110m-coreml/>
///     TIMBRO_PARAKEET_AUDIO=<pasta com 1voz.caf … 3vozes-ruido.caf, longa.caf, hora.caf e os .txt>
///     TIMBRO_PARAKEET_TERMS=<pasta das faixas do docs/evidencias/31/gerar-termos.py>   (opcional)
///     TIMBRO_PARAKEET_OUT=<pasta onde gravar os textos e as tabelas>                  (opcional)
///
/// O que o spike já guardou serve: `~/Library/Application Support/FluidAudio/Models` e
/// `~/TimbroProvas/A2/sintetico/`. Os pesos são lidos por atalhos numa pasta temporária: nada é
/// baixado, escrito nem apagado na pasta deles. Nunca rede: sem os pesos, o teste falha.
private enum RealParakeet {
  static let environment = ProcessInfo.processInfo.environment

  static func folder(_ key: String) -> URL? {
    environment[key].map { URL(filePath: $0, directoryHint: .isDirectory) }
  }
  static var models: URL? { folder("TIMBRO_PARAKEET_MODELS") }
  static var audio: URL? { folder("TIMBRO_PARAKEET_AUDIO") }
  static var terms: URL? { folder("TIMBRO_PARAKEET_TERMS") }
  static var output: URL? { folder("TIMBRO_PARAKEET_OUT") }
  static var isConfigured: Bool { models != nil && audio != nil }
  static let language = Locale(identifier: "pt-BR")

  /// WER por faixa: o do v3 é o do spike (docs/provas/RESULTADOS-A2.md), e o do Ultra, o medido no
  /// ticket 31 (docs/evidencias/31), com a mesma referência e o mesmo normalizador. A tolerância é
  /// de dois pontos: nas faixas curtas, 1 palavra são 0,6 ponto.
  static let expectedWER: [(track: String, reference: String, v3: Double, ultra: Double)] = [
    ("1voz", "1voz", 0.047, 0.024),
    ("1voz-ruido", "1voz", 0.024, 0.041),
    ("3vozes", "3vozes", 0.047, 0.071),
    ("3vozes-ruido", "3vozes", 0.077, 0.071),
  ]
  static let tolerance = 0.02

  /// Uma pasta `Modelos` temporária com atalhos só para os pesos de `version`: o v3 sozinho, como
  /// em quem o baixou antes, ou o Ultra com o CTC, como depois do download.
  static func installed(_ version: ParakeetVersion) throws -> ParakeetModels {
    let source = try #require(models)
    let target = FileManager.default.temporaryDirectory.appending(
      path: "timbro-parakeet-real-\(UUID().uuidString)/Modelos", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
    let result = ParakeetModels(directory: target)
    let parts: [ParakeetModels.Part] = version == .v3 ? [.v3] : [.ultra, .vocabulary]
    for part in parts {
      let name = result.folder(of: part).lastPathComponent
      try FileManager.default.createSymbolicLink(
        at: target.appending(path: name), withDestinationURL: source.appending(path: name))
    }
    try #require(result.currentVersion == version, "os pesos não estão em TIMBRO_PARAKEET_MODELS")
    return result
  }

  static func reference(_ name: String) throws -> String {
    try String(contentsOf: try #require(audio).appending(path: "\(name).txt"), encoding: .utf8)
  }

  static func track(_ name: String) throws -> URL {
    try #require(audio).appending(path: "\(name).caf")
  }

  static func text(_ segments: [Segment]) -> String {
    segments.map(\.text).joined(separator: " ")
  }

  static func parakeet(_ url: URL, models: ParakeetModels, terms: [String] = []) async throws
    -> [Segment]
  {
    try await ParakeetTranscriber(models: models).transcribe(
      track: url, language: language, vocabulary: terms, progress: { _ in })
  }

  static func write(_ text: String, to name: String) throws {
    guard let output else { return }
    try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
    try (text + "\n").write(to: output.appending(path: name), atomically: true, encoding: .utf8)
  }

  static func percent(_ rate: Double) -> String { String(format: "%.1f %%", rate * 100) }

  static func loadAverage() -> String {
    var loads = [Double](repeating: 0, count: 3)
    guard getloadavg(&loads, 3) == 3 else { return "?" }
    return String(format: "%.1f", loads[0])
  }
}

@Suite(
  "Parakeet com os modelos reais (opcional)",
  .enabled(
    if: RealParakeet.isConfigured,
    "defina TIMBRO_PARAKEET_MODELS e TIMBRO_PARAKEET_AUDIO"),
  .serialized)
struct RealParakeetTests {
  @Test(
    "o WER do app, nas quatro faixas sintéticas, fica perto do medido",
    arguments: [ParakeetVersion.v3, .ultra])
  func werIsCloseToTheMeasure(version: ParakeetVersion) async throws {
    let models = try RealParakeet.installed(version)
    var report: [String] = []
    for entry in RealParakeet.expectedWER {
      let hypothesis = RealParakeet.text(
        try await RealParakeet.parakeet(try RealParakeet.track(entry.track), models: models))
      let result = RealParakeetSupport.wer(
        reference: try RealParakeet.reference(entry.reference), hypothesis: hypothesis)
      let expected = version == .v3 ? entry.v3 : entry.ultra
      report.append(
        "\(entry.track): WER \(RealParakeet.percent(result.rate)) "
          + "(S \(result.substitutions), D \(result.deletions), I \(result.insertions), "
          + "N \(result.referenceWords)); esperado \(RealParakeet.percent(expected))")
      try RealParakeet.write(hypothesis, to: "\(entry.track).parakeet-\(version.rawValue).txt")
      print("Parakeet \(version.rawValue) no app · \(report.last ?? "")")
      #expect(result.rate <= expected + RealParakeet.tolerance, "\(report.last ?? "")")
    }
    try RealParakeet.write(report.joined(separator: "\n"), to: "wer-\(version.rawValue).txt")
  }

  @Test("os trechos vêm em ordem, dentro da faixa, e as palavras juntas dão o texto")
  func segmentsAreWellFormed() async throws {
    let segments = try await RealParakeet.parakeet(
      try RealParakeet.track("3vozes"), models: try RealParakeet.installed(.ultra),
      terms: VocabularyProbe.scriptTerms)
    #expect(!segments.isEmpty)
    #expect(zip(segments, segments.dropFirst()).allSatisfy { $0.end <= $1.start + 0.001 })
    for segment in segments {
      #expect(segment.end >= segment.start && segment.start >= 0)
      #expect(!segment.words.isEmpty)
      #expect(
        segment.words.map(\.text).joined().trimmingCharacters(in: .whitespaces) == segment.text)
      #expect(segment.words.allSatisfy { $0.end >= $0.start })
    }
    // Uma faixa de ~1 min de fala sintética vira vários trechos, não um bloco só.
    #expect(segments.count >= 5)
  }

  @Test("o texto do Parakeet passa pela montagem do documento com as três vozes")
  func buildsADocument() async throws {
    let segments = try await RealParakeet.parakeet(
      try RealParakeet.track("3vozes"), models: try RealParakeet.installed(.ultra))
    let document = DocumentBuilder.build(
      sessionID: UUID(), title: "Parakeet", startedAt: Date(timeIntervalSince1970: 0),
      duration: segments.last?.end ?? 0, sourceLabel: "Reunião", microphone: [], remote: segments,
      microphoneGaps: [], remoteGaps: [], userName: nil)
    #expect(!document.utterances.isEmpty)
    #expect(
      zip(document.utterances, document.utterances.dropFirst()).allSatisfy { $0.start <= $1.start })
  }

  @Test("sem o modelo na pasta, falha como modelo ausente e não baixa nada")
  func missingModelFails() async throws {
    let empty = FileManager.default.temporaryDirectory.appending(
      path: "timbro-sem-parakeet-\(UUID().uuidString)", directoryHint: .isDirectory)
    let audio = try RealParakeet.track("1voz")
    await #expect(throws: TranscriptionError.self) {
      _ = try await RealParakeet.parakeet(audio, models: ParakeetModels(directory: empty))
    }
    #expect(!FileManager.default.fileExists(atPath: empty.path))
  }

  @Test(
    "pelo caminho do app, os termos preferidos acertam mais sem piorar o WER em mais de 0,5 ponto",
    .enabled(if: RealParakeet.terms != nil, "defina TIMBRO_PARAKEET_TERMS"))
  func termsPassTheRule() async throws {
    let models = try RealParakeet.installed(.ultra)
    let named = try #require(RealParakeet.terms)
    let namedReference = try String(
      contentsOf: named.appending(path: "termos.txt"), encoding: .utf8)
    typealias Probe = VocabularyProbe
    let script = try RealParakeet.expectedWER.map {
      (url: try RealParakeet.track($0.track), reference: try RealParakeet.reference($0.reference))
    }
    let names = ["termos-a", "termos-a-ruido", "termos-b", "termos-b-ruido"].map {
      (url: named.appending(path: "\($0).caf"), reference: namedReference)
    }
    let corpora = [
      (
        tracks: script, scored: Probe.scriptTerms, right: Probe.scriptList,
        wrong: Probe.nameList, big: Probe.bigScriptList
      ),
      (
        tracks: names,
        scored: Probe.nameTerms.flatMap { $0.split(separator: " ").map(String.init) },
        right: Probe.nameList, wrong: Probe.scriptList, big: Probe.bigNameList
      ),
    ]
    var without = Probe.Tally()
    var totals: [String: Probe.Tally] = [:]
    var seconds: [String: Double] = [:]
    for corpus in corpora {
      for track in corpus.tracks {
        let plain = RealParakeet.text(try await RealParakeet.parakeet(track.url, models: models))
        without.add(
          reference: track.reference, hypothesis: plain, scored: corpus.scored,
          list: corpus.right.words)
        for (group, list) in [
          ("certa", corpus.right), ("errada", corpus.wrong), ("grande", corpus.big),
        ] {
          let start = ContinuousClock.now
          let boosted = RealParakeet.text(
            try await RealParakeet.parakeet(track.url, models: models, terms: list.terms))
          seconds[group, default: 0] += start.duration(to: .now).seconds
          totals[group, default: .init()].add(
            reference: track.reference, hypothesis: boosted, scored: corpus.scored, list: list.words
          )
        }
      }
    }
    var report = [
      "| lista | WER geral | termos | falsos positivos |", "|---|---|---|---|",
      "| sem reforço | \(RealParakeet.percent(without.wer)) | \(without.hits)/\(without.spoken) | 0 |",
    ]
    for group in ["certa", "errada", "grande"] {
      let total = try #require(totals[group])
      report.append(
        "| \(group) | \(RealParakeet.percent(total.wer)) "
          + "| \(group == "errada" ? "—" : "\(total.hits)/\(total.spoken)") | \(total.excess) |")
      #expect(total.wer <= without.wer + 0.005, "lista \(group): o WER piorou mais que 0,5 ponto")
    }
    for line in report { print("Termos no app · \(line)") }
    try RealParakeet.write(report.joined(separator: "\n"), to: "termos-no-app.md")
    #expect(try #require(totals["certa"]).hits > without.hits)
    #expect(try #require(totals["grande"]).hits > without.hits)
  }

  @Test(
    "medida: Apple, v3, Ultra e Ultra com termos, por arquivo, um logo depois do outro",
    .enabled(if: RealParakeet.output != nil, "defina TIMBRO_PARAKEET_OUT"))
  func measuresEveryEngine() async throws {
    let v3 = try RealParakeet.installed(.v3)
    let ultra = try RealParakeet.installed(.ultra)
    let language = RealParakeet.language
    let engines: [(name: String, run: @Sendable (URL) async throws -> [Segment])] = [
      (
        "Apple",
        {
          try await AppleSpeechTranscriber().transcribe(
            track: $0, language: language, vocabulary: [], progress: { _ in })
        }
      ),
      ("v3", { try await RealParakeet.parakeet($0, models: v3) }),
      ("Ultra", { try await RealParakeet.parakeet($0, models: ultra) }),
      (
        "Ultra com termos",
        { try await RealParakeet.parakeet($0, models: ultra, terms: VocabularyProbe.scriptTerms) }
      ),
    ]
    // A primeira vez de cada motor compila e aquece: fica fora da conta.
    for engine in engines { _ = try await engine.run(try RealParakeet.track("1voz")) }

    var report = [
      "| faixa | duração | motor | WER | tempo | carga antes |", "|---|---|---|---|---|---|",
    ]
    var totals: [String: (errors: Int, words: Int, seconds: Double)] = [:]
    let tracks = [
      ("1voz", "1voz"), ("1voz-ruido", "1voz"), ("3vozes", "3vozes"), ("3vozes-ruido", "3vozes"),
      ("longa", "longa"), ("hora", "hora"),
    ]
    for (index, entry) in tracks.enumerated() {
      let url = try RealParakeet.track(entry.0)
      let duration = try AVAudioDuration.seconds(of: url)
      let reference = try RealParakeet.reference(entry.1)
      // A ordem se inverte a cada faixa, para a carga da máquina não pesar sempre no mesmo.
      for engine in index.isMultiple(of: 2) ? engines : engines.reversed() {
        let load = RealParakeet.loadAverage()
        let start = ContinuousClock.now
        let hypothesis = RealParakeet.text(try await engine.run(url))
        let seconds = start.duration(to: .now).seconds
        let result = RealParakeetSupport.wer(reference: reference, hypothesis: hypothesis)
        let before = totals[engine.name] ?? (0, 0, 0)
        totals[engine.name] = (
          before.errors + result.errors, before.words + result.referenceWords,
          before.seconds + seconds
        )
        report.append(
          "| \(entry.0) | \(Int(duration)) s | \(engine.name) "
            + "| \(RealParakeet.percent(result.rate)) | \(String(format: "%.1f s", seconds)) "
            + "| \(load) |")
        print("Medida · \(report.last ?? "")")
        try RealParakeet.write(hypothesis, to: "\(entry.0).\(engine.name).txt")
      }
      try RealParakeet.write(report.joined(separator: "\n"), to: "motores.md")
    }
    report += ["", "| motor | WER das seis faixas | tempo somado |", "|---|---|---|"]
    for engine in engines {
      let total = try #require(totals[engine.name])
      report.append(
        "| \(engine.name) | \(RealParakeet.percent(Double(total.errors) / Double(total.words))) "
          + "| \(String(format: "%.1f s", total.seconds)) |")
    }
    for line in report.suffix(engines.count + 2) { print("Medida · \(line)") }
    try RealParakeet.write(report.joined(separator: "\n"), to: "motores.md")
  }
}

/// A duração de uma faixa, para a tabela.
private enum AVAudioDuration {
  static func seconds(of url: URL) throws -> Double {
    let file = try AVAudioFile(forReading: url)
    return Double(file.length) / file.processingFormat.sampleRate
  }
}

/// O normalizador e a distância de edição do spike (`spikes/engines/Sources/EnginesCore`), copiados
/// para que o WER do app se compare com o do spike sem depender do pacote descartável.
enum RealParakeetSupport {
  struct Result {
    var substitutions: Int
    var deletions: Int
    var insertions: Int
    var referenceWords: Int
    var errors: Int { substitutions + deletions + insertions }
    var rate: Double {
      referenceWords == 0 ? (insertions == 0 ? 0 : 1) : Double(errors) / Double(referenceWords)
    }
  }

  static func wer(reference: String, hypothesis: String) -> Result {
    compute(reference: words(reference), hypothesis: words(hypothesis))
  }

  private static let units = [
    "zero", "um", "dois", "três", "quatro", "cinco", "seis", "sete", "oito", "nove", "dez", "onze",
    "doze", "treze", "catorze", "quinze", "dezesseis", "dezessete", "dezoito", "dezenove",
  ]
  private static let tens = [
    "", "", "vinte", "trinta", "quarenta", "cinquenta", "sessenta", "setenta", "oitenta", "noventa",
  ]

  /// Minúsculas, sem pontuação, números pequenos por extenso. Os acentos ficam.
  static func words(_ text: String) -> [String] {
    var out: [String] = []
    var current = ""
    func flush() {
      guard !current.isEmpty else { return }
      out.append(contentsOf: expand(current))
      current = ""
    }
    for scalar in text.lowercased().unicodeScalars {
      if CharacterSet.letters.contains(scalar) || CharacterSet.decimalDigits.contains(scalar)
        || CharacterSet.nonBaseCharacters.contains(scalar)
      {
        current.unicodeScalars.append(scalar)
      } else {
        flush()
      }
    }
    flush()
    return out
  }

  private static func expand(_ token: String) -> [String] {
    guard let number = Int(token), number >= 0, number < 100 else {
      return [token.precomposedStringWithCanonicalMapping]
    }
    if number < 20 { return [units[number]] }
    let ten = tens[number / 10]
    let unit = number % 10
    return unit == 0 ? [ten] : [ten, "e", units[unit]]
  }

  private static func compute(reference: [String], hypothesis: [String]) -> Result {
    let n = reference.count
    let m = hypothesis.count
    if n == 0 { return Result(substitutions: 0, deletions: 0, insertions: m, referenceWords: 0) }
    if m == 0 { return Result(substitutions: 0, deletions: n, insertions: 0, referenceWords: n) }
    var cost = [[Int]](repeating: [Int](repeating: 0, count: m + 1), count: n + 1)
    for i in 0...n { cost[i][0] = i }
    for j in 0...m { cost[0][j] = j }
    for i in 1...n {
      for j in 1...m {
        let same = reference[i - 1] == hypothesis[j - 1] ? 0 : 1
        cost[i][j] = min(cost[i - 1][j - 1] + same, cost[i - 1][j] + 1, cost[i][j - 1] + 1)
      }
    }
    var i = n
    var j = m
    var substitutions = 0
    var deletions = 0
    var insertions = 0
    while i > 0 || j > 0 {
      if i > 0, j > 0,
        cost[i][j] == cost[i - 1][j - 1] + (reference[i - 1] == hypothesis[j - 1] ? 0 : 1)
      {
        if reference[i - 1] != hypothesis[j - 1] { substitutions += 1 }
        i -= 1
        j -= 1
      } else if i > 0, cost[i][j] == cost[i - 1][j] + 1 {
        deletions += 1
        i -= 1
      } else {
        insertions += 1
        j -= 1
      }
    }
    return Result(
      substitutions: substitutions, deletions: deletions, insertions: insertions, referenceWords: n)
  }
}
