import Foundation
import Testing

@testable import TimbroKit

/// A medida do "ouvido como" (ticket 37), sobre os textos que a avaliação salvou: que grafias erradas
/// cada motor escreve, quanto um apelido aprendido numa voz recupera noutra e quantas trocas indevidas
/// saem num texto sem os termos. **Opcional**: só roda com `TIMBRO_ALIAS_SAIDAS`.
///
///     TIMBRO_ALIAS_SAIDAS=~/TimbroProvas/36/saidas/cru
///     TIMBRO_ALIAS_CORPUS=~/TimbroProvas/36
///     TIMBRO_ALIAS_TEXT=<arquivo com muito texto sem os termos>
///     TIMBRO_ALIAS_OUT=<arquivo .md>
private enum Study {
  static let environment = ProcessInfo.processInfo.environment
  static var outputs: URL? { environment["TIMBRO_ALIAS_SAIDAS"].map { URL(filePath: $0) } }
}

@MainActor
@Suite("Estudo dos apelidos (opcional)", .enabled(if: Study.outputs != nil), .serialized)
struct TermAliasStudyTests {
  static let engines = ["apple", "apple-vivo", "v3", "ultra", "ultra-termos"]
  static let voiceSets = ["termos-a", "termos-b", "termos-c"]

  private struct Clip {
    var truth: EvalClip
    /// motor → faixa → texto ouvido
    var heard: [String: [EvalTrack: String]]
  }

  private static func clips() throws -> [String: Clip] {
    let outputs = try #require(Study.outputs)
    let corpus = URL(
      filePath: try #require(Study.environment["TIMBRO_ALIAS_CORPUS"]), directoryHint: .isDirectory)
    var clips: [String: Clip] = [:]
    for truth in try EvalClip.load(from: corpus) {
      var heard: [String: [EvalTrack: String]] = [:]
      for engine in engines {
        var tracks: [EvalTrack: String] = [:]
        for track in EvalTrack.allCases {
          let url = outputs.appending(path: "\(engine)/\(truth.clipe).\(track.rawValue).txt")
          if let text = try? String(contentsOf: url, encoding: .utf8) { tracks[track] = text }
        }
        if tracks.count == 2 { heard[engine] = tracks }
      }
      if !heard.isEmpty { clips[truth.clipe] = Clip(truth: truth, heard: heard) }
    }
    return clips
  }

  // MARK: Aprender

  private struct Word {
    var text: String
    var range: Range<String.Index>
  }

  private static func words(_ text: String) -> [Word] {
    var words: [Word] = []
    var start: String.Index?
    var index = text.startIndex
    while index < text.endIndex {
      if text[index].isLetter || text[index].isNumber {
        if start == nil { start = index }
      } else if let from = start {
        words.append(Word(text: text[from..<index].lowercased(), range: from..<index))
        start = nil
      }
      index = text.index(after: index)
    }
    if let from = start {
      words.append(Word(text: text[from...].lowercased(), range: from..<text.endIndex))
    }
    return words
  }

  /// Para cada palavra da referência, a palavra da hipótese que casou exata com ela, se casou.
  private static func exactMatches(_ reference: [Word], _ hypothesis: [Word]) -> [Int: Int] {
    let n = reference.count
    let m = hypothesis.count
    guard n > 0, m > 0 else { return [:] }
    let width = m + 1
    var cost = [Int32](repeating: 0, count: (n + 1) * width)
    for i in 0...n { cost[i * width] = Int32(i) }
    for j in 0...m { cost[j] = Int32(j) }
    for i in 1...n {
      for j in 1...m {
        let same: Int32 = reference[i - 1].text == hypothesis[j - 1].text ? 0 : 1
        cost[i * width + j] = min(
          cost[(i - 1) * width + j - 1] + same, cost[(i - 1) * width + j] + 1,
          cost[i * width + j - 1] + 1)
      }
    }
    var matches: [Int: Int] = [:]
    var i = n
    var j = m
    while i > 0 && j > 0 {
      let same: Int32 = reference[i - 1].text == hypothesis[j - 1].text ? 0 : 1
      if cost[i * width + j] == cost[(i - 1) * width + j - 1] + same {
        if same == 0 { matches[i - 1] = j - 1 }
        i -= 1
        j -= 1
      } else if cost[i * width + j] == cost[(i - 1) * width + j] + 1 {
        i -= 1
      } else {
        j -= 1
      }
    }
    return matches
  }

  struct Spelling: Hashable {
    var term: String
    var heard: String
  }

  /// As grafias erradas de cada termo: o que a hipótese pôs entre as duas palavras vizinhas dele,
  /// quando as duas saíram certas. É o que a pessoa copiaria para o "ouvido como".
  private static func wrongSpellings(reference: String, hypothesis: String, terms: [String])
    -> (spellings: [Spelling], occurrences: Int, unclear: Int)
  {
    let ref = words(reference)
    let hyp = words(hypothesis)
    let matches = exactMatches(ref, hyp)
    var found: [Spelling] = []
    var occurrences = 0
    var unclear = 0
    for term in terms {
      let parts = EvalNormalizer.plainWords(term)
      guard !parts.isEmpty, parts.count <= ref.count else { continue }
      for i in 0...(ref.count - parts.count)
      where ref[i..<i + parts.count].map(\.text) == parts {
        occurrences += 1
        let end = i + parts.count
        let before = i == 0 ? -1 : matches[i - 1]
        let after = end == ref.count ? hyp.count : matches[end]
        guard let before, let after, after > before else {
          unclear += 1
          continue
        }
        let between = (before + 1)..<after
        guard !between.isEmpty, between.count <= parts.count + 2 else {
          unclear += 1
          continue
        }
        let heard = String(
          hypothesis[
            hyp[between.lowerBound].range
              .lowerBound..<hyp[between.upperBound - 1].range
              .upperBound])
        if hyp[between].map(\.text) != parts { found.append(Spelling(term: term, heard: heard)) }
      }
    }
    return (found, occurrences, unclear)
  }

  private static func learn(from names: [String], engine: String, clips: [String: Clip])
    -> [Spelling]
  {
    var seen: Set<String> = []
    var result: [Spelling] = []
    for name in names {
      guard let clip = clips[name], let heard = clip.heard[engine] else { continue }
      for track in EvalTrack.allCases {
        for spelling in wrongSpellings(
          reference: clip.truth.reference(track), hypothesis: heard[track] ?? "",
          terms: clip.truth.termos
        ).spellings where seen.insert(spelling.heard.lowercased()).inserted {
          result.append(spelling)
        }
      }
    }
    return result
  }

  // MARK: Medir

  private static func score(
    _ clips: [Clip], engine: String, replacing: (String) -> (text: String, count: Int)
  ) -> (
    before: EvalWER, after: EvalWER, termsBefore: EvalTermTally, termsAfter: EvalTermTally,
    replaced: Int
  ) {
    var before = EvalWER()
    var after = EvalWER()
    var termsBefore = EvalTermTally()
    var termsAfter = EvalTermTally()
    var replaced = 0
    for clip in clips {
      guard let heard = clip.heard[engine] else { continue }
      for track in EvalTrack.allCases {
        let reference = clip.truth.reference(track)
        let text = heard[track] ?? ""
        let fixed = replacing(text)
        replaced += fixed.count
        before = before + .score(reference: reference, hypothesis: text)
        after = after + .score(reference: reference, hypothesis: fixed.text)
        termsBefore.add(
          reference: reference, hypothesis: text, terms: clip.truth.termos, list: clip.truth.lista)
        termsAfter.add(
          reference: reference, hypothesis: fixed.text, terms: clip.truth.termos,
          list: clip.truth.lista)
      }
    }
    return (before, after, termsBefore, termsAfter, replaced)
  }

  /// A lista como a pessoa a escreveria: cada termo com as grafias aprendidas para ele. Sem a regra,
  /// uma palavra comum sozinha também troca: é a medida que justificou a regra.
  private static func corrector(_ learned: [Spelling], list: [String], rule: Bool) -> TermAliases {
    var heard: [String: [String]] = [:]
    for spelling in learned { heard[spelling.term, default: []].append(spelling.heard) }
    let extra = heard.keys.filter { !list.contains($0) }.sorted()
    return TermAliases(
      terms: (list + extra).map { PreferredTerm(term: $0, heardAs: heard[$0] ?? []) }
    ) {
      rule && SystemDictionary.isCommonWord($0, language: Locale(identifier: "pt-BR"))
    }
  }

  private static func replaced(_ rules: TermAliases, _ text: String) -> (
    text: String, count: Int, changes: [String]
  ) {
    let result = rules.apply(to: text)
    return (
      result.text, result.replacements.count,
      result.replacements.map { "\($0.heard) → \($0.term)" }
    )
  }

  @Test("grafias erradas, ganho cruzado de voz e trocas indevidas")
  func study() throws {
    let clips = try Self.clips()
    let withTerms = Self.voiceSets.compactMap { clips[$0] }
    try #require(withTerms.count == 3, "faltam os clipes de termos; rode make eval antes")
    var lines: [String] = []

    lines += ["## Termos certos por motor, com a lista (todos os clipes com termos)", ""]
    lines += ["| motor | termos certos | ocorrências | WER |", "|---|---|---|---|"]
    for engine in Self.engines {
      var tally = EvalTermTally()
      var wer = EvalWER()
      for clip in clips.values.sorted(by: { $0.truth.clipe < $1.truth.clipe }) {
        guard let heard = clip.heard[engine] else { continue }
        for track in EvalTrack.allCases {
          tally.add(
            reference: clip.truth.reference(track), hypothesis: heard[track] ?? "",
            terms: clip.truth.termos, list: clip.truth.lista)
          wer = wer + .score(reference: clip.truth.reference(track), hypothesis: heard[track] ?? "")
        }
      }
      lines.append(
        "| \(engine) | \(tally.hits) | \(tally.spoken) | \(EvalReport.percent(wer.rate)) |")
    }

    lines += ["", "## Grafias erradas nos três clipes de termos (cada uma com quantas vezes)", ""]
    for engine in Self.engines {
      var counts: [Spelling: Int] = [:]
      var unclear = 0
      for clip in withTerms {
        guard let heard = clip.heard[engine] else { continue }
        for track in EvalTrack.allCases {
          let found = Self.wrongSpellings(
            reference: clip.truth.reference(track), hypothesis: heard[track] ?? "",
            terms: clip.truth.termos)
          for spelling in found.spellings { counts[spelling, default: 0] += 1 }
          unclear += found.unclear
        }
      }
      let described = counts.sorted { ($0.key.term, $0.key.heard) < ($1.key.term, $1.key.heard) }
        .map { "\($0.key.term) ← \($0.key.heard)\($0.value > 1 ? " (\($0.value)×)" : "")" }
      lines.append(
        "- **\(engine)** (\(unclear) ocorrências sem vizinhas certas): "
          + described.joined(separator: "; "))
    }

    // O pior caso: todos os apelidos de todos os motores, numa lista só.
    var every: [Spelling] = []
    var seen: Set<String> = []
    for engine in Self.engines {
      for spelling in Self.learn(from: Self.voiceSets, engine: engine, clips: clips)
      where seen.insert(spelling.heard.lowercased()).inserted {
        every.append(spelling)
      }
    }
    func name(_ rule: Bool) -> String { rule ? "com a regra da palavra comum" : "sem a regra" }
    for rule in [false, true] {
      lines += [
        "", "## Aprender numa voz, aplicar noutra · \(name(rule))", "",
        "| motor | treino → teste | apelidos | termos antes | termos depois | WER antes | WER depois | trocas | sobra antes → depois |",
        "|---|---|---|---|---|---|---|---|---|",
      ]
      let rotations: [(String, [String], [String])] = [
        ("2 vozes → a 3ª (média das 3 voltas)", [], []), ("1 voz → as outras 2 (3 voltas)", [], []),
      ]
      for engine in Self.engines {
        for (index, rotation) in rotations.enumerated() {
          var before = EvalWER()
          var after = EvalWER()
          var termsBefore = EvalTermTally()
          var termsAfter = EvalTermTally()
          var replaced = 0
          var aliases = 0
          for voice in Self.voiceSets {
            let others = Self.voiceSets.filter { $0 != voice }
            let training = index == 0 ? others : [voice]
            let testing = index == 0 ? [voice] : others
            let learned = Self.learn(from: training, engine: engine, clips: clips)
            aliases += learned.count
            let rules = Self.corrector(learned, list: clips[voice]!.truth.lista, rule: rule)
            let result = Self.score(testing.compactMap { clips[$0] }, engine: engine) {
              let fixed = Self.replaced(rules, $0)
              return (fixed.text, fixed.count)
            }
            before = before + result.before
            after = after + result.after
            termsBefore = termsBefore + result.termsBefore
            termsAfter = termsAfter + result.termsAfter
            replaced += result.replaced
          }
          lines.append(
            "| \(engine) | \(rotation.0) | \(aliases / 3) | \(termsBefore.hits)/\(termsBefore.spoken) "
              + "| \(termsAfter.hits)/\(termsAfter.spoken) | \(EvalReport.percent(before.rate)) "
              + "| \(EvalReport.percent(after.rate)) | \(replaced) | \(termsBefore.excess) → \(termsAfter.excess) |"
          )
        }
      }

      let list = clips[Self.voiceSets[0]]!.truth.lista
      let rules = Self.corrector(every, list: list, rule: rule)
      lines += [
        "",
        "## Trocas indevidas, com os \(every.count) apelidos de todos os motores juntos · \(name(rule))",
        "",
      ]
      if let path = Study.environment["TIMBRO_ALIAS_TEXT"] {
        let text = try String(contentsOfFile: path, encoding: .utf8)
        let result = Self.replaced(rules, text)
        let count = text.split(whereSeparator: \.isWhitespace).count
        lines.append(
          "- Texto sem os termos (documentação do projeto, \(count) palavras): **\(result.count)** trocas."
        )
        for change in result.changes.prefix(40) { lines.append("  - \(change)") }
      }
      var references = 0
      var referenceWords = 0
      var indevidas: [String] = []
      for clip in clips.values.sorted(by: { $0.truth.clipe < $1.truth.clipe }) {
        for track in EvalTrack.allCases {
          let reference = clip.truth.reference(track)
          let result = Self.replaced(rules, reference)
          references += result.count
          referenceWords += reference.split(whereSeparator: \.isWhitespace).count
          indevidas += result.changes.map { "\(clip.truth.clipe) (referência): \($0)" }
        }
      }
      lines.append(
        "- Referências de todos os clipes (\(referenceWords) palavras): **\(references)** trocas.")
      var excess = 0
      var heardReplacements = 0
      for engine in Self.engines {
        for clip in clips.values.sorted(by: { $0.truth.clipe < $1.truth.clipe }) {
          guard let heard = clip.heard[engine] else { continue }
          for track in EvalTrack.allCases {
            let text = heard[track] ?? ""
            let result = Self.replaced(rules, text)
            heardReplacements += result.count
            // Indevida: o termo entrou mais vezes do que foi dito.
            var before = EvalTermTally()
            var after = EvalTermTally()
            let reference = clip.truth.reference(track)
            before.add(
              reference: reference, hypothesis: text, terms: clip.truth.termos,
              list: clip.truth.lista
            )
            after.add(
              reference: reference, hypothesis: result.text, terms: clip.truth.termos,
              list: clip.truth.lista)
            if after.excess > before.excess {
              excess += after.excess - before.excess
              indevidas.append(
                "\(engine) · \(clip.truth.clipe) · \(track.rawValue): \(result.changes.joined(separator: "; "))"
              )
            }
          }
        }
      }
      lines.append(
        "- Textos ouvidos de todos os motores e clipes: \(heardReplacements) trocas, **\(excess)** palavras de termo que entraram sem ter sido ditas."
      )
      for line in indevidas.prefix(60) { lines.append("  - \(line)") }
      if rule {
        let refused = rules.ignored.filter { $0.reason == .commonWord }.map(\.alias).sorted()
        lines.append("- Grafias que a regra recusou: \(refused.joined(separator: ", ")).")
      }
    }

    lines += ["", "## Os apelidos usados no pior caso", "", "```text"]
    let grouped = Dictionary(grouping: every, by: \.term)
    for term in grouped.keys.sorted() {
      lines.append(
        "\(term) (ouvido como \(grouped[term]!.map(\.heard).sorted().joined(separator: ", ")))")
    }
    lines += ["```"]

    let output = try #require(Study.environment["TIMBRO_ALIAS_OUT"])
    try (lines.joined(separator: "\n") + "\n").write(
      toFile: output, atomically: true, encoding: .utf8)
  }
}
