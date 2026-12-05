import AVFoundation
import Foundation

@testable import TimbroKit

/// Um motor da avaliação, pelo mesmo caminho do app.
struct EvalEngine: Sendable {
  var id: String
  var name: String
  /// Se o motor recebe os **Nomes e termos preferidos** do clipe.
  var usesTerms: Bool
  var run: @Sendable (_ track: URL, _ terms: [String]) async throws -> [Segment]
}

enum EvalEngines {
  static let language = Locale(identifier: "pt-BR")

  /// Os motores, na ordem das tabelas. `models` é a pasta do cache do spike, com os pesos do
  /// Parakeet; eles são lidos por atalhos numa pasta temporária, como nos testes do ticket 31.
  static func all(models: URL, scratch: URL) throws -> [EvalEngine] {
    let v3 = try parakeet(.v3, from: models, in: scratch)
    let ultra = try parakeet(.ultra, from: models, in: scratch)
    return [
      EvalEngine(id: "apple", name: "Apple (arquivo)", usesTerms: false) { track, terms in
        try await AppleSpeechTranscriber().transcribe(
          track: track, language: language, vocabulary: terms)
      },
      EvalEngine(id: "apple-vivo", name: "Apple (ao vivo)", usesTerms: false) { track, terms in
        try await live(track, terms: terms)
      },
      EvalEngine(id: "v3", name: "Parakeet v3", usesTerms: false) { track, terms in
        try await v3.transcribe(track: track, language: language, vocabulary: terms)
      },
      EvalEngine(id: "ultra", name: "Parakeet Ultra", usesTerms: false) { track, terms in
        try await ultra.transcribe(track: track, language: language, vocabulary: terms)
      },
      EvalEngine(id: "ultra-termos", name: "Parakeet Ultra com termos", usesTerms: true) {
        track, terms in
        try await ultra.transcribe(track: track, language: language, vocabulary: terms)
      },
    ]
  }

  static func parakeet(_ version: ParakeetVersion, from source: URL, in scratch: URL) throws
    -> ParakeetTranscriber
  {
    let target = scratch.appending(
      path: "parakeet-\(version.rawValue)/Modelos", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
    let models = ParakeetModels(directory: target)
    let parts: [ParakeetModels.Part] = version == .v3 ? [.v3] : [.ultra, .vocabulary]
    for part in parts {
      let name = models.folder(of: part).lastPathComponent
      let link = target.appending(path: name)
      if !FileManager.default.fileExists(atPath: link.path) {
        try FileManager.default.createSymbolicLink(
          at: link, withDestinationURL: source.appending(path: name))
      }
    }
    guard models.currentVersion == version else { throw EvalError.missingModels(source) }
    return ParakeetTranscriber(models: models)
  }

  static func diarizer(from source: URL, in scratch: URL) throws -> FluidAudioDiarizer {
    let target = scratch.appending(path: "vozes", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
    let link = target.appending(path: "speaker-diarization")
    if !FileManager.default.fileExists(atPath: link.path) {
      try FileManager.default.createSymbolicLink(
        at: link, withDestinationURL: source.appending(path: "speaker-diarization"))
    }
    let models = DiarizationModels(directory: target)
    guard models.isInstalled else { throw EvalError.missingModels(source) }
    return FluidAudioDiarizer(models: models)
  }

  /// A faixa gravada como no app: o `TrackRecorder` recebe pedaços de 100 ms, escreve o CAF e
  /// entrega o mesmo ao `LiveTranscriber`. A entrega é bem mais rápida que o tempo real, e a fila
  /// cabe tudo.
  static func live(_ track: URL, terms: [String]) async throws -> [Segment] {
    let samples = try samples(of: track)
    let folder = FileManager.default.temporaryDirectory.appending(
      path: "timbro-eval-vivo-\(UUID().uuidString)", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    var limits = LiveTranscriptionLimits()
    limits.queueBlocks = 1_000_000
    limits.finishTimeout = .seconds(900)
    let live = await LiveTranscriber(
      engine: AppleSpeechTranscriber(), language: language, vocabulary: terms, limits: limits)
    let recorder = try TrackRecorder(
      url: folder.appending(path: "faixa.caf"), origin: 0, onAudio: { live.receive($0) })
    let chunk = 1_600
    for index in stride(from: 0, to: samples.count, by: chunk) {
      recorder.deliver(
        AudioChunk(
          hostTime: Double(index) / 16_000, sampleRate: 16_000,
          samples: Array(samples[index..<min(index + chunk, samples.count)])))
    }
    recorder.close(atHost: Double(samples.count) / 16_000)
    _ = recorder.finish()
    switch await live.finish() {
    case .complete(let segments): return segments
    case let other: throw EvalError.live("\(other)")
    }
  }

  static func samples(of url: URL) throws -> [Float] {
    let file = try AVAudioFile(forReading: url, commonFormat: .pcmFormatFloat32, interleaved: false)
    guard file.processingFormat.sampleRate == 16_000, file.length > 0,
      let buffer = AVAudioPCMBuffer(
        pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length))
    else { throw EvalError.badTrack(url) }
    try file.read(into: buffer)
    return Array(
      UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength)))
  }
}

enum EvalError: Error, CustomStringConvertible {
  case missingModels(URL)
  case badTrack(URL)
  case live(String)
  case setup(String)

  var description: String {
    switch self {
    case .missingModels(let url): "faltam pesos em \(url.path)"
    case .badTrack(let url): "faixa ilegível: \(url.lastPathComponent)"
    case .live(let outcome): "o ao vivo não completou: \(outcome)"
    case .setup(let reason): reason
    }
  }
}
