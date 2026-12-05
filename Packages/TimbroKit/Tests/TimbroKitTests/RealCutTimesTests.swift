import Foundation
import Testing

@testable import TimbroKit

/// Medida **opcional** do ticket 39: de onde vêm os erros de tempo depois do corte. Mostra os pares
/// com mais de 1 s de diferença, com o instante na cópia, e mede quanto os tempos do próprio motor
/// mudam só de empurrar o áudio 1,28 s (16 quadros de 80 ms), sem cortar nada.
@Suite(
  "Preparo real: tempos do corte (opcional)",
  .enabled(if: RealPrep.isConfigured, RealPrep.reason), .serialized)
struct RealCutTimesTests {
  static let tracks = [
    "corte/mic-reuniao", "corte/mic-reuniao-ruido", "corte/mic-reuniao-baixa", "corte/pausas",
    "filtro/3vozes", "filtro/nova-uma", "a2/longa",
  ]
  /// 16 quadros de 80 ms.
  static let shift = 20_480

  @Test("os saltos depois do mapa e o ruído de tempo do motor sem corte")
  func times() async throws {
    let engines = try RealPrep.engines()
    for engine in engines { _ = try await engine.run(try RealPrep.track("filtro/nova-tres")) }
    let silero = try RealSilenceCutTests.detector()
    var jumps = [
      "| faixa | motor | palavra | inteiro (s) | cortado, mapeado (s) | começo e fim na cópia (s) |",
      "|---|---|---|---|---|---|",
    ]
    var errors: [String: [Double]] = [:]
    for name in Self.tracks {
      let track = try RealPrep.track(name)
      for engine in engines {
        let folder = RealPrep.temporary()
        defer { try? FileManager.default.removeItem(at: folder) }
        let whole = PrepWords.timed(try await engine.run(track))

        let prepared = try await AudioPreparation(speechDetector: silero)
          .prepare(track: track, in: folder)
        if let url = prepared.url {
          let raw = try await engine.run(url)
          let inCopy = PrepWords.timed(raw)
          let cut = PrepWords.timed(prepared.restore(raw))
          for (first, second) in PrepWords.matches(whole.map(\.text), cut.map(\.text)) {
            let difference = abs(whole[first].start - cut[second].start)
            errors["\(engine.name)|corte", default: []].append(difference * 1_000)
            if difference > 1 {
              jumps.append(
                "| \(name) | \(engine.name) | \(whole[first].text) "
                  + String(
                    format: "| %.2f | %.2f | %.2f–%.2f |", whole[first].start, cut[second].start,
                    inCopy[second].start, inCopy[second].end))
            }
          }
        }

        let moved = folder.appending(path: "empurrada.caf")
        let writer = try TrackWriter(url: moved)
        try writer.append(samples: [Float](repeating: 0, count: Self.shift))
        try writer.append(samples: try RealPrep.samples(of: track))
        writer.finish()
        let after = PrepWords.timed(try await engine.run(moved))
        let offset = Double(Self.shift) / TrackFormat.sampleRate
        for (first, second) in PrepWords.matches(whole.map(\.text), after.map(\.text)) {
          errors["\(engine.name)|só empurrado", default: []].append(
            abs(whole[first].start - (after[second].start - offset)) * 1_000)
        }
        try RealPrep.write(jumps.joined(separator: "\n"), to: "39/saltos.md")
      }
    }
    var report = [
      "| motor | lado | palavras casadas | p50 (ms) | p95 (ms) | p99 (ms) | máximo (ms) |",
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
    }
    for line in report + jumps { print("Tempos · \(line)") }
    try RealPrep.write(report.joined(separator: "\n"), to: "39/ruido-de-tempo.md")
  }
}
