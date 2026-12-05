import Foundation
import Testing

@testable import TimbroKit

/// Medida **opcional** do ticket 39: o que o corte de silêncio poupa, quanta fala ele perde, o WER,
/// o erro de tempo depois do mapa e o tempo depois de parar. Veja `RealPrep` para as variáveis de
/// ambiente e `docs/evidencias/39/medicoes.md` para os números.
@Suite(
  "Preparo real: corte de silêncio (opcional)",
  .enabled(if: RealPrep.isConfigured, RealPrep.reason), .serialized)
struct RealSilenceCutTests {
  /// Os conjuntos do WER: a regra vale em cada um.
  static let sets: [(name: String, tracks: [String])] = [
    ("microfone", ["corte/mic-reuniao", "corte/mic-reuniao-ruido", "corte/mic-reuniao-baixa"]),
    ("uma frase", ["corte/mic-uma-frase"]),
    ("pausas", ["corte/pausas"]),
    ("longa", ["a2/longa"]),
    ("limpo", RealFilterTests.clean),
    ("degradado", RealFilterTests.degraded),
  ]
  static let silentTracks = ["corte/mic-calado", "corte/mic-mudo"]

  static func detector(enter: Float = 0.3, exit: Float = 0.15) throws -> SileroSpeechDetector {
    SileroSpeechDetector(model: try RealPrep.vadModel, enter: enter, exit: exit)
  }

  /// Quanto da fala da verdade (os turnos) caiu em parte removida, em segundos.
  static func lostSpeech(_ truth: [TruthTurn], map: TimeMap?, silent: Bool) -> Double {
    if silent { return truth.reduce(0) { $0 + $1.fim - $1.inicio } }
    guard let map else { return 0 }
    return truth.reduce(0) { total, turn in
      let speech = Int(turn.inicio * 16_000)..<Int(turn.fim * 16_000)
      let kept = map.pieces.reduce(0) {
        $0 + speech.clamped(to: $1.source..<($1.source + $1.length)).count
      }
      return total + Double(speech.count - kept) / 16_000
    }
  }

  @Test("o que cada detector corta de cada faixa, e quanta fala perde")
  func saved() async throws {
    let silero = try Self.detector()
    let strict = try Self.detector(enter: 0.5, exit: 0.35)
    var report = [
      "| faixa | duração | silero 0,5/0,35: sai | fala perdida | silero 0,3/0,15: sai | fala perdida "
        + "| união com o filtrado: sai | fala perdida | amostras da fala removidas (turnos) |",
      "|---|---|---|---|---|---|---|---|---|",
    ]
    let tracks =
      Self.sets.flatMap(\.tracks) + Self.silentTracks + [
        "eco/r-remota", "eco/n-remota", "a2/hora",
      ]
    for name in tracks {
      let track = try RealPrep.track(name)
      let seconds = try RealPrep.seconds(of: track)
      let truth = (try? RealPrep.truth(Self.truthName(name))) ?? []
      let folder = RealPrep.temporary()
      defer { try? FileManager.default.removeItem(at: folder) }
      var cells: [String] = []
      var note = ""
      let configurations: [(SileroSpeechDetector, Bool)] = [
        (strict, false), (silero, false), (silero, true),
      ]
      for (detector, union) in configurations {
        let prepared = try await AudioPreparation(filter: union, speechDetector: detector)
          .prepare(track: track, in: folder)
        let share = prepared.report.removedSeconds / seconds
        cells.append(prepared.report.silent ? "tudo (sem fala)" : RealPrep.percent(share))
        let lost = Self.lostSpeech(truth, map: prepared.map, silent: prepared.report.silent)
        cells.append(truth.isEmpty ? "—" : String(format: "%.2f s", lost))
        if union, !truth.isEmpty {
          note = "\(truth.count) turnos"
        }
        prepared.discard()
      }
      report.append(
        "| \(name) | \(Int(seconds)) s | \(cells.joined(separator: " | ")) | \(note) |")
      print("Corte · \(report.last!)")
      try RealPrep.write(report.joined(separator: "\n"), to: "39/poupado.md")
    }
  }

  /// As faixas degradadas dizem a mesma verdade das limpas.
  static func truthName(_ name: String) -> String {
    for suffix in ["-baixa", "-zumbido", "-ruido45", "-pior"]
    where name.hasPrefix("filtro/") && name.hasSuffix(suffix) {
      return String(name.dropLast(suffix.count))
    }
    if name == "a2/3vozes-ruido" { return "a2/3vozes" }
    return name
  }

  @Test("a fala perdida de cada turno da faixa com pausas")
  func pauseTurns() async throws {
    let track = try RealPrep.track("corte/pausas")
    let folder = RealPrep.temporary()
    defer { try? FileManager.default.removeItem(at: folder) }
    let prepared = try await AudioPreparation(speechDetector: try Self.detector())
      .prepare(track: track, in: folder)
    let map = try #require(prepared.map)
    var report = ["| turno | começo (s) | fim (s) | fala perdida (s) |", "|---|---|---|---|"]
    for (index, turn) in try RealPrep.truth("corte/pausas").enumerated() {
      report.append(
        String(
          format: "| %d | %.2f | %.2f | %.2f |", index + 1, turn.inicio, turn.fim,
          Self.lostSpeech([turn], map: map, silent: false)))
      print("Turnos · \(report.last!)")
    }
    try RealPrep.write(report.joined(separator: "\n"), to: "39/turnos-das-pausas.md")
  }

  @Test("WER e erro de tempo, cortado contra inteiro")
  func accuracy() async throws {
    let engines = try RealPrep.engines()
    for engine in engines { _ = try await engine.run(try RealPrep.track("filtro/nova-tres")) }
    let silero = try Self.detector()
    var report = [
      "| faixa | motor | corte | sai | WER inteiro | WER cortado | palavras casadas "
        + "| erro de tempo p95 (ms) | máximo (ms) |",
      "|---|---|---|---|---|---|---|---|---|",
    ]
    var totals: [String: RealPrep.Tally] = [:]
    var errors: [String: [Double]] = [:]
    for set in Self.sets {
      for name in set.tracks {
        let track = try RealPrep.track(name)
        let reference = try RealPrep.reference(name)
        for engine in engines {
          let whole = try await engine.run(track)
          let before = RealParakeetSupport.wer(
            reference: reference, hypothesis: RealPrep.text(whole))
          totals["\(engine.name)|\(set.name)|inteiro", default: .init()].add(before)
          for union in [false, true] {
            let folder = RealPrep.temporary()
            defer { try? FileManager.default.removeItem(at: folder) }
            let configuration = union ? "união" : "silero"
            // Sem o filtro na cópia, para a diferença ser só do corte; a união só muda o que o
            // detector ouve.
            var speech = try await silero.speech(in: track)
            if union {
              let filtered = try await RealFilterTests.variant(
                "passa-altas", of: track, in: folder)
              speech += try await silero.speech(in: filtered.url)
            }
            let prepared = try await AudioPreparation(speechDetector: FixedSpeech(spans: speech))
              .prepare(track: track, in: folder)
            let cut: [Segment]
            if let url = prepared.url {
              cut = prepared.restore(try await engine.run(url))
            } else {
              cut = []
            }
            let after = RealParakeetSupport.wer(
              reference: reference, hypothesis: RealPrep.text(cut))
            totals["\(engine.name)|\(set.name)|\(configuration)", default: .init()].add(after)
            let first = PrepWords.timed(whole)
            let second = PrepWords.timed(cut)
            let differences = PrepWords.matches(first.map(\.text), second.map(\.text)).map {
              abs(first[$0.0].start - second[$0.1].start) * 1_000
            }
            errors["\(engine.name)|\(configuration)", default: []] += differences
            report.append(
              "| \(name) | \(engine.name) | \(configuration) "
                + "| \(RealPrep.percent(prepared.report.removedSeconds / prepared.report.seconds)) "
                + "| \(RealPrep.percent(before.rate)) | \(RealPrep.percent(after.rate)) "
                + "| \(differences.count)/\(first.count) "
                + String(
                  format: "| %.0f | %.0f |", PrepWords.percentile(differences, 0.95),
                  differences.max() ?? 0))
            print("Corte · \(report.last!)")
            try RealPrep.write(
              RealPrep.text(cut),
              to:
                "39/\(name.replacingOccurrences(of: "/", with: "-")).\(engine.name).\(configuration).txt"
            )
          }
          try RealPrep.write(
            RealPrep.text(whole),
            to: "39/\(name.replacingOccurrences(of: "/", with: "-")).\(engine.name).inteiro.txt")
          try RealPrep.write(report.joined(separator: "\n"), to: "39/wer-e-tempo.md")
        }
      }
    }
    report += ["", "| motor | conjunto | inteiro | silero | união |", "|---|---|---|---|---|"]
    for engine in engines {
      for set in Self.sets {
        let row = ["inteiro", "silero", "união"].map {
          let total = totals["\(engine.name)|\(set.name)|\($0)"]!
          return "\(RealPrep.percent(total.rate)) (\(total.errors)/\(total.words))"
        }
        report.append("| \(engine.name) | \(set.name) | \(row.joined(separator: " | ")) |")
        print("Corte · \(report.last!)")
      }
    }
    report += [
      "", "| motor | corte | palavras casadas | p50 (ms) | p95 (ms) | p99 (ms) | máximo (ms) |",
      "|---|---|---|---|---|---|---|",
    ]
    for (key, values) in errors.sorted(by: { $0.key < $1.key }) {
      let parts = key.split(separator: "|")
      report.append(
        "| \(parts[0]) | \(parts[1]) | \(values.count) "
          + String(
            format: "| %.0f | %.0f | %.0f | %.0f |", PrepWords.percentile(values, 0.5),
            PrepWords.percentile(values, 0.95), PrepWords.percentile(values, 0.99),
            values.max() ?? 0))
      print("Corte · \(report.last!)")
    }
    // Faixas caladas: o que o motor inventa lendo-as inteiras.
    report += [
      "", "| faixa calada | motor | palavras lendo inteira | com o corte |", "|---|---|---|---|",
    ]
    for name in Self.silentTracks {
      for engine in engines {
        let folder = RealPrep.temporary()
        defer { try? FileManager.default.removeItem(at: folder) }
        let whole = RealParakeetSupport.words(
          RealPrep.text(try await engine.run(try RealPrep.track(name))))
        let prepared = try await AudioPreparation(speechDetector: silero)
          .prepare(track: try RealPrep.track(name), in: folder)
        report.append(
          "| \(name) | \(engine.name) | \(whole.count) "
            + "| \(prepared.url == nil ? "não vai ao motor" : "vai") |")
        print("Corte · \(report.last!)")
      }
    }
    try RealPrep.write(report.joined(separator: "\n"), to: "39/wer-e-tempo.md")
  }

  @Test("o tempo depois de parar com o Ultra, inteiro e cortado, A/B intercalado, três vezes")
  func timeAfterStop() async throws {
    let engine = try #require(try RealPrep.engines().first)
    let silero = try Self.detector()
    _ = try await engine.run(try RealPrep.track("filtro/nova-tres"))
    var report = [
      "| repetição | faixa | duração | inteiro (s) | preparo (s) | CPU do preparo (s) "
        + "| motor na cópia (s) | sai | carga |",
      "|---|---|---|---|---|---|---|---|---|",
    ]
    for repetition in 1...3 {
      for name in ["corte/mic-reuniao", "corte/pausas", "a2/longa", "a2/hora"] {
        let track = try RealPrep.track(name)
        let folder = RealPrep.temporary()
        defer { try? FileManager.default.removeItem(at: folder) }
        let load = RealPrep.loadAverage()
        var whole = 0.0
        var preparing = 0.0
        var cpu = 0.0
        var cutting = 0.0
        var share = 0.0
        // A ordem se inverte a cada repetição.
        for side in repetition == 2 ? ["corte", "inteiro"] : ["inteiro", "corte"] {
          var start = ContinuousClock.now
          if side == "inteiro" {
            _ = try await engine.run(track)
            whole = start.duration(to: .now).seconds
          } else {
            let before = RealPrep.cpuSeconds()
            let prepared = try await AudioPreparation(speechDetector: silero)
              .prepare(track: track, in: folder)
            preparing = start.duration(to: .now).seconds
            cpu = RealPrep.cpuSeconds() - before
            share = prepared.report.removedSeconds / prepared.report.seconds
            start = .now
            if let url = prepared.url { _ = try await engine.run(url) }
            cutting = start.duration(to: .now).seconds
          }
        }
        report.append(
          "| \(repetition) | \(name) | \(Int(try RealPrep.seconds(of: track))) s "
            + String(
              format: "| %.2f | %.2f | %.2f | %.2f ", whole, preparing, cpu, cutting)
            + "| \(RealPrep.percent(share)) | \(load) |")
        print("Tempo · \(report.last!)")
        try RealPrep.write(report.joined(separator: "\n"), to: "39/tempo.md")
      }
    }
  }
}
