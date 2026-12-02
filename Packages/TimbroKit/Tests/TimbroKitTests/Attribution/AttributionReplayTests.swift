import Foundation
import Testing

@testable import TimbroKit

@Suite("Replay da atribuição: as métricas da Prova B")
struct AttributionReplayMetricsTests {
  /// Três grupos de 20 s, 10 s e 10 s de fala. O 1 tem a sugestão certa, o 2 a errada, e o 3 nenhuma.
  private func scenario(secondGroupSignals name: String) -> ReplayScenario {
    func spans(_ group: Int, from: TimeInterval, count: Int, length: TimeInterval) -> [Line] {
      (0..<count).map {
        let start = from + TimeInterval($0) * 20
        return Line(group: group, from: start, to: start + length)
      }
    }
    let first = spans(1, from: 10, count: 4, length: 5)
    let second = spans(2, from: 110, count: 4, length: 2.5)
    let third = spans(3, from: 210, count: 2, length: 5)
    let all = first + second + third
    let signals =
      first.flatMap { Signals.speaking("Ana", from: $0.from, to: $0.to) }
      + second.flatMap { Signals.speaking(name, from: $0.from, to: $0.to) }
    return ReplayScenario(
      name: "tabela", document: meeting(all), signals: signals,
      truth: [
        "participante-1": "Ana", "participante-2": "Carla", "participante-3": "Bruno",
      ])
  }

  @Test("precisão e cobertura saem das sugestões aplicadas e do tempo de fala")
  func metricsFollowTheDefinition() throws {
    let report = AttributionReplay.run([scenario(secondGroupSignals: "Bruno")], source: "tabela")

    #expect(report.groups == 3)
    #expect(report.utterances == 10)
    #expect(report.suggested == 2)
    #expect(report.correct == 1)
    #expect(report.precision == 0.5)
    // 20 s + 10 s com sugestão, de 20 + 10 + 10 s de fala remota.
    #expect(report.speechSeconds == 40)
    #expect(report.coveredSeconds == 30)
    #expect(report.coverage == 0.75)
    let wrong = try #require(report.wrong.first)
    #expect(wrong.suggested == "Bruno")
    #expect(wrong.expected == "Carla")
  }

  @Test("o relatório diz precisão e cobertura sempre com o número de falas avaliadas")
  func reportCarriesTheSampleSize() {
    let text = AttributionReplay.run(
      [scenario(secondGroupSignals: "Carla")], source: "tabela"
    ).text

    #expect(text.contains("precisão de sugestão: 100,0%"))
    #expect(text.contains("cobertura de sugestão: 75,0%"))
    #expect(text.contains("10 falas"))
    #expect(text.contains("1 cenário ·"))
  }

  @Test("sem nenhuma sugestão a precisão é 1 e a cobertura é 0")
  func noSuggestionAtAll() {
    let report = AttributionReplay.run(
      [
        ReplayScenario(
          name: "vazio", document: meeting(lines(1, count: 4)), signals: [],
          truth: ["participante-1": "Ana"])
      ], source: "vazio")

    #expect(report.suggested == 0)
    #expect(report.precision == 1)
    #expect(report.coverage == 0)
  }

  @Test("nomes iguais sem ligar para caixa e acento contam como acerto")
  func comparisonIgnoresCaseAndAccents() {
    var scenario = scenario(secondGroupSignals: "Bruno")
    scenario.truth["participante-1"] = "ANA"
    scenario.truth["participante-2"] = "Brúno"

    let report = AttributionReplay.run([scenario], source: "tabela")

    #expect(report.correct == 2)
  }

  @Test("a pasta de cenário vai e volta do disco com os mesmos números")
  func scenarioFolderRoundTrips() throws {
    let scenario = scenario(secondGroupSignals: "Bruno")
    let folder = FileManager.default.temporaryDirectory.appending(
      path: "timbro-replay-\(UUID().uuidString)", directoryHint: .isDirectory)
    defer { try? FileManager.default.removeItem(at: folder) }

    try AttributionReplay.write(scenario, to: folder.appending(path: "B3"))
    let loaded = try AttributionReplay.loadAll(in: folder)

    #expect(loaded.count == 1)
    let before = AttributionReplay.run([scenario], source: "memória")
    let after = AttributionReplay.run(loaded, source: "disco")
    #expect(after.suggested == before.suggested)
    #expect(after.correct == before.correct)
    #expect(after.coveredSeconds == before.coveredSeconds)
  }
}

@Suite("Replay da atribuição: reuniões sintéticas")
struct AttributionSyntheticReplayTests {
  /// Os números abaixo **não são resultado da Prova B**: o ruído é inventado (`SyntheticMeetings`).
  /// Travam regressão do algoritmo e deixam o replay pronto para a gravação real.
  @Test("a precisão e a cobertura da amostra sintética não regridem")
  func syntheticMeetingsDoNotRegress() {
    let scenarios = SyntheticMeetings.all()
    let report = AttributionReplay.run(
      scenarios, source: "reuniões sintéticas (não é resultado da Prova B)")
    print(report.text)
    print("por condição:")
    for condition in SyntheticMeetings.conditions {
      let subset = scenarios.filter { $0.name.hasPrefix(condition.name) }
      print("  " + AttributionReplay.run(subset, source: condition.name).summaryLine)
    }

    // O alvo da especificação para aplicar direto no arquivo é 95%; a cobertura mede 71% hoje.
    #expect(report.precision >= 0.95)
    #expect(report.coverage >= 0.65)
    #expect(report.groups == 72)
  }

  @Test("a mesma semente dá a mesma reunião e o mesmo resultado")
  func sameSeedSameResult() {
    let first = AttributionReplay.run(SyntheticMeetings.all(seeds: 2), source: "a")
    let second = AttributionReplay.run(SyntheticMeetings.all(seeds: 2), source: "b")

    #expect(first.suggested == second.suggested)
    #expect(first.correct == second.correct)
    #expect(first.coveredSeconds == second.coveredSeconds)
    #expect(first.speechSeconds == second.speechSeconds)
  }

  @Test("com nomes iguais (B6) o nome vai para a revisão como alternativa, nunca para o arquivo")
  func homonymsNeverReachTheFile() {
    let scenarios = SyntheticMeetings.all().filter { $0.name.hasPrefix("B6") }
    let report = AttributionReplay.run(scenarios, source: "B6")
    print(report.text)

    #expect(scenarios.count == 4)
    // Dois dos três grupos de cada reunião têm o mesmo nome: nenhum deles é aplicado.
    #expect(report.suggested <= scenarios.count)
    #expect(report.wrong.isEmpty)
    #expect(report.alternatives >= scenarios.count)
  }

  @Test("sem sinal de uma pessoa, o grupo dela fica como Participante N")
  func lostPersonStaysProvisional() {
    let scenarios = SyntheticMeetings.all().filter { $0.name.hasPrefix("sinal perdido") }
    let report = AttributionReplay.run(scenarios, source: "sinal perdido")
    print(report.text)

    #expect(report.suggested <= scenarios.count * 2)
    #expect(report.wrong.isEmpty)
  }

  @Test("a legenda sozinha também sustenta a sugestão")
  func captionAloneIsEnough() {
    let scenarios = SyntheticMeetings.all().filter { $0.name.hasPrefix("B4 · só legenda") }
    let report = AttributionReplay.run(scenarios, source: "só legenda")
    print(report.text)

    #expect(report.suggested > 0)
    #expect(report.precision >= 0.9)
  }
}

/// O replay com a gravação de verdade da Prova B. A pasta fica fora do git (`~/TimbroProvas/B`):
///
///     TIMBRO_REPLAY_DIR=~/TimbroProvas/B swift test --filter AttributionRealReplayTests
///
/// A pasta é um cenário (com `documento.json`, `verdade.json` e `sinais.jsonl`) ou tem um por
/// subpasta (`AttributionReplay.load`). `baseline.json` na pasta trava regressão: o replay falha se
/// a precisão ou a cobertura caírem abaixo do que ele guarda. Para gravá-lo a partir da execução
/// de agora, rode com `TIMBRO_REPLAY_WRITE_BASELINE=1`.
@Suite("Replay da atribuição: gravação real da Prova B")
struct AttributionRealReplayTests {
  private struct Baseline: Codable {
    var precision: Double
    var coverage: Double
  }

  private static let directory: URL? = {
    ProcessInfo.processInfo.environment["TIMBRO_REPLAY_DIR"].map {
      URL(filePath: ($0 as NSString).expandingTildeInPath, directoryHint: .isDirectory)
    }
  }()

  /// Grava as reuniões sintéticas na pasta de cenário, para ver o formato que a gravação real
  /// precisa ter: `TIMBRO_REPLAY_EXPORT_SYNTHETIC=/pasta`.
  @Test(
    "exporta as reuniões sintéticas no formato da pasta de cenário",
    .enabled(
      if: ProcessInfo.processInfo.environment["TIMBRO_REPLAY_EXPORT_SYNTHETIC"] != nil,
      "defina TIMBRO_REPLAY_EXPORT_SYNTHETIC"))
  func exportSynthetic() throws {
    let path = try #require(ProcessInfo.processInfo.environment["TIMBRO_REPLAY_EXPORT_SYNTHETIC"])
    let directory = URL(
      filePath: (path as NSString).expandingTildeInPath, directoryHint: .isDirectory)
    for (index, scenario) in SyntheticMeetings.all(seeds: 1).enumerated() {
      try AttributionReplay.write(
        scenario, to: directory.appending(path: "sintetico-\(index + 1)"))
    }
  }

  @Test(
    "com os dados reais, precisão e cobertura não ficam abaixo da referência",
    .enabled(if: directory != nil, "defina TIMBRO_REPLAY_DIR para rodar com a gravação real"))
  func realCallDoesNotRegress() throws {
    let directory = try #require(Self.directory)
    let scenarios = try AttributionReplay.loadAll(in: directory)
    try #require(!scenarios.isEmpty, "nenhum cenário em \(directory.lastPathComponent)")
    let report = AttributionReplay.run(
      scenarios, source: "gravação real · \(scenarios.count) cenários")
    print(report.text)

    let url = directory.appending(path: "baseline.json")
    if ProcessInfo.processInfo.environment["TIMBRO_REPLAY_WRITE_BASELINE"] == "1" {
      let data = try JSONEncoder().encode(
        Baseline(precision: report.precision, coverage: report.coverage))
      try data.write(to: url)
      print("baseline.json gravado")
    }
    guard let data = try? Data(contentsOf: url) else {
      print(
        "sem baseline.json: nada travado. Rode com TIMBRO_REPLAY_WRITE_BASELINE=1 para criá-lo.")
      return
    }
    let baseline = try JSONDecoder().decode(Baseline.self, from: data)
    #expect(report.precision >= baseline.precision - 1e-9)
    #expect(report.coverage >= baseline.coverage - 1e-9)
  }
}
