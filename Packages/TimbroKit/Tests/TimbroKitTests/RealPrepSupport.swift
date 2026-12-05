import AVFoundation
import Foundation
import Testing

@testable import TimbroKit

/// O que as medidas **opcionais** do preparo (tickets 40, 39 e 41) dividem. O `make test` não as
/// roda: elas precisam dos pesos no disco e das faixas sintéticas, fora do git. Ligue por variáveis
/// de ambiente, em Release (`swift test -c release -Xswiftc -enable-testing`):
///
///     TIMBRO_PREP_MODELS=<pasta com parakeet-ultra/, parakeet-ctc-110m-coreml/, speaker-diarization/,
///                         silero-vad/ e localvqe/>
///     TIMBRO_PREP_AUDIO=<pasta com 1voz.caf … 3vozes-ruido.caf, longa.caf e os .txt>   (Prova A2)
///     TIMBRO_PREP_MATERIAL=<pasta do docs/evidencias/40/gerar-material.py>
///     TIMBRO_PREP_OUT=<pasta onde gravar as tabelas e os textos>
///
/// Os pesos são lidos por atalhos numa pasta temporária: nada é baixado, e nada nunca vai à rede.
enum RealPrep {
  static let environment = ProcessInfo.processInfo.environment

  static func folder(_ key: String) -> URL? {
    environment[key].map { URL(filePath: $0, directoryHint: .isDirectory) }
  }
  static var models: URL? { folder("TIMBRO_PREP_MODELS") }
  static var audio: URL? { folder("TIMBRO_PREP_AUDIO") }
  static var material: URL? { folder("TIMBRO_PREP_MATERIAL") }
  static var output: URL? { folder("TIMBRO_PREP_OUT") }
  static var isConfigured: Bool {
    models != nil && audio != nil && material != nil && output != nil
  }
  static let reason: Comment =
    "defina TIMBRO_PREP_MODELS, TIMBRO_PREP_AUDIO, TIMBRO_PREP_MATERIAL e TIMBRO_PREP_OUT"
  static let language = Locale(identifier: "pt-BR")

  /// Uma pasta `Modelos` temporária com atalhos para o Ultra, o CTC e o modelo de vozes.
  static func modelsFolder() throws -> URL {
    let source = try #require(models)
    let target = temporary().appending(path: "Modelos", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
    for name in ["parakeet-ultra", "parakeet-ctc-110m-coreml", "speaker-diarization"] {
      try FileManager.default.createSymbolicLink(
        at: target.appending(path: name), withDestinationURL: source.appending(path: name))
    }
    return target
  }

  static var vadModel: URL {
    get throws {
      try #require(models).appending(path: "silero-vad/silero-vad-unified-256ms-v6.2.1.mlmodelc")
    }
  }

  static var echoModels: URL {
    get throws { try #require(models).appending(path: "localvqe", directoryHint: .isDirectory) }
  }

  static func temporary() -> URL {
    let url = FileManager.default.temporaryDirectory.appending(
      path: "timbro-prep-\(UUID().uuidString)", directoryHint: .isDirectory)
    try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
  }

  /// Uma faixa pelo nome: `filtro/3vozes` no material, ou `a2/longa` na pasta da Prova A2.
  static func track(_ name: String) throws -> URL {
    if name.hasPrefix("a2/") {
      return try #require(audio).appending(path: "\(name.dropFirst(3)).caf")
    }
    return try #require(material).appending(path: "\(name).caf")
  }

  static func reference(_ name: String) throws -> String {
    var file = name
    // As faixas com ruído da A2 dizem o texto das limpas.
    if file.hasPrefix("a2/"), file.hasSuffix("-ruido") { file = String(file.dropLast(6)) }
    let url = try track(file).deletingPathExtension().appendingPathExtension("txt")
    return try String(contentsOf: url, encoding: .utf8)
  }

  static func truth(_ name: String) throws -> [TruthTurn] {
    let url: URL
    if name.hasPrefix("a2/") {
      url = try #require(audio).appending(path: "\(name.dropFirst(3)).verdade.json")
    } else {
      url = try #require(material).appending(path: "\(name).verdade.json")
    }
    return try JSONDecoder().decode([TruthTurn].self, from: Data(contentsOf: url))
  }

  typealias Engine = (name: String, run: @Sendable (URL) async throws -> [Segment])

  static func engines() throws -> [Engine] {
    let parakeet = ParakeetTranscriber(models: ParakeetModels(directory: try modelsFolder()))
    return [
      (
        "Ultra",
        {
          try await parakeet.transcribe(
            track: $0, language: language, vocabulary: [], progress: { _ in })
        }
      ),
      (
        "Apple",
        {
          try await AppleSpeechTranscriber().transcribe(
            track: $0, language: language, vocabulary: [], progress: { _ in })
        }
      ),
    ]
  }

  static func text(_ segments: [Segment]) -> String {
    segments.map(\.text).joined(separator: " ")
  }

  static func seconds(of url: URL) throws -> Double {
    Double(try TrackReader(url: url).length) / TrackFormat.sampleRate
  }

  static func samples(of url: URL) throws -> [Float] {
    var reader = try TrackReader(url: url)
    var all: [Float] = []
    while let block = try reader.next() { all += block }
    return all
  }

  static func write(_ text: String, to name: String) throws {
    guard let output else { return }
    let url = output.appending(path: name)
    try FileManager.default.createDirectory(
      at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try (text + "\n").write(to: url, atomically: true, encoding: .utf8)
  }

  static func percent(_ rate: Double) -> String { String(format: "%.1f %%", rate * 100) }

  static func loadAverage() -> String {
    var loads = [Double](repeating: 0, count: 3)
    guard getloadavg(&loads, 3) == 3 else { return "?" }
    return String(format: "%.1f", loads[0])
  }

  /// Segundos de CPU do processo, para a CPU gasta por um passo.
  static func cpuSeconds() -> Double {
    var usage = rusage()
    getrusage(RUSAGE_SELF, &usage)
    func seconds(_ time: timeval) -> Double { Double(time.tv_sec) + Double(time.tv_usec) / 1e6 }
    return seconds(usage.ru_utime) + seconds(usage.ru_stime)
  }

  /// Erros e palavras somados, para o WER de um conjunto.
  struct Tally {
    var errors = 0
    var words = 0
    var rate: Double { words == 0 ? 0 : Double(errors) / Double(words) }
    mutating func add(_ result: RealParakeetSupport.Result) {
      errors += result.errors
      words += result.referenceWords
    }
  }
}
