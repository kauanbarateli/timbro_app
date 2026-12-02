import Foundation
import Testing

@testable import TimbroKit

/// Teste **opcional**, com o modelo real do Parakeet v3. O `make test` não o roda: ele precisa dos
/// 469 MB de pesos no disco e das faixas sintéticas da prova A2, que não vão para o git. Ligue por
/// variáveis de ambiente:
///
///     TIMBRO_PARAKEET_MODELS=<pasta que contém parakeet-tdt-0.6b-v3/>
///     TIMBRO_PARAKEET_AUDIO=<pasta com 1voz.caf, 1voz-ruido.caf, 3vozes.caf, 3vozes-ruido.caf e os .txt>
///     TIMBRO_PARAKEET_OUT=<pasta onde gravar o texto de cada faixa>   (opcional)
///
/// O que o spike já guardou serve: `~/Library/Application Support/FluidAudio/Models` e
/// `~/TimbroProvas/A2/sintetico/`. Nunca rede: sem os pesos, o teste falha em vez de baixá-los. O
/// texto de cada faixa vai para `<saída>/<faixa>.parakeet-app.txt`, no formato que o `score` do
/// `spikes/engines` lê, e o WER do app sai pelo mesmo normalizador do spike (`RealParakeetSupport`).
private enum RealParakeet {
  static let environment = ProcessInfo.processInfo.environment

  static var models: URL? {
    environment["TIMBRO_PARAKEET_MODELS"].map { URL(filePath: $0, directoryHint: .isDirectory) }
  }
  static var audio: URL? {
    environment["TIMBRO_PARAKEET_AUDIO"].map { URL(filePath: $0, directoryHint: .isDirectory) }
  }
  static var output: URL? {
    environment["TIMBRO_PARAKEET_OUT"].map { URL(filePath: $0, directoryHint: .isDirectory) }
  }
  static var isConfigured: Bool { models != nil && audio != nil }

  /// WER do spike (docs/provas/RESULTADOS-A2.md, Parakeet v3), com a mesma referência e o mesmo
  /// normalizador. A tolerância é de dois pontos: nas faixas curtas, 1 palavra são 0,6 ponto.
  static let spikeWER: [(track: String, reference: String, wer: Double)] = [
    ("1voz", "1voz", 0.047),
    ("1voz-ruido", "1voz", 0.024),
    ("3vozes", "3vozes", 0.047),
    ("3vozes-ruido", "3vozes", 0.077),
  ]
  static let tolerance = 0.02
}

@Suite(
  "Parakeet com o modelo real (opcional)",
  .enabled(
    if: RealParakeet.isConfigured,
    "defina TIMBRO_PARAKEET_MODELS e TIMBRO_PARAKEET_AUDIO"))
struct RealParakeetTests {
  private func transcribe(_ track: String) async throws -> [Segment] {
    let models = ParakeetModels(directory: try #require(RealParakeet.models))
    try #require(models.isInstalled, "os pesos não estão em TIMBRO_PARAKEET_MODELS")
    let audio = try #require(RealParakeet.audio).appending(path: "\(track).caf")
    return try await ParakeetTranscriber(models: models).transcribe(
      track: audio, language: Locale(identifier: "pt-BR"), vocabulary: [], progress: { _ in })
  }

  @Test("o WER do app, nas quatro faixas sintéticas, fica perto do que o spike mediu")
  func werIsCloseToTheSpike() async throws {
    var report: [String] = []
    for entry in RealParakeet.spikeWER {
      let segments = try await transcribe(entry.track)
      let hypothesis = segments.map(\.text).joined(separator: " ")
      let reference = try String(
        contentsOf: try #require(RealParakeet.audio).appending(path: "\(entry.reference).txt"),
        encoding: .utf8)
      let result = RealParakeetSupport.wer(reference: reference, hypothesis: hypothesis)
      report.append(
        "\(entry.track): WER \(String(format: "%.1f", result.rate * 100))% "
          + "(S \(result.substitutions), D \(result.deletions), I \(result.insertions), "
          + "N \(result.referenceWords)); spike \(String(format: "%.1f", entry.wer * 100))%")
      if let output = RealParakeet.output {
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        try hypothesis.write(
          to: output.appending(path: "\(entry.track).parakeet-app.txt"), atomically: true,
          encoding: .utf8)
      }
      print("Parakeet no app · \(report.last ?? "")")
      #expect(
        result.rate <= entry.wer + RealParakeet.tolerance,
        "\(entry.track): \(report.last ?? "")")
    }
    if let output = RealParakeet.output {
      try report.joined(separator: "\n").write(
        to: output.appending(path: "wer-no-app.txt"), atomically: true, encoding: .utf8)
    }
  }

  @Test("os trechos vêm em ordem, dentro da faixa, e as palavras juntas dão o texto")
  func segmentsAreWellFormed() async throws {
    let segments = try await transcribe("3vozes")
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
    let segments = try await transcribe("3vozes")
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
    let audio = try #require(RealParakeet.audio).appending(path: "1voz.caf")
    await #expect(throws: TranscriptionError.self) {
      _ = try await ParakeetTranscriber(models: ParakeetModels(directory: empty)).transcribe(
        track: audio, language: Locale(identifier: "pt-BR"), vocabulary: [], progress: { _ in })
    }
    #expect(!FileManager.default.fileExists(atPath: empty.path))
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
