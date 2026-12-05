import AVFoundation
import Foundation
import Testing

@testable import TimbroKit

/// Teste **opcional** do ticket 43, com os motores reais por arquivo: quanto cada um leva por hora
/// de áudio e o que se mantém ao refazer o texto sobre as vozes já separadas. O `make test` não o
/// roda: ele precisa dos pesos e das faixas sintéticas, que não vão para o git.
///
///     TIMBRO_RETRANSCRIBE_MODELS=<pasta com parakeet-tdt-0.6b-v3/, parakeet-ultra/, parakeet-ctc-110m-coreml/ e speaker-diarization/>
///     TIMBRO_RETRANSCRIBE_AUDIO=<~/TimbroProvas/A2/sintetico>
///     TIMBRO_RETRANSCRIBE_LONG=<~/TimbroProvas/33>          (opcional, faixas de 30 min)
///     TIMBRO_RETRANSCRIBE_OUT=<pasta onde gravar as tabelas> (opcional)
///     TIMBRO_RETRANSCRIBE_REPS=3
///
///     swift test -c release -Xswiftc -enable-testing --filter RealRetranscription
///
/// Os pesos são lidos por atalhos numa pasta temporária: nada é baixado, escrito nem apagado na
/// pasta deles. Nunca rede.
private enum Probe {
  static let environment = ProcessInfo.processInfo.environment

  static func folder(_ key: String) -> URL? {
    environment[key].map { URL(filePath: $0, directoryHint: .isDirectory) }
  }
  static var models: URL? { folder("TIMBRO_RETRANSCRIBE_MODELS") }
  static var audio: URL? { folder("TIMBRO_RETRANSCRIBE_AUDIO") }
  static var long: URL? { folder("TIMBRO_RETRANSCRIBE_LONG") }
  static var output: URL? { folder("TIMBRO_RETRANSCRIBE_OUT") }
  static var isConfigured: Bool { models != nil && audio != nil }
  static var repetitions: Int { environment["TIMBRO_RETRANSCRIBE_REPS"].flatMap(Int.init) ?? 3 }
  static let language = Locale(identifier: "pt-BR")

  enum Engine: String, CaseIterable {
    case apple, v3, ultra, ultraTerms
    var label: String {
      switch self {
      case .apple: "Apple (arquivo)"
      case .v3: "Parakeet v3"
      case .ultra: "Parakeet Ultra"
      case .ultraTerms: "Parakeet Ultra com 8 termos"
      }
    }
  }

  static func links(_ names: [String]) throws -> URL {
    let source = try #require(models)
    let target = FileManager.default.temporaryDirectory.appending(
      path: "timbro-t43-\(UUID().uuidString)/Modelos", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
    for name in names {
      try FileManager.default.createSymbolicLink(
        at: target.appending(path: name), withDestinationURL: source.appending(path: name))
    }
    return target
  }

  static func parakeetModels(_ version: ParakeetVersion) throws -> ParakeetModels {
    let probe = ParakeetModels(directory: URL(filePath: "/"))
    let parts: [ParakeetModels.Part] = version == .v3 ? [.v3] : [.ultra, .vocabulary]
    let directory = try links(parts.map { probe.folder(of: $0).lastPathComponent })
    let result = ParakeetModels(directory: directory)
    try #require(result.currentVersion == version, "os pesos não estão no lugar")
    return result
  }

  static func diarizer() throws -> FluidAudioDiarizer {
    let models = DiarizationModels(directory: try links(["speaker-diarization"]))
    try #require(models.isInstalled, "o modelo de vozes não está no lugar")
    return FluidAudioDiarizer(models: models)
  }

  static func transcribe(_ url: URL, with engine: Engine) async throws -> [Segment] {
    let transcriber: any Transcriber
    var terms: [String] = []
    switch engine {
    case .apple: transcriber = AppleSpeechTranscriber()
    case .v3: transcriber = ParakeetTranscriber(models: try parakeetModels(.v3))
    case .ultra: transcriber = ParakeetTranscriber(models: try parakeetModels(.ultra))
    case .ultraTerms:
      transcriber = ParakeetTranscriber(models: try parakeetModels(.ultra))
      terms = VocabularyProbe.scriptTerms
    }
    return try await transcriber.transcribe(
      track: url, language: language, vocabulary: terms, progress: { _ in })
  }

  static func duration(of url: URL) throws -> Double {
    let file = try AVAudioFile(forReading: url)
    return Double(file.length) / file.fileFormat.sampleRate
  }

  static func loadAverage() -> String {
    var loads = [Double](repeating: 0, count: 3)
    guard getloadavg(&loads, 3) == 3 else { return "?" }
    return String(format: "%.1f", loads[0])
  }

  static func seconds(_ body: () async throws -> Void) async rethrows -> Double {
    let started = ContinuousClock.now
    try await body()
    let elapsed = ContinuousClock.now - started
    return Double(elapsed.components.seconds) + Double(elapsed.components.attoseconds) / 1e18
  }

  static func write(_ lines: [String], to name: String) throws {
    for line in lines { print("T43 | \(line)") }
    guard let output else { return }
    try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
    try (lines.joined(separator: "\n") + "\n").write(
      to: output.appending(path: name), atomically: true, encoding: .utf8)
  }
}

// MARK: Verdade e medida de quem falou

private struct Truth: Decodable {
  let pessoa: String
  let inicio: Double
  let fim: Double
}

/// Uma palavra do motor, no meio do intervalo dela, com quem a disse de verdade.
private struct Word {
  let middle: Double
  let truth: String
}

private enum Attribution43 {
  static func truth(of track: URL) throws -> [Truth] {
    let name = track.deletingPathExtension().lastPathComponent
    let url = track.deletingLastPathComponent().appending(path: "\(name).verdade.json")
    return try JSONDecoder().decode([Truth].self, from: Data(contentsOf: url))
  }

  static func words(of segments: [Segment], truth: [Truth]) -> [Word] {
    segments.flatMap { segment -> [(Double, Double)] in
      segment.words.isEmpty
        ? [(segment.start, segment.end)] : segment.words.map { ($0.start, $0.end) }
    }.compactMap { start, end in
      let middle = (start + end) / 2
      guard let turn = truth.first(where: { $0.inicio <= middle && middle <= $0.fim }) else {
        return nil
      }
      return Word(middle: middle, truth: turn.pessoa)
    }
  }

  /// Quem o documento diz que falou naquele instante.
  static func speaker(at time: Double, in document: SessionDocument) -> SpeakerID? {
    let inside = document.utterances.first { $0.start - 0.05 <= time && time <= $0.end + 0.05 }
    return inside?.speakerID
  }

  /// O nome que cada falante do documento merece: a pessoa que mais disse palavras nas falas dele.
  static func majority(of document: SessionDocument, words: [Word]) -> [SpeakerID: String] {
    var counts: [SpeakerID: [String: Int]] = [:]
    for word in words {
      guard let speaker = speaker(at: word.middle, in: document) else { continue }
      counts[speaker, default: [:]][word.truth, default: 0] += 1
    }
    return counts.compactMapValues { $0.max { ($0.value, $1.key) < ($1.value, $0.key) }?.key }
  }

  static func accuracy(
    of document: SessionDocument, words: [Word], names: [SpeakerID: String]
  ) -> (right: Int, total: Int) {
    var right = 0
    for word in words {
      if let speaker = speaker(at: word.middle, in: document), names[speaker] == word.truth {
        right += 1
      }
    }
    return (right, words.count)
  }

  /// Pelo número: o "Participante N" novo herda o nome do "Participante N" antigo.
  static func byNumber(
    old: SessionDocument, oldNames: [SpeakerID: String], new: SessionDocument
  ) -> [SpeakerID: String] {
    var result: [SpeakerID: String] = [:]
    for speaker in new.speakers {
      if let name = oldNames[speaker.id] { result[speaker.id] = name }
    }
    return result
  }

  static func percent(_ pair: (right: Int, total: Int)) -> String {
    pair.total == 0 ? "—" : String(format: "%.1f %%", Double(pair.right) / Double(pair.total) * 100)
  }

  static func label(_ id: SpeakerID) -> String {
    id.rawValue.replacingOccurrences(of: "participante-", with: "P")
  }
}

@Suite(
  "Transcrever de novo com os motores reais (opcional)",
  .enabled(if: Probe.isConfigured, "defina TIMBRO_RETRANSCRIBE_MODELS e TIMBRO_RETRANSCRIBE_AUDIO"),
  .serialized)
struct RealRetranscriptionTests {
  @Test("tempo de cada motor por arquivo, com as voltas intercaladas")
  func engineTimes() async throws {
    let name = Probe.environment["TIMBRO_RETRANSCRIBE_TIMING_TRACK"] ?? "hora"
    let url = try #require(Probe.audio).appending(path: "\(name).caf")
    let length = try Probe.duration(of: url)
    var times: [Probe.Engine: [Double]] = [:]
    var lines = ["faixa \(name): \(String(format: "%.0f", length)) s de áudio"]
    // Intercalado: cada volta passa por todos, para a disputa de CPU pesar igual.
    for round in 1...Probe.repetitions {
      for engine in Probe.Engine.allCases {
        var count = 0
        let spent = try await Probe.seconds {
          count = try await Probe.transcribe(url, with: engine).count
        }
        times[engine, default: []].append(spent)
        lines.append(
          "volta \(round) · \(engine.label): \(String(format: "%.1f", spent)) s, \(count) trechos, carga \(Probe.loadAverage())"
        )
        try Probe.write(lines, to: "tempo.txt")
      }
    }
    for engine in Probe.Engine.allCases {
      let sorted = times[engine, default: []].sorted()
      let median = sorted[sorted.count / 2]
      lines.append(
        "\(engine.label): mediana \(String(format: "%.1f", median)) s, "
          + "\(String(format: "%.1f", median / length * 3600)) s por hora de áudio "
          + "(mín. \(String(format: "%.1f", sorted.first!)), máx. \(String(format: "%.1f", sorted.last!)))"
      )
    }
    var groups = 0
    let spent = try await Probe.seconds {
      groups = Set(try await Probe.diarizer().diarize(track: url).map(\.group)).count
    }
    lines.append(
      "separação de vozes: \(String(format: "%.1f", spent)) s (\(String(format: "%.1f", spent / length * 3600)) s por hora), \(groups) grupos, carga \(Probe.loadAverage())"
    )
    try Probe.write(lines, to: "tempo.txt")
  }

  @Test("o texto de outro motor sobre as mesmas vozes: números, nomes e acerto de quem falou")
  func relinking() async throws {
    var tracks = [try #require(Probe.audio).appending(path: "3vozes.caf")]
    if let long = Probe.long {
      tracks += ["nova30", "montada30", "nova6vozes"].map { long.appending(path: "\($0).caf") }
    }
    var lines: [String] = []
    for track in tracks {
      let truth = try Attribution43.truth(of: track)
      let turns = try await Probe.diarizer().diarize(track: track)
      let length = try Probe.duration(of: track)
      let name = track.deletingPathExtension().lastPathComponent
      lines.append(
        "== \(name): \(Int(length)) s, \(Set(truth.map(\.pessoa)).count) vozes na verdade, \(Set(turns.map(\.group)).count) grupos"
      )
      var documents: [Probe.Engine: SessionDocument] = [:]
      var words: [Probe.Engine: [Word]] = [:]
      var texts: [Probe.Engine: [Segment]] = [:]
      for engine in [Probe.Engine.apple, .v3, .ultra] {
        let segments = try await Probe.transcribe(track, with: engine)
        texts[engine] = segments
        let timed = segments.filter { !$0.words.isEmpty }.count
        let document = DocumentBuilder.build(
          sessionID: UUID(), title: name, startedAt: Date(timeIntervalSince1970: 0),
          duration: length, sourceLabel: "Firefox", microphone: [], remote: segments, turns: turns,
          microphoneGaps: [], remoteGaps: [], userName: nil)
        documents[engine] = document
        words[engine] = Attribution43.words(of: segments, truth: truth)
        let majority = Attribution43.majority(of: document, words: words[engine]!)
        let accuracy = Attribution43.accuracy(of: document, words: words[engine]!, names: majority)
        let doubtful = document.utterances.filter { $0.flags.contains(.uncertainVoice) }.count
        let order = majority.sorted { $0.key.rawValue < $1.key.rawValue }
          .map { "\(Attribution43.label($0.key))=\($0.value)" }.joined(separator: " ")
        lines.append(
          "\(engine.label): \(segments.count) trechos (\(timed) com tempo por palavra), \(words[engine]!.count) palavras na verdade, quem falou certo \(Attribution43.percent(accuracy)), \(doubtful) de \(document.utterances.count) falas em dúvida, números: \(order)"
        )
      }
      // O que a pessoa fez na revisão do texto da Apple: deu o nome certo a cada falante. Ao refazer
      // o texto com o Ultra e o v3, quanto os nomes continuam certos?
      let old = documents[.apple]!
      let names = Attribution43.majority(of: old, words: words[.apple]!)
      for engine in [Probe.Engine.v3, .ultra] {
        let new = documents[engine]!
        let byNumber = Attribution43.accuracy(
          of: new, words: words[engine]!,
          names: Attribution43.byNumber(old: old, oldNames: names, new: new))
        let best = Attribution43.accuracy(
          of: new, words: words[engine]!,
          names: Attribution43.majority(of: new, words: words[engine]!))
        // O que o app faz: a pessoa deu os nomes na revisão do texto da Apple, e o texto novo é
        // religado às mesmas vozes pelo tempo.
        let reviewed = names.reduce(old) { Review.rename($1.key, to: $1.value, in: $0) }
        let relinked = Relinking.retranscribed(
          reviewed, microphone: [], remote: texts[engine]!, turns: turns)
        let given = Dictionary(
          uniqueKeysWithValues: relinked.speakers.compactMap { speaker in
            speaker.confirmedName.map { (speaker.id, $0) }
          })
        let app = Attribution43.accuracy(of: relinked, words: words[engine]!, names: given)
        let unnamed = relinked.speakers.filter { $0.kind != .you && $0.confirmedName == nil }.count
        lines.append(
          "nomes da Apple no texto do \(engine.label): pelo número \(Attribution43.percent(byNumber)); o melhor possível \(Attribution43.percent(best)); a religação do app \(Attribution43.percent(app)), \(unnamed) falantes sem nome"
        )
      }
      try Probe.write(lines, to: "religacao.txt")
    }
  }
}
