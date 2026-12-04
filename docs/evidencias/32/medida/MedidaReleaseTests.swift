import FluidAudio
import Foundation
import Testing

@testable import TimbroKit

/// Medida do ticket 32, por etapa, com o motor de verdade. Não fica nos testes do app: o
/// `docs/evidencias/32/medir.sh` copia este arquivo para `TimbroKitTests`, roda em Debug e em
/// Release e o apaga. Áudio sintético (`~/TimbroProvas/A2/sintetico`), sem som e sem rede.
///
///     TIMBRO_MEDIDA_AUDIO=<pasta com longa.caf, hora.caf e os .txt>
///     TIMBRO_MEDIDA_MODELOS=<pasta com speaker-diarization/ e parakeet-tdt-0.6b-v3/>
///     TIMBRO_MEDIDA_SAIDA=<arquivo onde acrescentar as linhas>
///     TIMBRO_MEDIDA_ROTULO=<debug ou release>
private enum Medida {
  static let environment = ProcessInfo.processInfo.environment

  static var audio: URL? {
    environment["TIMBRO_MEDIDA_AUDIO"].map { URL(filePath: $0, directoryHint: .isDirectory) }
  }
  static var models: URL {
    URL(filePath: environment["TIMBRO_MEDIDA_MODELOS"] ?? "/", directoryHint: .isDirectory)
  }
  static var label: String { environment["TIMBRO_MEDIDA_ROTULO"] ?? "?" }

  static func report(_ line: String) throws {
    print("Medida · \(line)")
    guard let path = environment["TIMBRO_MEDIDA_SAIDA"] else { return }
    let url = URL(filePath: path)
    if !FileManager.default.fileExists(atPath: path) {
      try Data().write(to: url)
    }
    let handle = try FileHandle(forWritingTo: url)
    defer { try? handle.close() }
    try handle.seekToEnd()
    try handle.write(contentsOf: Data((line + "\n").utf8))
  }

  static func seconds(since start: ContinuousClock.Instant) -> Double {
    let duration = start.duration(to: .now)
    return Double(duration.components.seconds) + Double(duration.components.attoseconds) / 1e18
  }

  static func fields(_ pairs: [(String, Double)]) -> String {
    pairs.map { "\($0.0)=\(String(format: "%.3f", $0.1))" }.joined(separator: " ")
  }
}

@Suite(
  "Medida do ticket 32", .enabled(if: Medida.audio != nil, "defina TIMBRO_MEDIDA_AUDIO"),
  .serialized, .timeLimit(.minutes(20)))
struct MedidaReleaseTests {
  /// As mesmas chamadas do `FluidAudioDiarizer`, separadas: carga dos modelos, carga e conversão do
  /// áudio, preparo (segmentação e embeddings em paralelo) e agrupamento com a reconstrução.
  @Test("separação de vozes, por etapa")
  func diarizationByStage() async throws {
    let audio = try #require(Medida.audio)
    ModelHub.offlineMode = true
    for name in ["longa", "hora"] {
      let began = ContinuousClock.now
      let manager = OfflineDiarizerManager(config: .default)
      try await manager.prepareModels(directory: Medida.models)
      let models = Medida.seconds(since: began)

      let loading = ContinuousClock.now
      let (source, _) = try AudioSourceFactory().makeDiskBackedSource(
        from: audio.appending(path: "\(name).caf"), targetSampleRate: 16_000)
      defer { source.cleanup() }
      let load = Medida.seconds(since: loading)

      let preparing = ContinuousClock.now
      let prepared = try await manager.prepare(audioSource: source)
      let prepare = Medida.seconds(since: preparing)

      let clustering = ContinuousClock.now
      let result = try manager.cluster(prepared)
      let cluster = Medida.seconds(since: clustering)
      let timings = try #require(result.timings)

      let groups = Set(result.segments.map(\.speakerId)).count
      try Medida.report(
        "vozes \(Medida.label) \(name) "
          + Medida.fields([
            ("total", models + load + prepare + cluster), ("modelos", models), ("audio", load),
            ("preparo", prepare), ("segmentacao", timings.segmentationSeconds),
            ("embeddings", timings.embeddingExtractionSeconds),
            ("agrupamento", timings.speakerClusteringSeconds),
            ("reconstrucao", cluster - timings.speakerClusteringSeconds),
          ])
          + " grupos=\(groups) turnos=\(result.segments.count)")
    }
  }

  /// O caminho por arquivo do `ParakeetTranscriber`, separado: carga dos modelos, decodificação e
  /// montagem dos trechos. O WER confere que as duas compilações dão o mesmo texto.
  @Test("Parakeet por arquivo, por etapa")
  func parakeetByStage() async throws {
    let audio = try #require(Medida.audio)
    ModelHub.offlineMode = true
    for name in ["longa", "hora"] {
      let track = audio.appending(path: "\(name).caf")
      let loading = ContinuousClock.now
      let manager = AsrManager(config: .default)
      let loaded = try AsrModels.loadLocal(
        from: ParakeetModels(directory: Medida.models).repository, version: .v3)
      try await manager.loadModels(loaded)
      let models = Medida.seconds(since: loading)

      let duration = TrackFileProbe.duration(of: track)
      let decoding = ContinuousClock.now
      var state = TdtDecoderState.make(decoderLayers: await manager.decoderLayerCount)
      let result = try await manager.transcribe(track, decoderState: &state)
      let decode = Medida.seconds(since: decoding)

      let building = ContinuousClock.now
      let segments = ParakeetTranscriber.segments(from: result, duration: duration)
      let build = Medida.seconds(since: building)

      let reference = try String(
        contentsOf: audio.appending(path: "\(name).txt"), encoding: .utf8)
      let wer = RealParakeetSupport.wer(
        reference: reference, hypothesis: segments.map(\.text).joined(separator: " "))
      try Medida.report(
        "parakeet \(Medida.label) \(name) "
          + Medida.fields([
            ("total", models + decode + build), ("modelos", models), ("decodificacao", decode),
            ("trechos", build), ("audio_s", duration), ("wer", wer.rate * 100),
          ])
          + " n_trechos=\(segments.count)")
    }
  }
}
