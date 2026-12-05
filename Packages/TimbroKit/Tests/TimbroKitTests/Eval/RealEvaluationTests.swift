import Foundation
import Testing

@testable import TimbroKit

/// A avaliação de transcrição versionada (ticket 36). É **opcional**: precisa dos modelos no Mac e
/// do corpus sintético, e não roda no `make test`. Quem a roda é o `make eval` e o `make
/// eval-rapido` (`Eval/rodar.sh`), por variáveis de ambiente:
///
///     TIMBRO_EVAL_AUDIO=<corpus gerado por Eval/gerar.py>
///     TIMBRO_EVAL_MODELS=<cache do FluidAudio: parakeet-*, speaker-diarization/>
///     TIMBRO_EVAL_OUT=<pasta do resultados.md e do resultados.json>
///     TIMBRO_EVAL_TEXTS=<pasta dos textos de cada motor, fora do git>           (opcional)
///     TIMBRO_EVAL_MODE=completo|rapido                                          (completo)
///     TIMBRO_EVAL_ENGINES=<ids separados por vírgula>                            (todos)
///     TIMBRO_EVAL_SETS=<conjuntos ou clipes separados por vírgula>               (todos)
///     TIMBRO_EVAL_VARIANTS=<preparos separados por vírgula>                      (cru)
///     TIMBRO_EVAL_REPEATS=<n>                                                    (3; rápido: 1)
///     TIMBRO_EVAL_FLOORS=<Eval/pisos.json>, no modo rápido
///     TIMBRO_EVAL_WRITE_FLOORS=1              regrava os pisos a partir desta rodada
///
/// Nunca rede: os pesos são lidos do cache por atalhos, e a nuvem não entra.
private enum RealEval {
  static let environment = ProcessInfo.processInfo.environment

  static func folder(_ key: String) -> URL? {
    environment[key].map { URL(filePath: $0, directoryHint: .isDirectory) }
  }

  static func list(_ key: String) -> [String]? {
    environment[key].map {
      $0.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
    }
  }

  static var corpus: URL? { folder("TIMBRO_EVAL_AUDIO") }
  static var models: URL? { folder("TIMBRO_EVAL_MODELS") }
  static var output: URL? { folder("TIMBRO_EVAL_OUT") }
  static var isConfigured: Bool { corpus != nil && models != nil && output != nil }
  static var isQuick: Bool { environment["TIMBRO_EVAL_MODE"] == "rapido" }
  static var repeats: Int {
    environment["TIMBRO_EVAL_REPEATS"].flatMap(Int.init) ?? (isQuick ? 1 : 3)
  }

  static func load() -> Double {
    var loads = [Double](repeating: 0, count: 3)
    return getloadavg(&loads, 3) == 3 ? loads[0] : 0
  }

  static func system(_ name: String) -> String {
    var size = 0
    sysctlbyname(name, nil, &size, nil, 0)
    var bytes = [CChar](repeating: 0, count: max(size, 1))
    sysctlbyname(name, &bytes, &size, nil, 0)
    return String(decoding: bytes.prefix { $0 != 0 }.map(UInt8.init), as: UTF8.self)
  }

  static func machine() -> String {
    let memory = ProcessInfo.processInfo.physicalMemory / 1_073_741_824
    return "\(system("machdep.cpu.brand_string")), \(memory) GB"
  }

  static func seconds(_ duration: Duration) -> Double {
    Double(duration.components.seconds) + Double(duration.components.attoseconds) / 1e18
  }
}

@Suite(
  "Avaliação de transcrição com os motores reais (opcional)",
  .enabled(
    if: RealEval.isConfigured, "use make eval ou make eval-rapido"),
  .serialized)
struct RealEvaluationTests {
  @Test("mede os motores no corpus sintético")
  func evaluate() async throws {
    let corpus = try #require(RealEval.corpus)
    let output = try #require(RealEval.output)
    let texts = RealEval.folder("TIMBRO_EVAL_TEXTS")
    let scratch = FileManager.default.temporaryDirectory.appending(
      path: "timbro-eval-\(UUID().uuidString)", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: scratch) }

    let models = try #require(RealEval.models)
    var engines = try EvalEngines.all(models: models, scratch: scratch)
    if let wanted = RealEval.list("TIMBRO_EVAL_ENGINES") {
      engines = engines.filter { wanted.contains($0.id) }
      try #require(engines.count == wanted.count, "motor desconhecido em TIMBRO_EVAL_ENGINES")
    }
    var preparations = EvalPreparations.all
    let wantedVariants = RealEval.list("TIMBRO_EVAL_VARIANTS") ?? ["cru"]
    preparations = preparations.filter { wantedVariants.contains($0.name) }
    try #require(
      preparations.count == wantedVariants.count, "preparo desconhecido em TIMBRO_EVAL_VARIANTS")
    var clips = try EvalClip.load(from: corpus)
    if RealEval.isQuick { clips = clips.filter(\.rapido) }
    if let wanted = RealEval.list("TIMBRO_EVAL_SETS") {
      clips = clips.filter { wanted.contains($0.conjunto) || wanted.contains($0.clipe) }
    }
    try #require(!clips.isEmpty, "nenhum clipe em \(corpus.path); rode Eval/gerar.py")
    let diarizer = try EvalEngines.diarizer(from: models, in: scratch)

    // A primeira vez de cada motor compila e aquece os modelos: fica fora da conta.
    let shortest = try #require(clips.min { $0.duracao < $1.duracao })
    for engine in engines {
      _ = try await engine.run(shortest.url(.meeting), engine.usesTerms ? shortest.lista : [])
    }
    _ = try await diarizer.diarize(track: shortest.url(.meeting))

    var run = EvalRun(
      data: Date.now.formatted(.iso8601.year().month().day()), maquina: RealEval.machine(),
      macos: ProcessInfo.processInfo.operatingSystemVersionString,
      modo: RealEval.isQuick ? "rapido" : "completo", repeticoes: RealEval.repeats,
      motores: Dictionary(uniqueKeysWithValues: engines.map { ($0.id, $0.name) }),
      preparos: preparations.map(\.name), linhas: [], vozes: [:])

    for (clipIndex, clip) in clips.enumerated() {
      for preparation in preparations {
        let folder = scratch.appending(
          path: "\(clip.clipe)-\(preparation.name)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let tracks = EvalTracks(microphone: clip.url(.microphone), meeting: clip.url(.meeting))
        var started = ContinuousClock.now
        let prepared = try await preparation.prepare(tracks, into: folder)
        let preparing = RealEval.seconds(started.duration(to: .now))

        started = ContinuousClock.now
        let voiceTrack =
          prepared.diarizesPrepared ? prepared.meeting.url : tracks.meeting
        var turns: [VoiceTurn] = []
        if let voiceTrack {
          turns = try await diarizer.diarize(track: voiceTrack)
          if prepared.diarizesPrepared {
            turns = prepared.meeting.restore(
              turns.map { Segment(start: $0.start, end: $0.end, text: $0.group) }
            ).map { VoiceTurn(group: $0.text, start: $0.start, end: $0.end) }
          }
        }
        run.vozes["\(clip.clipe) (\(preparation.name))"] = RealEval.seconds(
          started.duration(to: .now))

        var heard: [String: [EvalTrack: [Segment]]] = [:]
        var seconds: [String: [Double]] = [:]
        var rates: [String: [Double]] = [:]
        var loads: [String: [Double]] = [:]
        for repetition in 0..<RealEval.repeats {
          // A ordem se inverte a cada repetição e a cada clipe, para a carga da máquina não pesar
          // sempre no mesmo motor.
          let order = (repetition + clipIndex).isMultiple(of: 2) ? engines : engines.reversed()
          for engine in order {
            loads[engine.id, default: []].append(RealEval.load())
            let terms = engine.usesTerms ? clip.lista : []
            let start = ContinuousClock.now
            var segments: [EvalTrack: [Segment]] = [:]
            for track in EvalTrack.allCases {
              let input = prepared[track]
              if let url = input.url {
                segments[track] = input.restore(try await engine.run(url, terms))
              } else {
                segments[track] = []
              }
            }
            segments = prepared.finish(segments)
            seconds[engine.id, default: []].append(
              preparing + RealEval.seconds(start.duration(to: .now)))
            rates[engine.id, default: []].append(
              EvalTrack.allCases.map { track in
                EvalWER.score(
                  reference: clip.reference(track), hypothesis: Self.text(segments[track]))
              }.reduce(EvalWER(), +).rate)
            if repetition == 0 { heard[engine.id] = segments }
          }
        }

        for engine in engines {
          let segments = try #require(heard[engine.id])
          var terms = EvalTermTally()
          for track in EvalTrack.allCases {
            terms.add(
              reference: clip.reference(track), hypothesis: Self.text(segments[track]),
              terms: clip.termos, list: clip.lista)
          }
          let row = EvalRow(
            preparo: preparation.name, motor: engine.id, conjunto: clip.conjunto, clipe: clip.clipe,
            duracao: clip.duracao,
            microfone: .score(
              reference: clip.reference(.microphone), hypothesis: Self.text(segments[.microphone])),
            reuniao: .score(
              reference: clip.reference(.meeting), hypothesis: Self.text(segments[.meeting])),
            termos: terms,
            falas: clip.falas.isEmpty
              ? nil : EvalSpeakerScore(truth: clip.falas, document: Self.document(segments, turns)),
            segundos: seconds[engine.id] ?? [], werPorRepeticao: rates[engine.id] ?? [],
            carga: loads[engine.id] ?? [])
          run.linhas.append(row)
          print(
            "Avaliação · \(clip.clipe) · \(preparation.name) · \(engine.id): WER "
              + "\(EvalReport.percent(row.total.rate)), termos \(row.termos.hits)/\(row.termos.spoken), "
              + "voz \(row.falas.map { "\($0.rightVoice)/\($0.turns)" } ?? "—"), "
              + String(format: "%.1f s", row.medianaSegundos))
          if let texts {
            try Self.save(
              segments, turns: turns, to: texts, preparation.name, engine.id, clip.clipe)
          }
        }
        // O que já mediu não se perde se a rodada cair no meio.
        try Self.write(run, to: output)
      }
    }

    let floorsFile = RealEval.environment["TIMBRO_EVAL_FLOORS"].map { URL(filePath: $0) }
    if let floorsFile, RealEval.environment["TIMBRO_EVAL_WRITE_FLOORS"] == "1" {
      let encoder = JSONEncoder()
      encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
      try encoder.encode(EvalFloors.derived(from: run.linhas)).write(to: floorsFile)
      print("Avaliação · pisos regravados em \(floorsFile.path)")
    } else if RealEval.isQuick, let floorsFile {
      let floors = try JSONDecoder().decode(EvalFloors.self, from: Data(contentsOf: floorsFile))
      let violations = floors.violations(in: run.linhas)
      for violation in violations { print("Avaliação · piso furado · \(violation)") }
      #expect(violations.isEmpty, "\(violations.joined(separator: "\n"))")
    }
    print("Avaliação · tabela em \(output.appending(path: "resultados.md").path)")
  }

  private static func text(_ segments: [Segment]?) -> String {
    (segments ?? []).map(\.text).joined(separator: " ")
  }

  private static func document(_ segments: [EvalTrack: [Segment]], _ turns: [VoiceTurn])
    -> SessionDocument
  {
    let meeting = segments[.meeting] ?? []
    return DocumentBuilder.build(
      sessionID: UUID(), title: "Avaliação", startedAt: Date(timeIntervalSince1970: 0),
      duration: 0, sourceLabel: "Avaliação", microphone: segments[.microphone] ?? [],
      remote: meeting.isEmpty ? nil : meeting, turns: turns, microphoneGaps: [], remoteGaps: [],
      userName: nil)
  }

  private static func write(_ run: EvalRun, to folder: URL) throws {
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    try encoder.encode(run).write(to: folder.appending(path: "resultados.json"))
    try EvalReport.markdown(run).write(
      to: folder.appending(path: "resultados.md"), atomically: true, encoding: .utf8)
  }

  /// Os trechos e o texto de cada faixa, para estudar os erros (ficam fora do git).
  private static func save(
    _ segments: [EvalTrack: [Segment]], turns: [VoiceTurn], to folder: URL, _ preparation: String,
    _ engine: String, _ clip: String
  ) throws {
    let target = folder.appending(path: "\(preparation)/\(engine)", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    for track in EvalTrack.allCases {
      try encoder.encode(segments[track] ?? []).write(
        to: target.appending(path: "\(clip).\(track.rawValue).json"))
      try (text(segments[track]) + "\n").write(
        to: target.appending(path: "\(clip).\(track.rawValue).txt"), atomically: true,
        encoding: .utf8)
    }
    try encoder.encode(turns).write(to: target.appending(path: "\(clip).vozes.json"))
  }
}
