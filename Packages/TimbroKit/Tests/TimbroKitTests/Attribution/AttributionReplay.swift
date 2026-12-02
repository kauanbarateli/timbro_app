import Foundation

@testable import TimbroKit

/// Um replay da atribuição: o documento com os grupos de voz como a diarização os deixou, os
/// sinais da sessão e a verdade de referência (quem é cada grupo). Roda a atribuição da
/// especificação, seção 9, e mede o que `docs/PROVAS.md` define para a Prova B.
struct ReplayScenario {
  var name: String
  var document: SessionDocument
  var signals: [SignalRecord]
  var pauseStarts: [TimeInterval] = []
  var ownNames: Set<String> = []
  /// O nome verdadeiro de cada grupo de voz. Um grupo que mistura duas pessoas vale pela que mais
  /// fala nele; grupos sem entrada não entram na conta.
  var truth: [SpeakerID: String]
}

/// O que um cenário mediu.
struct ReplayResult {
  struct Wrong {
    var group: SpeakerID
    var suggested: String
    var expected: String
  }

  var name: String
  /// Grupos de voz com verdade conhecida.
  var groups = 0
  /// Falas remotas desses grupos.
  var utterances = 0
  /// Segundos de fala remota desses grupos.
  var speechSeconds: TimeInterval = 0
  /// Grupos com sugestão aplicada (a que entraria no primeiro `.md`).
  var suggested = 0
  var correct = 0
  /// Segundos de fala dos grupos com sugestão aplicada.
  var coveredSeconds: TimeInterval = 0
  /// Grupos que ficaram com o nome só como alternativa fraca.
  var alternatives = 0
  var wrong: [Wrong] = []
}

/// Os números de todos os cenários juntos, sempre com o tamanho da amostra (PROVAS.md).
struct ReplayReport {
  var source: String
  var results: [ReplayResult]

  var scenarios: Int { results.count }
  var groups: Int { results.reduce(0) { $0 + $1.groups } }
  var utterances: Int { results.reduce(0) { $0 + $1.utterances } }
  var speechSeconds: TimeInterval { results.reduce(0) { $0 + $1.speechSeconds } }
  var suggested: Int { results.reduce(0) { $0 + $1.suggested } }
  var correct: Int { results.reduce(0) { $0 + $1.correct } }
  var coveredSeconds: TimeInterval { results.reduce(0) { $0 + $1.coveredSeconds } }
  var alternatives: Int { results.reduce(0) { $0 + $1.alternatives } }
  var wrong: [ReplayResult.Wrong] { results.flatMap(\.wrong) }

  /// Sugestões corretas sobre sugestões feitas. Sem nenhuma sugestão não há o que acertar: 1.
  var precision: Double { suggested == 0 ? 1 : Double(correct) / Double(suggested) }
  /// Tempo de fala remota em grupos com sugestão sobre o tempo total de fala remota.
  var coverage: Double { speechSeconds == 0 ? 0 : coveredSeconds / speechSeconds }

  private func percent(_ value: Double) -> String {
    (value * 100).formatted(
      .number.precision(.fractionLength(1)).locale(Locale(identifier: "pt_BR"))) + "%"
  }

  private func seconds(_ value: TimeInterval) -> String { "\(Int(value.rounded())) s" }

  /// Uma linha por conjunto de cenários, para a tabela por condição.
  var summaryLine: String {
    "\(source): \(groups) grupos, \(utterances) falas · precisão \(percent(precision)) "
      + "(\(correct) de \(suggested)) · cobertura \(percent(coverage)) · "
      + "\(alternatives) alternativas"
  }

  /// O texto que o teste imprime e a evidência guarda.
  var text: String {
    var lines = [
      "Replay da atribuição de nomes · \(source)",
      "amostra: \(scenarios == 1 ? "1 cenário" : "\(scenarios) cenários") · \(groups) grupos · "
        + "\(utterances) falas · \(seconds(speechSeconds)) de fala remota",
      "precisão de sugestão: \(percent(precision)) (\(correct) corretas de \(suggested) feitas, "
        + "em \(groups) grupos e \(utterances) falas)",
      "cobertura de sugestão: \(percent(coverage)) "
        + "(\(seconds(coveredSeconds)) de \(seconds(speechSeconds)) de fala remota, "
        + "\(utterances) falas avaliadas)",
      "alternativas fracas, fora do arquivo: \(alternatives)",
    ]
    for item in wrong {
      lines.append(
        "errada: \(item.group.rawValue) recebeu \"\(item.suggested)\", era \"\(item.expected)\"")
    }
    return lines.joined(separator: "\n")
  }
}

enum AttributionReplay {
  static func run(
    _ scenarios: [ReplayScenario], rules: AttributionRules = AttributionRules(), source: String
  ) -> ReplayReport {
    ReplayReport(source: source, results: scenarios.map { run($0, rules: rules) })
  }

  static func run(_ scenario: ReplayScenario, rules: AttributionRules) -> ReplayResult {
    let attributed = NameAttribution.apply(
      to: scenario.document, signals: scenario.signals, pauseStarts: scenario.pauseStarts,
      ownNames: scenario.ownNames, rules: rules)
    var result = ReplayResult(name: scenario.name)
    for speaker in attributed.speakers {
      guard let expected = scenario.truth[speaker.id] else { continue }
      let utterances = attributed.utterances.filter { $0.speakerID == speaker.id }
      let seconds = utterances.reduce(0) { $0 + ($1.end - $1.start) }
      result.groups += 1
      result.utterances += utterances.count
      result.speechSeconds += seconds
      guard let suggestion = speaker.suggestion else { continue }
      if suggestion.isAlternative { result.alternatives += 1 }
      guard suggestion.isApplied else { continue }
      result.suggested += 1
      result.coveredSeconds += seconds
      if ReviewNames.fold(suggestion.name) == ReviewNames.fold(expected) {
        result.correct += 1
      } else {
        result.wrong.append(
          .init(group: speaker.id, suggested: suggestion.name, expected: expected))
      }
    }
    return result
  }

  // MARK: Pasta de cenário

  /// A pasta de um cenário, como a gravação de verdade a deixa:
  /// - `sinais.jsonl`: o arquivo da sessão (seção 8.6).
  /// - `documento.json`: o documento que o app gravou na pasta da sessão, com os grupos de voz.
  /// - `verdade.json`: `{"voce": "Nome de exibição", "grupos": {"participante-1": "Nome"}}`.
  /// - `manifesto.json` (opcional): para as pausas.
  static func load(directory: URL) throws -> ReplayScenario {
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    let document = try decoder.decode(
      SessionDocument.self, from: Data(contentsOf: directory.appending(path: "documento.json")))
    let truth = try decoder.decode(
      Truth.self, from: Data(contentsOf: directory.appending(path: "verdade.json")))
    let signals = try SignalLog.read(from: directory.appending(path: SignalLog.fileName))
    let manifest = try? SessionManifest.read(from: directory.appending(path: "manifesto.json"))
    return ReplayScenario(
      name: directory.lastPathComponent, document: document, signals: signals,
      pauseStarts: manifest?.pauses?.map(\.start) ?? [],
      ownNames: Set([truth.voce].compactMap { $0 }),
      truth: Dictionary(uniqueKeysWithValues: truth.grupos.map { (SpeakerID($0.key), $0.value) }))
  }

  /// A pasta é um cenário, ou tem um cenário por subpasta (os de `~/TimbroProvas/B`).
  static func loadAll(in directory: URL) throws -> [ReplayScenario] {
    let manager = FileManager.default
    func isScenario(_ url: URL) -> Bool {
      manager.fileExists(atPath: url.appending(path: "documento.json").path)
        && manager.fileExists(atPath: url.appending(path: "verdade.json").path)
    }
    if isScenario(directory) { return [try load(directory: directory)] }
    let children = try manager.contentsOfDirectory(
      at: directory, includingPropertiesForKeys: nil
    ).sorted { $0.lastPathComponent < $1.lastPathComponent }
    return try children.filter(isScenario).map { try load(directory: $0) }
  }

  static func write(_ scenario: ReplayScenario, to directory: URL) throws {
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let encoder = JSONEncoder()
    encoder.dateEncodingStrategy = .iso8601
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    try encoder.encode(scenario.document).write(to: directory.appending(path: "documento.json"))
    let truth = Truth(
      voce: scenario.ownNames.first,
      grupos: Dictionary(uniqueKeysWithValues: scenario.truth.map { ($0.key.rawValue, $0.value) }))
    try encoder.encode(truth).write(to: directory.appending(path: "verdade.json"))

    let lineEncoder = JSONEncoder()
    lineEncoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
    var lines = Data()
    for signal in scenario.signals {
      lines.append(try lineEncoder.encode(signal))
      lines.append(0x0A)
    }
    try lines.write(to: directory.appending(path: SignalLog.fileName))
  }

  private struct Truth: Codable {
    var voce: String?
    var grupos: [String: String]
  }
}
