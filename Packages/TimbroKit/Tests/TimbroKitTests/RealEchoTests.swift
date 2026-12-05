import Foundation
import Testing

@testable import TimbroKit

/// Medida **opcional** do ticket 41: o que sobra da fala remota na transcrição do microfone sem
/// fones, com a regra pelo texto, com o LocalVQE e com os dois; o que a fala própria perde; e o
/// custo. Veja `RealPrep` para as variáveis de ambiente e `docs/evidencias/41/medicoes.md` para os
/// números.
@Suite(
  "Preparo real: cancelamento de eco (opcional)",
  .enabled(if: RealPrep.isConfigured, RealPrep.reason), .serialized)
struct RealEchoTests {
  static let sets = ["r", "n"]
  /// Os grupos de casos: o vazamento e a regra valem no primeiro e nos de fones.
  static let groups: [(name: String, cases: [String])] = [
    ("sem fones, calado", ["so-d45"]),
    ("sem fones, alternado", ["alt-d30", "alt-d45", "alt-d60"]),
    ("sem fones, sobreposto", ["sob-d30", "sob-d45", "sob-d60"]),
    ("fones", ["fones-alt", "fones-sob"]),
    ("limite: atraso 120 e 250 ms", ["sob-d120", "sob-d250"]),
    ("limite: vazamento a −6 dB", ["sob-d45-g6"]),
  ]
  static let variants = ["cru", "v1.3", "v1.2", "v1.3+filtro"]
  /// As regras pelo texto comparadas: nenhuma, a de antes (a fala inteira com texto parecido) e as
  /// por palavra: descartando a fala inteira com 60 % de eco, nunca descartando a fala inteira, a
  /// escolhida (descarta a fala inteira só sem uma sequência própria) e ela com menos folga no tempo.
  static let rules = [
    "nenhuma", "fala parecida", "inteira com 60 %", "nunca a inteira", "palavra", "palavra 0,6 s",
  ]

  static func apply(_ rule: String, _ microphone: [Segment], remote: [Segment]) -> [Segment] {
    switch rule {
    case "fala parecida": SimilarSpeechRule.kept(microphone: microphone, remote: remote)
    case "inteira com 60 %":
      EchoTextRule.cleaned(microphone: microphone, remote: remote, ownRun: .max)
    case "nunca a inteira":
      EchoTextRule.cleaned(microphone: microphone, remote: remote, wholeShare: .infinity)
    case "palavra": EchoTextRule.cleaned(microphone: microphone, remote: remote)
    case "palavra 0,6 s":
      EchoTextRule.cleaned(microphone: microphone, remote: remote, tolerance: 0.6)
    default: microphone
    }
  }

  static func saved(_ name: String) throws -> URL {
    try #require(RealPrep.output).appending(path: "41/segmentos/\(name).json")
  }

  static func load(_ name: String) throws -> [Segment] {
    try JSONDecoder().decode([Segment].self, from: Data(contentsOf: try saved(name)))
  }

  static func canceller(_ variant: String) throws -> LocalVQECanceller {
    LocalVQECanceller(
      folder: try RealPrep.echoModels, variant: variant.hasPrefix("v1.2") ? .v12 : .v13)
  }

  struct Score {
    var leaked = 0
    var remoteWords = 0
    var ownHeard = 0
    var ownWords = 0
    var text = RealPrep.Tally()
    var leakage: Double { remoteWords == 0 ? 0 : Double(leaked) / Double(remoteWords) }
    var ownError: Double { ownWords == 0 ? 0 : 1 - Double(ownHeard) / Double(ownWords) }
    mutating func add(_ other: Score) {
      leaked += other.leaked
      remoteWords += other.remoteWords
      ownHeard += other.ownHeard
      ownWords += other.ownWords
      text.errors += other.text.errors
      text.words += other.text.words
    }
  }

  /// O que a transcrição do microfone tem da fala própria e da remota. A fala própria é procurada
  /// nas palavras ditas durante os turnos próprios (com 0,5 s de folga); o resto das palavras é
  /// procurado na fala remota.
  static func score(
    _ segments: [Segment], own: String, turns: [TruthTurn], remote: String
  ) -> Score {
    let words = PrepWords.timed(segments)
    let ownReference = RealParakeetSupport.words(own)
    let remoteReference = RealParakeetSupport.words(remote)
    let during = words.indices.filter { index in
      let middle = (words[index].start + words[index].end) / 2
      return turns.contains { middle >= $0.inicio - 0.5 && middle <= $0.fim + 0.5 }
    }
    let heard = PrepWords.matches(ownReference, during.map { words[$0].text })
    let mine = Set(heard.map { during[$0.1] })
    let rest = words.indices.filter { !mine.contains($0) }.map { words[$0].text }
    var result = Score(
      leaked: PrepWords.matches(remoteReference, rest).count, remoteWords: remoteReference.count,
      ownHeard: heard.count, ownWords: ownReference.count)
    if !own.isEmpty {
      result.text.add(RealParakeetSupport.wer(reference: own, hypothesis: RealPrep.text(segments)))
    }
    return result
  }

  @Test("transcreve o microfone cru e sem eco, e guarda os trechos")
  func segments() async throws {
    let engines = try RealPrep.engines()
    for engine in engines { _ = try await engine.run(try RealPrep.track("filtro/nova-tres")) }
    try FileManager.default.createDirectory(
      at: try Self.saved("x").deletingLastPathComponent(), withIntermediateDirectories: true)
    func keep(_ segments: [Segment], as name: String) throws {
      try JSONEncoder().encode(segments).write(to: try Self.saved(name))
    }
    for engine in engines {
      for set in Self.sets {
        let remoteTrack = try RealPrep.track("eco/\(set)-remota")
        try keep(try await engine.run(remoteTrack), as: "\(set)-remota.\(engine.name)")
        for entry in Self.groups.flatMap(\.cases) {
          let track = try RealPrep.track("eco/\(set)-\(entry)")
          for variant in Self.variants {
            let folder = RealPrep.temporary()
            defer { try? FileManager.default.removeItem(at: folder) }
            var url = track
            if variant != "cru" {
              // A medida é do cancelador: a porta pelo som não entra.
              var preparation = AudioPreparation(
                filter: variant.hasSuffix("+filtro"),
                echoCanceller: try Self.canceller(variant))
              preparation.detectsLeak = { _, _, _ in true }
              let prepared = try await preparation.prepare(
                track: track, reference: remoteTrack, in: folder)
              try #require(prepared.report.echo)
              url = try #require(prepared.url)
              #expect(try TrackReader(url: url).length == TrackReader(url: track).length)
            }
            try keep(try await engine.run(url), as: "\(set)-\(entry).\(engine.name).\(variant)")
          }
          print("Eco · transcrito \(set)-\(entry) \(engine.name)")
        }
      }
    }
  }

  @Test("a saída do LocalVQE não se desloca: com fones, o melhor atraso é zero")
  func alignment() async throws {
    var report = ["| faixa | atraso (amostras) |", "|---|---|"]
    for set in Self.sets {
      let track = try RealPrep.track("eco/\(set)-fones-alt")
      let folder = RealPrep.temporary()
      defer { try? FileManager.default.removeItem(at: folder) }
      let output = folder.appending(path: "saida.caf")
      try await Self.canceller("v1.3").cancel(
        microphone: track, reference: try RealPrep.track("eco/\(set)-remota"), referenceStart: 0,
        to: output)
      let before = try RealPrep.samples(of: track)
      let after = try RealPrep.samples(of: output)
      #expect(before.count == after.count)
      // Correlação cruzada nos primeiros 20 s, com atrasos de até 0,5 s para os dois lados.
      let span = min(before.count, 320_000) - 16_000
      var best = (lag: 0, value: -Float.infinity)
      for lag in -8_000...8_000 {
        var sum: Float = 0
        var index = 8_000
        while index < span {
          sum += before[index] * after[index + lag]
          index += 1
        }
        if sum > best.value { best = (lag, sum) }
      }
      report.append("| \(set)-fones-alt | \(best.lag) |")
      print("Eco · \(report.last!)")
      #expect(abs(best.lag) <= 16)
    }
    try RealPrep.write(report.joined(separator: "\n"), to: "41/atraso.md")
  }

  @Test("vazamento e fala própria, com cada regra pelo texto, com o LocalVQE e com os dois")
  func leakage() async throws {
    var report = [
      "| faixa | motor | microfone | regra | palavras remotas no microfone | fala própria: erro "
        + "| WER do microfone | palavras de eco que a regra vê |",
      "|---|---|---|---|---|---|---|---|",
    ]
    var totals: [String: Score] = [:]
    for engine in ["Ultra", "Apple"] {
      for set in Self.sets {
        let remote = try Self.load("\(set)-remota.\(engine)")
        let remoteText = try RealPrep.reference("eco/\(set)-remota")
        for group in Self.groups {
          for entry in group.cases {
            let name = "eco/\(set)-\(entry)"
            let own = try RealPrep.reference(name).trimmingCharacters(in: .whitespacesAndNewlines)
            let turns = try RealPrep.truth(name)
            for variant in Self.variants {
              let segments = try Self.load("\(set)-\(entry).\(engine).\(variant)")
              let seen = EchoTextRule.leakedWords(microphone: segments, remote: remote)
              for rule in Self.rules {
                let result = Self.score(
                  Self.apply(rule, segments, remote: remote), own: own, turns: turns,
                  remote: remoteText)
                totals["\(engine)|\(group.name)|\(variant)|\(rule)", default: .init()].add(result)
                report.append(
                  "| \(set)-\(entry) | \(engine) | \(variant) | \(rule) "
                    + "| \(RealPrep.percent(result.leakage)) (\(result.leaked)/\(result.remoteWords)) "
                    + "| \(own.isEmpty ? "—" : RealPrep.percent(result.ownError)) "
                    + "| \(own.isEmpty ? "—" : RealPrep.percent(result.text.rate)) "
                    + "| \(rule == "nenhuma" ? String(seen) : "") |")
              }
            }
          }
        }
      }
    }
    report += [
      "",
      "| motor | grupo | microfone | regra | vazamento | fala própria: erro | WER do microfone |",
      "|---|---|---|---|---|---|---|",
    ]
    for engine in ["Ultra", "Apple"] {
      for group in Self.groups {
        for variant in Self.variants {
          for rule in Self.rules {
            let total = totals["\(engine)|\(group.name)|\(variant)|\(rule)"]!
            report.append(
              "| \(engine) | \(group.name) | \(variant) | \(rule) "
                + "| \(RealPrep.percent(total.leakage)) (\(total.leaked)/\(total.remoteWords)) "
                + "| \(total.ownWords == 0 ? "—" : RealPrep.percent(total.ownError)) "
                + "| \(total.ownWords == 0 ? "—" : RealPrep.percent(total.text.rate)) |")
            print("Eco · \(report.last!)")
          }
        }
      }
    }
    try RealPrep.write(report.joined(separator: "\n"), to: "41/vazamento.md")
  }

  @Test("a porta pelo som: quanto de vazamento cada gravação mostra, e quanto custa conferir")
  func gate() async throws {
    var pairs: [(name: String, microphone: URL, reference: URL)] = []
    for set in Self.sets {
      for entry in Self.groups.flatMap(\.cases) {
        pairs.append(
          (
            "\(set)-\(entry)", try RealPrep.track("eco/\(set)-\(entry)"),
            try RealPrep.track("eco/\(set)-remota")
          ))
      }
    }
    if let corpus = RealPrep.folder("TIMBRO_EVAL_AUDIO") {
      for clip in try FileManager.default.contentsOfDirectory(atPath: corpus.path).sorted() {
        let folder = corpus.appending(path: clip, directoryHint: .isDirectory)
        let microphone = folder.appending(path: "microphone.caf")
        guard FileManager.default.fileExists(atPath: microphone.path) else { continue }
        pairs.append(("corpus \(clip)", microphone, folder.appending(path: "meeting.caf")))
      }
    }
    var report = [
      "| gravação | duração (s) | vazamento | tempo (s) | s por s de áudio |",
      "|---|---|---|---|---|",
    ]
    for pair in pairs {
      let seconds = try RealPrep.seconds(of: pair.microphone)
      let start = ContinuousClock.now
      let value = try await EchoLeak.score(microphone: pair.microphone, reference: pair.reference)
      let elapsed = start.duration(to: .now).seconds
      report.append(
        "| \(pair.name) | \(Int(seconds)) "
          + String(format: "| %.4f | %.3f | %.5f |", value, elapsed, elapsed / seconds))
      print("Porta · \(report.last!)")
    }
    try RealPrep.write(report.joined(separator: "\n"), to: "41/porta.md")
  }

  @Test("o custo do LocalVQE por arquivo: RTF e CPU, v1.3 e v1.2 intercalados, três vezes")
  func cost() async throws {
    // Dez minutos: a faixa sobreposta e a remota repetidas.
    let folder = RealPrep.temporary()
    defer { try? FileManager.default.removeItem(at: folder) }
    var tracks: [URL] = []
    for name in ["eco/r-sob-d45", "eco/r-remota"] {
      let samples = try RealPrep.samples(of: try RealPrep.track(name))
      let url = folder.appending(path: "\(tracks.count).caf")
      let writer = try TrackWriter(url: url)
      for _ in 0..<8 { try writer.append(samples: samples) }
      writer.finish()
      tracks.append(url)
    }
    let seconds = try RealPrep.seconds(of: tracks[0])
    var report = [
      "| repetição | modelo | duração (s) | tempo (s) | RTF | CPU (s) | CPU por s de áudio | carga |",
      "|---|---|---|---|---|---|---|---|",
    ]
    for repetition in 1...3 {
      for variant in repetition == 2 ? ["v1.2", "v1.3"] : ["v1.3", "v1.2"] {
        let load = RealPrep.loadAverage()
        let cpu = RealPrep.cpuSeconds()
        let start = ContinuousClock.now
        try await Self.canceller(variant).cancel(
          microphone: tracks[0], reference: tracks[1], referenceStart: 0,
          to: folder.appending(path: "saida-\(variant).caf"))
        let elapsed = start.duration(to: .now).seconds
        let spent = RealPrep.cpuSeconds() - cpu
        report.append(
          "| \(repetition) | \(variant) | \(Int(seconds)) "
            + String(
              format: "| %.2f | %.4f | %.2f | %.4f ", elapsed, elapsed / seconds, spent,
              spent / seconds) + "| \(load) |")
        print("Custo do eco · \(report.last!)")
        try RealPrep.write(report.joined(separator: "\n"), to: "41/custo.md")
      }
    }
  }
}

/// A regra pelo texto como a especificação a descrevia antes do ticket 41: sai a fala inteira do
/// microfone, de pelo menos 3 palavras, que se sobrepõe a uma remota com texto parecido (0,6).
enum SimilarSpeechRule {
  static func kept(microphone: [Segment], remote: [Segment]) -> [Segment] {
    microphone.filter { segment in
      guard segment.text.split(whereSeparator: \.isWhitespace).count >= 3,
        remote.contains(where: { $0.start < segment.end && $0.end > segment.start })
      else { return true }
      let from = segment.start - 1.5
      let to = segment.end + 1
      let heard = remote.filter { $0.start < to && $0.end > from }.map { other in
        guard !other.words.isEmpty else { return other.text }
        return other.words
          .filter { ($0.start + $0.end) / 2 >= from && ($0.start + $0.end) / 2 <= to }
          .map(\.text).joined()
      }.joined(separator: " ")
      return TextSimilarity.score(segment.text, heard) < 0.6
    }
  }
}
