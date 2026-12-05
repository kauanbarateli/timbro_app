import Foundation
import FoundationModels
import Testing

@testable import TimbroKit

/// A medição do ticket 42 com o modelo da Apple de verdade: local, sem custo e sem rede. Só roda
/// com `TIMBRO_LOCAL_CLEANUP_EVAL=<pasta de saída>`. `TIMBRO_LOCAL_CLEANUP_VARIANTS` filtra os
/// pedidos (nomes separados por vírgula) e `TIMBRO_LOCAL_CLEANUP_REPS` troca as 3 repetições.
@Suite(.serialized)
struct RealLocalCleanupTests {
  private static let environment = ProcessInfo.processInfo.environment
  private static let enabled = environment["TIMBRO_LOCAL_CLEANUP_EVAL"] != nil

  private static func folder() throws -> URL {
    let url = URL(filePath: environment["TIMBRO_LOCAL_CLEANUP_EVAL"] ?? "")
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
  }

  private static var repetitions: Int {
    environment["TIMBRO_LOCAL_CLEANUP_REPS"].flatMap(Int.init) ?? 3
  }

  struct Variant: Sendable {
    let name: String
    var examples: [CleanupExample] = []
    let run: @Sendable (String) async throws -> String
  }

  @Generable
  struct GuidedUtterance {
    @Guide(description: "A fala limpa, em português, com as mesmas palavras e sem as muletas")
    var fala: String
  }

  /// A referência sem modelo: tira as muletas separadas por pontuação e a palavra repetida.
  static func rules(_ text: String) -> String {
    let pieces = text.split(whereSeparator: \.isWhitespace).map(String.init)
    let tokens = CleanupText.tokens(text)
    guard tokens.count == pieces.count else { return text }
    let free = CleanupText.deletableFillers(in: tokens)
    let kept = pieces.indices.filter { index in
      if free[index] { return false }
      return
        !(index + 1 < tokens.count && tokens[index].word == tokens[index + 1].word
        && tokens[index].trailing.isEmpty)
    }
    return CleanupTidy.tidy(kept.map { pieces[$0] }.joined(separator: " "), of: text)
  }

  private static func withoutHesitations(_ text: String) -> String {
    let pieces = text.split(whereSeparator: \.isWhitespace).map(String.init)
    let kept = pieces.filter { piece in
      !CleanupText.words(piece).allSatisfy(CleanupText.isMustRemoveHesitation)
    }
    return CleanupTidy.tidy(kept.joined(separator: " "), of: text)
  }

  private static func apple(
    _ name: String, _ prompt: CleanupPrompt, permissive: Bool = true
  ) -> Variant {
    let model = AppleCleanupModel(prompt: prompt, permissive: permissive)
    return Variant(name: name, examples: prompt.examples) { try await model.clean($0) }
  }

  static func variants() -> [Variant] {
    let two = CleanupPrompt.defaultExamples
    let strict = CleanupPrompt.strictInstructions
    let loose = CleanupPrompt.looseInstructions
    let inline = CleanupPrompt(instructions: strict, examples: two, style: .inline)
    let inlineModel = AppleCleanupModel(prompt: inline)
    var all = [
      Variant(name: "A-regras") { rules($0) },
      apple("B-solto", CleanupPrompt(instructions: loose)),
      apple("C-solto-exemplos", CleanupPrompt(instructions: loose, examples: two, style: .inline)),
      apple("D-estrito", CleanupPrompt(instructions: strict)),
      apple("E-estrito-exemplos", inline),
      apple(
        "F-estrito-1turno", CleanupPrompt(instructions: strict, examples: [two[0]], style: .turns)),
      apple("G-estrito-2turnos", CleanupPrompt(instructions: strict, examples: two, style: .turns)),
      apple(
        "H-ingles-exemplos",
        CleanupPrompt(instructions: CleanupPrompt.englishInstructions, examples: two, style: .turns)
      ),
      apple("J-guardas-padrao", inline, permissive: false),
    ]
    all.append(
      Variant(name: "I-saida-guiada", examples: two) { text in
        let session = LanguageModelSession(
          model: SystemLanguageModel(guardrails: .permissiveContentTransformations),
          instructions: inline.composedInstructions)
        return try await session.respond(
          to: text, generating: GuidedUtterance.self,
          options: GenerationOptions(samplingMode: .greedy, maximumResponseTokens: 300)
        ).content.fala
      })
    all.append(
      Variant(name: "K-sem-hum-antes", examples: two) { text in
        try await inlineModel.clean(withoutHesitations(text))
      })
    if let filter = environment["TIMBRO_LOCAL_CLEANUP_VARIANTS"] {
      let names = Set(filter.split(separator: ",").map(String.init))
      all = all.filter { names.contains($0.name) }
    }
    return all.sorted { $0.name < $1.name }
  }

  struct Record: Codable, Sendable {
    let variant: String
    let id: String
    let set: String
    let repetition: Int
    let input: String
    let raw: String
    let final: String
    let issues: [String]
    let error: String?
    let milliseconds: Double
    let rawFailures: [String]
    let rawInvented: [String]
    let finalFailures: [String]
    let finalInvented: [String]
    let finalLeftover: [String]
    let rawExact: Bool
    let finalExact: Bool
  }

  private static func run(
    _ variant: Variant, _ sample: CleanupEvaluationSet.Case, repetition: Int
  ) async -> Record {
    let clock = ContinuousClock()
    let start = clock.now
    var raw = ""
    var failure: String?
    do {
      raw = try await variant.run(sample.fala)
    } catch {
      failure = String(describing: error)
    }
    let elapsed = start.duration(to: clock.now)
    let tidied = CleanupTidy.tidy(raw, of: sample.fala)
    let issues =
      failure == nil
      ? CleanupGuard(examples: variant.examples).issues(original: sample.fala, cleaned: tidied) : []
    let final = failure == nil && issues.isEmpty ? tidied : sample.fala
    let rawJudgement = CleanupJudgement.judge(raw, for: sample, examples: variant.examples)
    let judgement = CleanupJudgement.judge(final, for: sample, examples: variant.examples)
    return Record(
      variant: variant.name, id: sample.id, set: sample.conjunto, repetition: repetition,
      input: sample.fala, raw: raw, final: final, issues: issues.map(\.rawValue), error: failure,
      milliseconds: Double(elapsed.components.seconds) * 1000
        + Double(elapsed.components.attoseconds) / 1e15,
      rawFailures: rawJudgement.failures.map(\.rawValue), rawInvented: rawJudgement.inventedWords,
      finalFailures: judgement.failures.map(\.rawValue), finalInvented: judgement.inventedWords,
      finalLeftover: judgement.leftoverFillers, rawExact: rawJudgement.matchesExpected,
      finalExact: judgement.matchesExpected)
  }

  private static func median(_ values: [Double]) -> Double {
    let sorted = values.sorted()
    return sorted.isEmpty ? 0 : sorted[sorted.count / 2]
  }

  private static func percentile95(_ values: [Double]) -> Double {
    let sorted = values.sorted()
    return sorted.isEmpty ? 0 : sorted[min(sorted.count - 1, Int(Double(sorted.count) * 0.95))]
  }

  private static func table(_ records: [Record], set: String) -> String {
    var lines = [
      "### Conjunto \(set)", "",
      "| Pedido | Casos | Modelo: falhas | inventou (≥1) | iguais à esperada | Com a guarda: falhas | "
        + "inventou (≥1) | iguais à esperada | recusados | muleta que ficou | ms (mediana / p95) |",
      "|---|---|---|---|---|---|---|---|---|---|---|",
    ]
    for name in Set(records.map(\.variant)).sorted() {
      let all = records.filter { $0.variant == name && $0.set == set }
      let first = all.filter { $0.repetition == 0 }
      let times = all.map(\.milliseconds)
      lines.append(
        "| \(name) | \(first.count) | \(first.filter { !$0.rawFailures.isEmpty }.count) "
          + "| \(first.filter { !$0.rawInvented.isEmpty }.count) | \(first.filter(\.rawExact).count) "
          + "| \(first.filter { !$0.finalFailures.isEmpty }.count) "
          + "| \(first.filter { !$0.finalInvented.isEmpty }.count) "
          + "| \(first.filter(\.finalExact).count) | \(first.filter { !$0.issues.isEmpty }.count) "
          + "| \(first.filter { !$0.finalLeftover.isEmpty }.count) "
          + String(format: "| %.0f / %.0f |", median(times), percentile95(times)))
    }
    lines += ["", "Falhas por tipo, com a guarda (casos):", ""]
    lines.append(
      "| Pedido | " + CleanupFailureKind.allCases.map(\.rawValue).joined(separator: " | ") + " |")
    lines.append("|---|" + String(repeating: "---|", count: CleanupFailureKind.allCases.count))
    for name in Set(records.map(\.variant)).sorted() {
      let first = records.filter { $0.variant == name && $0.set == set && $0.repetition == 0 }
      let counts = CleanupFailureKind.allCases.map { kind in
        "\(first.filter { $0.finalFailures.contains(kind.rawValue) }.count)"
      }
      lines.append("| \(name) | " + counts.joined(separator: " | ") + " |")
    }
    lines += ["", "Falhas por tipo, só o modelo (casos):", ""]
    lines.append(
      "| Pedido | " + CleanupFailureKind.allCases.map(\.rawValue).joined(separator: " | ") + " |")
    lines.append("|---|" + String(repeating: "---|", count: CleanupFailureKind.allCases.count))
    for name in Set(records.map(\.variant)).sorted() {
      let first = records.filter { $0.variant == name && $0.set == set && $0.repetition == 0 }
      let counts = CleanupFailureKind.allCases.map { kind in
        "\(first.filter { $0.rawFailures.contains(kind.rawValue) }.count)"
      }
      lines.append("| \(name) | " + counts.joined(separator: " | ") + " |")
    }
    return lines.joined(separator: "\n")
  }

  @Test(.enabled(if: RealLocalCleanupTests.enabled), .timeLimit(.minutes(60)))
  func measuresThePromptVariants() async throws {
    let folder = try Self.folder()
    let cases = try CleanupEvaluationSet.load()
    let variants = Self.variants()
    #expect(AppleCleanupModel().availability(for: Locale(identifier: "pt-BR")) == .available)
    for variant in variants { _ = try? await variant.run("Hum, vamos começar a reunião.") }

    var records: [Record] = []
    for repetition in 0..<Self.repetitions {
      for (index, sample) in cases.enumerated() {
        // A ordem roda a cada caso, para a disputa pela máquina cair em todos por igual.
        let shift = (index + repetition) % variants.count
        for variant in variants[shift...] + variants[..<shift] {
          records.append(await Self.run(variant, sample, repetition: repetition))
        }
      }
      print("repetição \(repetition + 1) de \(Self.repetitions) feita")
    }

    let unstable = Dictionary(grouping: records) { "\($0.variant) \($0.id)" }
      .filter { Set($0.value.map(\.raw)).count > 1 }.keys.sorted()
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    try encoder.encode(records).write(to: folder.appending(path: "resultados.json"))
    var report = [Self.table(records, set: "ajuste"), Self.table(records, set: "reserva")]
    report.append(
      "Saídas que mudaram entre repetições: \(unstable.count)\n" + unstable.joined(separator: "\n"))
    try report.joined(separator: "\n\n").write(
      to: folder.appending(path: "resumo.md"), atomically: true, encoding: .utf8)
    let rows = records.filter { $0.repetition == 0 }.sorted {
      ($0.variant, $0.id) < ($1.variant, $1.id)
    }
    .map {
      [
        $0.variant, $0.id, $0.input, $0.raw.replacingOccurrences(of: "\n", with: "⏎"), $0.final,
        $0.issues.joined(separator: ","), $0.finalFailures.joined(separator: ","),
        $0.error ?? "",
      ].joined(separator: "\t")
    }
    try rows.joined(separator: "\n").write(
      to: folder.appending(path: "saidas.tsv"), atomically: true, encoding: .utf8)
  }

  /// As falas da reunião longa inventada (as do `DebugLongMeeting`, do ticket 26), como estão ou
  /// com muletas no meio.
  private static func longMeeting(_ index: Int, fillers: Bool) -> String {
    let topics = [
      "o cronograma", "o orçamento", "o site novo", "a campanha de lançamento",
      "o relatório do mês", "o contrato do fornecedor", "a lista de testes",
    ]
    let reasons = [
      "falta uma resposta do fornecedor", "o prazo ainda não foi confirmado",
      "os números mudaram desde a semana passada", "a revisão ficou pela metade",
      "ninguém conferiu a última versão",
    ]
    let topic = topics[index % topics.count]
    let reason = reasons[index % reasons.count]
    return fillers
      ? "Hum, item \(index + 1): a gente precisa, né, revisar \(topic) antes de sexta, porque, "
        + "tipo, \(reason), e depois depois fechamos com calma o planejamento da próxima etapa com "
        + "todo mundo."
      : "item \(index + 1): a gente precisa revisar \(topic) antes de sexta, porque \(reason), e "
        + "depois fechamos com calma o planejamento da próxima etapa com todo mundo"
  }

  /// Falas longas (umas 30 palavras) sem o "item N:" da reunião inventada, que o modelo apaga por
  /// parecer marcador de lista: quantas saem trocadas, iguais à esperada ou recusadas.
  @Test(.enabled(if: RealLocalCleanupTests.enabled), .timeLimit(.minutes(15)))
  func measuresLongUtterances() async throws {
    let folder = try Self.folder()
    let cleaner = TranscriptCleaner(model: AppleCleanupModel())
    var lines = [
      "| Falas | trocadas | iguais à esperada | recusadas pela conferência | falhas do modelo |",
      "|---|---|---|---|---|",
    ]
    for fillers in [false, true] {
      var changed = 0
      var exact = 0
      var rejected = 0
      var failed = 0
      for index in 0..<35 {
        let text = Self.sentence(index, fillers: fillers)
        let result = try await cleaner.clean(text)
        changed += result.text == nil ? 0 : 1
        rejected += result.rejected
        failed += result.failed
        let expected = Self.sentence(index, fillers: false)
        exact += CleanupText.words(result.text ?? text) == CleanupText.words(expected) ? 1 : 0
      }
      lines.append(
        "| \(fillers ? "com muletas" : "sem muletas") (35) | \(changed) | \(exact) "
          + "| \(rejected) | \(failed) |")
    }
    try lines.joined(separator: "\n").write(
      to: folder.appending(path: "longas.md"), atomically: true, encoding: .utf8)
  }

  /// As 35 combinações de assunto e motivo, já pontuadas.
  private static func sentence(_ index: Int, fillers: Bool) -> String {
    let topics = [
      "o cronograma", "o orçamento", "o site novo", "a campanha de lançamento",
      "o relatório do mês", "o contrato do fornecedor", "a lista de testes",
    ]
    let reasons = [
      "falta uma resposta do fornecedor", "o prazo ainda não foi confirmado",
      "os números mudaram desde a semana passada", "a revisão ficou pela metade",
      "ninguém conferiu a última versão",
    ]
    let topic = topics[index % topics.count]
    let reason = reasons[index % reasons.count]
    return fillers
      ? "Hum, a gente precisa, né, revisar \(topic) antes de sexta, porque, tipo, \(reason), e "
        + "depois depois fechamos com calma o planejamento da próxima etapa com todo mundo."
      : "A gente precisa revisar \(topic) antes de sexta, porque \(reason), e depois fechamos com "
        + "calma o planejamento da próxima etapa com todo mundo."
  }

  @Test(.enabled(if: RealLocalCleanupTests.enabled), .timeLimit(.minutes(60)))
  func measuresThroughput() async throws {
    let folder = try Self.folder()
    let model = AppleCleanupModel()
    let cleaner = TranscriptCleaner(model: model)
    _ = try? await model.clean("Hum, vamos começar a reunião.")
    let count = 40
    var seconds: [Bool: [Double]] = [:]
    var tally: [Bool: (changed: Int, rejected: Int, failed: Int)] = [:]
    let clock = ContinuousClock()
    for repetition in 0..<Self.repetitions {
      for index in 0..<count {
        for fillers in (index + repetition) % 2 == 0 ? [false, true] : [true, false] {
          let text = Self.longMeeting(index, fillers: fillers)
          let start = clock.now
          let result = try await cleaner.clean(text)
          let elapsed = start.duration(to: clock.now)
          seconds[fillers, default: []].append(
            Double(elapsed.components.seconds) + Double(elapsed.components.attoseconds) / 1e18)
          guard repetition == 0 else { continue }
          var value = tally[fillers] ?? (0, 0, 0)
          value.changed += result.text == nil ? 0 : 1
          value.rejected += result.rejected
          value.failed += result.failed
          tally[fillers] = value
        }
      }
    }
    var lines = [
      "| Falas | Palavras por fala | s por fala (mediana) | s por 1.000 palavras (rep. 1 / 2 / 3) | "
        + "s por hora de reunião (9.000 palavras) | trocadas | recusadas | falhas do modelo |",
      "|---|---|---|---|---|---|---|---|",
    ]
    for fillers in [false, true] {
      let words = (0..<count).reduce(0) {
        $0 + CleanupText.words(Self.longMeeting($1, fillers: fillers)).count
      }
      let times = seconds[fillers] ?? []
      let perThousand = (0..<Self.repetitions).map { repetition in
        times[(repetition * count)..<((repetition + 1) * count)].reduce(0, +) / Double(words) * 1000
      }
      let value = tally[fillers] ?? (0, 0, 0)
      lines.append(
        "| \(fillers ? "com muletas" : "sem muletas") (\(count)) | \(words / count) | "
          + String(format: "%.2f", Self.median(times)) + " | "
          + perThousand.map { String(format: "%.1f", $0) }.joined(separator: " / ") + " | "
          + String(format: "%.0f", Self.median(perThousand) * 9) + " | \(value.changed) | "
          + "\(value.rejected) | \(value.failed) |")
    }

    // Quanto cabe numa chamada: trechos cada vez maiores das mesmas falas.
    lines += [
      "", "Janela de contexto: \(SystemLanguageModel.default.contextSize) tokens.", "",
      "| Caracteres no trecho | tokens do trecho | s | resultado | guarda |",
      "|---|---|---|---|---|",
    ]
    let long = (0..<200).map { Self.longMeeting($0, fillers: true) }.joined(separator: " ")
    for size in [150, 600, 1200, 2400, 4800, 9600, 14000, 19000] {
      let text = CleanupChunker.chunks(of: long, limit: size)[0]
      var tokens = "—"
      if #available(macOS 26.4, *) {
        tokens =
          (try? await SystemLanguageModel.default.tokenCount(for: text)).map(String.init) ?? "—"
      }
      let start = clock.now
      var outcome = ""
      var issues = ""
      do {
        let answer = try await AppleCleanupModel(timeout: .seconds(180)).clean(text)
        outcome = "\(answer.count) caracteres de resposta"
        issues = CleanupGuard(examples: CleanupPrompt.standard.examples)
          .issues(original: text, cleaned: CleanupTidy.tidy(answer, of: text))
          .map(\.rawValue).joined(separator: ", ")
      } catch {
        outcome = "erro: \(String(describing: error).prefix(120))"
      }
      let elapsed = start.duration(to: clock.now)
      lines.append(
        "| \(text.count) | \(tokens) | \(elapsed.formatted()) | \(outcome) | "
          + "\(issues.isEmpty ? "aceita" : issues) |")
    }
    try lines.joined(separator: "\n").write(
      to: folder.appending(path: "vazao.md"), atomically: true, encoding: .utf8)
  }
}
