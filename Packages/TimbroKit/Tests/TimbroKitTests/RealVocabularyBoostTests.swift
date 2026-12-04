import FluidAudio
import Foundation
import Testing

@testable import TimbroKit

/// Teste **opcional** da prova de vocabulário do ticket 31: o reforço de termos por CTC do
/// FluidAudio (Approach 2) sobre o Parakeet v3 e o Ultra, em pt-BR. O `make test` não o roda.
///
///     TIMBRO_VOCAB_MODELS=<pasta com parakeet-tdt-0.6b-v3/, parakeet-ultra/ e parakeet-ctc-110m-coreml/>
///     TIMBRO_VOCAB_AUDIO=<pasta das faixas da prova A2: 1voz.caf … 3vozes-ruido.caf e os .txt>
///     TIMBRO_VOCAB_TERMS=<pasta das faixas do docs/evidencias/31/gerar-termos.py>
///     TIMBRO_VOCAB_OUT=<pasta onde gravar a tabela e os textos>
///     TIMBRO_VOCAB_SETTINGS=<nomes dos ajustes, separados por vírgula; sem ela, todos>
///
/// Nunca rede. Só voz sintética: nada de reunião real.
enum VocabularyProbe {
  static let environment = ProcessInfo.processInfo.environment

  static func folder(_ key: String) -> URL? {
    environment[key].map { URL(filePath: $0, directoryHint: .isDirectory) }
  }
  static var isConfigured: Bool {
    folder("TIMBRO_VOCAB_MODELS") != nil && folder("TIMBRO_VOCAB_AUDIO") != nil
      && folder("TIMBRO_VOCAB_TERMS") != nil
  }

  struct Corpus {
    var name: String
    var tracks: [(name: String, audio: URL, reference: String)]
    /// As palavras que o acerto conta.
    var scored: [String]
  }

  struct List {
    var name: String
    var terms: [String]
    /// Todas as palavras da lista, para contar o que entrou sem ter sido dito.
    var words: [String]
  }

  struct Setting {
    var name: String
    var config: VocabularyRescorer.Config?
    var thresholds: VocabularyBoostingSession.Thresholds
  }

  static let settings: [Setting] = [
    Setting(name: "padrão", config: nil, thresholds: .default),
    Setting(name: "cbw-0-sim-0.7", config: nil, thresholds: .init(cbw: 0, minSimilarity: 0.7)),
    Setting(name: "sim-0.65", config: nil, thresholds: .init(minSimilarity: 0.65)),
    Setting(name: "sim-0.75", config: nil, thresholds: .init(minSimilarity: 0.75)),
    Setting(
      name: "sem-resgate", config: .init(spotterRescueEnabled: false), thresholds: .default),
    Setting(name: "termos-curtos", config: .init(shortTermCbwTaperPivot: 5), thresholds: .default),
    Setting(
      name: "sem-resgate-sim-0.65", config: .init(spotterRescueEnabled: false),
      thresholds: .init(minSimilarity: 0.65)),
    Setting(
      name: "sem-resgate-sim-0.7", config: .init(spotterRescueEnabled: false),
      thresholds: .init(minSimilarity: 0.7)),
    Setting(
      name: "sem-resgate-sim-0.75", config: .init(spotterRescueEnabled: false),
      thresholds: .init(minSimilarity: 0.75)),
  ]

  /// `TIMBRO_VOCAB_SETTINGS=a,b` mede só esses ajustes (e a transcrição sem reforço).
  static var chosenSettings: [Setting] {
    guard let names = environment["TIMBRO_VOCAB_SETTINGS"] else { return settings }
    let wanted = Set(names.split(separator: ",").map(String.init))
    return settings.filter { wanted.contains($0.name) }
  }

  static let scriptTerms = [
    "Timbro", "Markdown", "Mac", "Firefox", "Meet", "WhatsApp", "Orbe", "Figma",
  ]
  static let nameTerms = [
    "Araponga", "Supabase", "Thaís Vasconcellos", "Rennan Queiroga", "Grafana", "Kubernetes",
    "Vercel", "Ubiratã", "Quixaba", "FluidAudio", "Xavier Brotas", "Yasmin",
  ]
  /// Na lista, mas ninguém diz: se aparecerem no texto, é falso positivo.
  static let distractors = ["Datadog", "Zendesk", "Itamaracá", "Mercúrio"]

  /// Nomes e produtos que ninguém diz, para uma lista do tamanho de uma lista de verdade.
  static let filler = """
    Alberto Bianca Caetano Danilo Eduarda Fabrício Giovana Heitor Isadora Joaquim Kelvin Larissa
    Murilo Natália Otávio Priscila Rafaela Samuel Tainá Valentina Wesley Yago Zuleide Amazon Slack
    Notion Jira Trello Asana Stripe Shopify Twilio Snowflake Databricks Terraform Ansible Jenkins
    GitLab Bitbucket Cloudflare Sentry Prometheus Redis Postgres MongoDB Elastic Kafka RabbitMQ
    Pipedrive HubSpot Salesforce Looker Metabase Airflow Retool Zapier Webflow Linear Miro Canva
    Loom Mixpanel Amplitude Segment Intercom Freshdesk Pagar.me Iugu
    """.split(whereSeparator: \.isWhitespace).map(String.init)

  static func list(_ name: String, _ terms: [String]) -> List {
    List(
      name: name, terms: terms, words: terms.flatMap { $0.split(separator: " ").map(String.init) })
  }
  static var scriptList: List { list("roteiro", scriptTerms) }
  static var nameList: List { list("nomes", nameTerms + distractors) }
  static var bigScriptList: List { list("roteiro+70", scriptTerms + filler) }
  static var bigNameList: List { list("nomes+70", nameTerms + distractors + filler) }

  static func words(_ text: String) -> [String] {
    RealParakeetSupport.words(text).map {
      $0.folding(options: [.diacriticInsensitive], locale: Locale(identifier: "pt_BR"))
    }
  }

  static func occurrences(of term: String, in haystack: [String]) -> Int {
    let needle = words(term)
    guard !needle.isEmpty, haystack.count >= needle.count else { return 0 }
    return (0...(haystack.count - needle.count))
      .filter { Array(haystack[$0..<$0 + needle.count]) == needle }.count
  }

  struct Tally {
    var errors = 0
    var referenceWords = 0
    var hits = 0
    var spoken = 0
    var excess = 0
    var replacements: [String] = []
    var seconds = 0.0

    var wer: Double { referenceWords == 0 ? 0 : Double(errors) / Double(referenceWords) }

    mutating func merge(_ other: Tally) {
      errors += other.errors
      referenceWords += other.referenceWords
      hits += other.hits
      spoken += other.spoken
      excess += other.excess
      replacements += other.replacements
      seconds += other.seconds
    }

    mutating func add(reference: String, hypothesis: String, scored: [String], list: [String]) {
      let result = RealParakeetSupport.wer(reference: reference, hypothesis: hypothesis)
      errors += result.errors
      referenceWords += result.referenceWords
      let ref = words(reference)
      let hyp = words(hypothesis)
      for term in scored {
        let expected = occurrences(of: term, in: ref)
        spoken += expected
        hits += min(expected, occurrences(of: term, in: hyp))
      }
      for term in list {
        excess += max(0, occurrences(of: term, in: hyp) - occurrences(of: term, in: ref))
      }
    }
  }
}

@Suite(
  "Reforço de vocabulário por CTC com os modelos reais (opcional)",
  .enabled(
    if: VocabularyProbe.isConfigured,
    "defina TIMBRO_VOCAB_MODELS, TIMBRO_VOCAB_AUDIO e TIMBRO_VOCAB_TERMS"))
struct RealVocabularyBoostTests {
  private typealias Probe = VocabularyProbe

  private struct Transcribed {
    var text: String
    var timings: [TokenTiming]
    var samples: [Float]
    var seconds: Double
  }

  @Test("mede o reforço de termos no v3 e no Ultra, com falsos positivos")
  func measure() async throws {
    ModelHub.offlineMode = true
    let models = try #require(Probe.folder("TIMBRO_VOCAB_MODELS"))
    let script = try #require(Probe.folder("TIMBRO_VOCAB_AUDIO"))
    let named = try #require(Probe.folder("TIMBRO_VOCAB_TERMS"))
    let output = Probe.folder("TIMBRO_VOCAB_OUT")
    if let output {
      try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
    }
    func read(_ url: URL) throws -> String { try String(contentsOf: url, encoding: .utf8) }
    let scriptCorpus = Probe.Corpus(
      name: "roteiro",
      tracks: try ["1voz", "1voz-ruido", "3vozes", "3vozes-ruido"].map {
        (
          $0, script.appending(path: "\($0).caf"),
          try read(script.appending(path: $0.hasPrefix("1voz") ? "1voz.txt" : "3vozes.txt"))
        )
      },
      scored: Probe.scriptTerms)
    let namedCorpus = Probe.Corpus(
      name: "nomes",
      tracks: try ["termos-a", "termos-a-ruido", "termos-b", "termos-b-ruido"].map {
        ($0, named.appending(path: "\($0).caf"), try read(named.appending(path: "termos.txt")))
      },
      scored: Probe.nameTerms.flatMap { $0.split(separator: " ").map(String.init) })

    let ctcStart = ContinuousClock.now
    let ctc = try await CtcModels.loadDirect(
      from: models.appending(path: "parakeet-ctc-110m-coreml"))
    let ctcLoad = ctcStart.duration(to: .now).seconds

    var report = ["# Reforço de vocabulário por CTC", "", "CTC carregado em \(f(ctcLoad)) s.", ""]
    for (engine, folder, version) in [
      ("v3", "parakeet-tdt-0.6b-v3", AsrModelVersion.v3), ("ultra", "parakeet-ultra", .ultra),
    ] {
      let manager = AsrManager(config: .default)
      try await manager.loadModels(
        try AsrModels.loadLocal(from: models.appending(path: folder), version: version))
      var transcripts: [String: Transcribed] = [:]
      for corpus in [scriptCorpus, namedCorpus] {
        for track in corpus.tracks {
          let start = ContinuousClock.now
          var state = TdtDecoderState.make(decoderLayers: await manager.decoderLayerCount)
          let result = try await manager.transcribe(track.audio, decoderState: &state)
          transcripts[track.name] = Transcribed(
            text: result.text, timings: result.tokenTimings ?? [],
            samples: try AudioConverter().resampleAudioFile(track.audio),
            seconds: start.duration(to: .now).seconds)
        }
      }

      report.append("## \(engine)")
      report.append("")
      report.append(
        "| ajuste | corpus | lista | WER | termos | falsos positivos | trocas | tempo do reforço |")
      report.append("|---|---|---|---|---|---|---|---|")
      var log: [String] = []
      // "certa": a lista tem os termos ditos; "errada": nada da lista é dito; "grande": os ditos
      // no meio de uns 70 nomes e produtos que ninguém diz.
      let pairs: [(Probe.Corpus, Probe.List, String)] = [
        (scriptCorpus, Probe.scriptList, "certa"), (namedCorpus, Probe.nameList, "certa"),
        (scriptCorpus, Probe.nameList, "errada"), (namedCorpus, Probe.scriptList, "errada"),
        (scriptCorpus, Probe.bigScriptList, "grande"), (namedCorpus, Probe.bigNameList, "grande"),
      ]
      let groups = ["certa", "errada", "grande"]
      var totals: [String: Probe.Tally] = [:]
      for (corpus, list, group) in pairs {
        var base = Probe.Tally()
        for track in corpus.tracks {
          let transcript = try #require(transcripts[track.name])
          base.add(
            reference: track.reference, hypothesis: transcript.text, scored: corpus.scored,
            list: list.words)
          base.seconds += transcript.seconds
          if let output {
            try transcript.text.write(
              to: output.appending(path: "\(engine).base.\(track.name).txt"), atomically: true,
              encoding: .utf8)
          }
        }
        totals["sem reforço·\(group)", default: .init()].merge(base)
        report.append(
          row("sem reforço", corpus.name, list.name, base, scored: group != "errada")
            + " transcrição \(f(base.seconds)) s |")
      }
      for setting in Probe.chosenSettings {
        for (corpus, list, group) in pairs {
          let session = try await VocabularyBoostingSession(
            vocabulary: CustomVocabularyContext(
              terms: list.terms.map { CustomVocabularyTerm(text: $0) }),
            ctcModels: ctc, config: setting.config, thresholds: setting.thresholds)
          var tally = Probe.Tally()
          for track in corpus.tracks {
            let transcript = try #require(transcripts[track.name])
            let start = ContinuousClock.now
            let rescored = await session.rescore(
              text: transcript.text, tokenTimings: transcript.timings,
              audioSamples: transcript.samples)
            tally.seconds += start.duration(to: .now).seconds
            let hypothesis = rescored?.text ?? transcript.text
            tally.add(
              reference: track.reference, hypothesis: hypothesis, scored: corpus.scored,
              list: list.words)
            let applied = (rescored?.replacements ?? []).filter(\.shouldReplace).map {
              "\($0.originalWord) → \($0.replacementWord ?? "?")"
            }
            tally.replacements += applied
            if !applied.isEmpty {
              log.append(
                "\(setting.name) · \(corpus.name)/\(list.name) · \(track.name): "
                  + applied.joined(separator: "; "))
            }
            if let output, group == "certa" {
              try hypothesis.write(
                to: output.appending(path: "\(engine).\(setting.name).\(track.name).txt"),
                atomically: true, encoding: .utf8)
            }
          }
          totals["\(setting.name)·\(group)", default: .init()].merge(tally)
          report.append(
            row(setting.name, corpus.name, list.name, tally, scored: group != "errada")
              + " \(f(tally.seconds)) s |")
        }
      }
      report.append("")
      report.append("As duas faixas de corpus juntas, por tipo de lista:")
      report.append("")
      report.append("| ajuste | lista | WER geral | termos | falsos positivos | trocas | tempo |")
      report.append("|---|---|---|---|---|---|---|")
      for name in ["sem reforço"] + Probe.chosenSettings.map(\.name) {
        for group in groups {
          let total = try #require(totals["\(name)·\(group)"])
          report.append(
            "| \(name) | \(group) | \(f(total.wer * 100)) % "
              + "| \(group == "errada" ? "—" : "\(total.hits)/\(total.spoken)") "
              + "| \(total.excess) | \(total.replacements.count) | \(f(total.seconds)) s |")
        }
      }
      report.append("")
      report.append("Trocas aplicadas:")
      report.append("")
      report.append(contentsOf: log.map { "- \($0)" })
      report.append("")
    }
    let text = report.joined(separator: "\n")
    print(text)
    if let output {
      try text.write(
        to: output.appending(path: "vocabulario.md"), atomically: true, encoding: .utf8)
    }
  }

  private func row(
    _ setting: String, _ corpus: String, _ list: String, _ tally: VocabularyProbe.Tally,
    scored: Bool
  ) -> String {
    let terms = scored ? "\(tally.hits)/\(tally.spoken)" : "—"
    return "| \(setting) | \(corpus) | \(list) | \(f(tally.wer * 100)) % | \(terms) "
      + "| \(tally.excess) | \(tally.replacements.count) |"
  }

  private func f(_ value: Double) -> String { String(format: "%.1f", value) }
}

extension Duration {
  var seconds: Double {
    Double(components.seconds) + Double(components.attoseconds) / 1e18
  }
}
