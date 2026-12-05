import Foundation
import Testing

@testable import TimbroKit

/// Medida **opcional** do ticket 40: o WER cru, só com o passa-altas e com o filtro inteiro, no
/// Parakeet Ultra e na Apple por arquivo, e o efeito na separação de vozes. Veja `RealPrep` para as
/// variáveis de ambiente e `docs/evidencias/40/medicoes.md` para os números.
@Suite(
  "Preparo real: filtro e nivelamento (opcional)",
  .enabled(if: RealPrep.isConfigured, RealPrep.reason), .serialized)
struct RealFilterTests {
  static let bases = ["1voz", "3vozes", "nova-uma", "nova-tres"]
  static var clean: [String] { bases.map { "filtro/\($0)" } }
  static var degraded: [String] {
    bases.flatMap { base in
      ["baixa", "zumbido", "ruido45", "pior"].map { "filtro/\(base)-\($0)" }
    } + ["a2/1voz-ruido", "a2/3vozes-ruido"]
  }
  static let variants = ["cru", "passa-altas", "filtro"]

  /// A cópia de `track` para a variante, e o ganho aplicado.
  static func variant(_ name: String, of track: URL, in folder: URL) async throws
    -> (url: URL, gain: Double)
  {
    switch name {
    case "passa-altas":
      var samples = try RealPrep.samples(of: track)
      var filter = HighPassFilter()
      filter.process(&samples)
      let copy = folder.appending(path: "\(track.deletingPathExtension().lastPathComponent)-pa.caf")
      let writer = try TrackWriter(url: copy)
      try writer.append(samples: samples)
      writer.finish()
      return (copy, 0)
    case "filtro":
      let prepared = try await AudioPreparation(filter: true).prepare(track: track, in: folder)
      return (try #require(prepared.url), prepared.report.gain)
    default:
      return (track, 0)
    }
  }

  @Test("WER cru, com passa-altas e com o filtro, limpo e degradado")
  func wordErrorRate() async throws {
    let engines = try RealPrep.engines()
    // A primeira vez de cada motor compila e aquece.
    for engine in engines { _ = try await engine.run(try RealPrep.track("filtro/nova-tres")) }
    var report = [
      "| faixa | motor | cru | passa-altas | filtro | ganho (dB) | piso → fala (dBFS) |",
      "|---|---|---|---|---|---|---|",
    ]
    var totals: [String: RealPrep.Tally] = [:]
    for (set, tracks) in [("limpo", Self.clean), ("degradado", Self.degraded)] {
      for name in tracks {
        let folder = RealPrep.temporary()
        defer { try? FileManager.default.removeItem(at: folder) }
        let track = try RealPrep.track(name)
        let reference = try RealPrep.reference(name)
        var copies: [String: (url: URL, gain: Double)] = [:]
        for variant in Self.variants {
          copies[variant] = try await Self.variant(variant, of: track, in: folder)
        }
        var meter = LevelMeter()
        meter.append(try RealPrep.samples(of: try #require(copies["passa-altas"]).url))
        let level = meter.statistics
        for engine in engines {
          var row: [String] = []
          for variant in Self.variants {
            let hypothesis = RealPrep.text(try await engine.run(try #require(copies[variant]).url))
            let result = RealParakeetSupport.wer(reference: reference, hypothesis: hypothesis)
            totals["\(engine.name)|\(set)|\(variant)", default: .init()].add(result)
            row.append(RealPrep.percent(result.rate))
            try RealPrep.write(
              hypothesis,
              to:
                "40/\(name.replacingOccurrences(of: "/", with: "-")).\(engine.name).\(variant).txt")
          }
          report.append(
            "| \(name) | \(engine.name) | \(row.joined(separator: " | ")) "
              + String(
                format: "| %.1f | %.0f → %.0f |", copies["filtro"]!.gain, level.noiseFloor ?? 0,
                level.speechLevel ?? 0))
          print("Filtro · \(report.last!)")
        }
        try RealPrep.write(report.joined(separator: "\n"), to: "40/wer.md")
      }
    }
    report += ["", "| motor | conjunto | cru | passa-altas | filtro |", "|---|---|---|---|---|"]
    for engine in engines {
      for set in ["limpo", "degradado"] {
        let row = Self.variants.map {
          let total = totals["\(engine.name)|\(set)|\($0)"]!
          return "\(RealPrep.percent(total.rate)) (\(total.errors)/\(total.words))"
        }
        report.append("| \(engine.name) | \(set) | \(row.joined(separator: " | ")) |")
        print("Filtro · \(report.last!)")
      }
    }
    try RealPrep.write(report.joined(separator: "\n"), to: "40/wer.md")
  }

  @Test("a separação de vozes, crua e com o filtro")
  func voices() async throws {
    let diarizer = FluidAudioDiarizer(
      models: DiarizationModels(directory: try RealPrep.modelsFolder()))
    var report = [
      "| faixa | cru: grupos / fala certa | passa-altas | filtro |", "|---|---|---|---|",
    ]
    let tracks: [(name: String, truth: String)] =
      ["filtro/3vozes", "filtro/nova-tres"].flatMap { base in
        ["", "-baixa", "-zumbido", "-ruido45", "-pior"].map { (base + $0, base) }
      } + [("a2/3vozes-ruido", "a2/3vozes")]
    for entry in tracks {
      let folder = RealPrep.temporary()
      defer { try? FileManager.default.removeItem(at: folder) }
      let truth = try RealPrep.truth(entry.truth)
      var row: [String] = []
      for variant in Self.variants {
        let copy = try await Self.variant(variant, of: try RealPrep.track(entry.name), in: folder)
        let score = VoiceScore(truth: truth, turns: try await diarizer.diarize(track: copy.url))
        row.append("\(score.groupsOverOneSecond) / \(RealPrep.percent(score.correct))")
      }
      report.append("| \(entry.name) | \(row.joined(separator: " | ")) |")
      print("Vozes · \(report.last!)")
      try RealPrep.write(report.joined(separator: "\n"), to: "40/vozes.md")
    }
  }

  @Test("o custo do filtro: preparo e motor, A/B intercalado, três vezes")
  func cost() async throws {
    let engines = try RealPrep.engines()
    let track = try RealPrep.track("a2/longa")
    for engine in engines { _ = try await engine.run(try RealPrep.track("filtro/nova-tres")) }
    var report = [
      "| repetição | motor | cru (s) | preparo (s) | CPU do preparo (s) | com o filtro (s) | carga |",
      "|---|---|---|---|---|---|---|",
    ]
    for repetition in 1...3 {
      for engine in engines {
        let folder = RealPrep.temporary()
        defer { try? FileManager.default.removeItem(at: folder) }
        let load = RealPrep.loadAverage()
        var start = ContinuousClock.now
        _ = try await engine.run(track)
        let raw = start.duration(to: .now).seconds
        start = .now
        let cpu = RealPrep.cpuSeconds()
        let prepared = try await AudioPreparation(filter: true).prepare(track: track, in: folder)
        let preparing = start.duration(to: .now).seconds
        let spent = RealPrep.cpuSeconds() - cpu
        start = .now
        _ = try await engine.run(try #require(prepared.url))
        let filtered = start.duration(to: .now).seconds
        report.append(
          String(
            format: "| %d | %@ | %.2f | %.2f | %.2f | %.2f | %@ |", repetition, engine.name, raw,
            preparing, spent, filtered, load))
        print("Custo do filtro · \(report.last!)")
      }
    }
    report.append("")
    report.append("Faixa: a2/longa, \(Int(try RealPrep.seconds(of: track))) s.")
    try RealPrep.write(report.joined(separator: "\n"), to: "40/custo.md")
  }
}
