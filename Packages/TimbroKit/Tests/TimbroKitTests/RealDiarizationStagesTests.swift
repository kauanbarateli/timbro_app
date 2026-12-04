import FluidAudio
import Foundation
import Testing

@testable import TimbroKit

/// Teste **opcional**: onde vai o tempo da separação de vozes de uma faixa inteira (ticket 33). Rode
/// em Release, que é o build do uso diário:
///
///     TIMBRO_STAGES_MODELS=<pasta que contém speaker-diarization/> \
///     TIMBRO_STAGES_AUDIO=<faixa.caf>[:<outra.caf>] \
///     swift test -c release -Xswiftc -enable-testing --package-path Packages/TimbroKit \
///       --filter RealDiarizationStages
///
/// Segmentação e *embeddings* andam juntos dentro do `prepare` do FluidAudio: os dois tempos se
/// sobrepõem, e o `prepare` é o relógio dos dois. Nunca usa rede.
private enum Stages {
  static let environment = ProcessInfo.processInfo.environment
  static var models: URL? {
    environment["TIMBRO_STAGES_MODELS"].map { URL(filePath: $0, directoryHint: .isDirectory) }
  }
  static var audios: [URL] {
    (environment["TIMBRO_STAGES_AUDIO"] ?? "").split(separator: ":").map {
      URL(filePath: String($0))
    }
  }
  static var isConfigured: Bool { models != nil && !audios.isEmpty }
}

private func seconds(_ duration: Duration) -> String {
  let value = Double(duration.components.seconds) + Double(duration.components.attoseconds) / 1e18
  return String(format: "%.2f s", value)
}

@Suite(
  "Separação de vozes por etapa (opcional)",
  .enabled(if: Stages.isConfigured, "defina TIMBRO_STAGES_MODELS e TIMBRO_STAGES_AUDIO"),
  .serialized)
struct RealDiarizationStagesTests {
  @Test("o tempo de cada etapa numa faixa inteira")
  func stagesOfTheWholeTrack() async throws {
    let directory = try #require(Stages.models)
    try #require(DiarizationModels(directory: directory).isInstalled)
    ModelHub.offlineMode = true
    let clock = ContinuousClock()

    for url in Stages.audios {
      let total = clock.now
      let manager = OfflineDiarizerManager(config: .default)
      var mark = clock.now
      try await manager.prepareModels(directory: directory)
      let modelLoad = clock.now - mark

      mark = clock.now
      let (source, _) = try AudioSourceFactory().makeDiskBackedSource(
        from: url, targetSampleRate: 16_000)
      let audioLoad = clock.now - mark

      mark = clock.now
      let prepared = try await manager.prepare(audioSource: source)
      let prepare = clock.now - mark

      mark = clock.now
      let result = try manager.cluster(prepared)
      let cluster = clock.now - mark
      source.cleanup()
      let whole = clock.now - total

      let timings = try #require(result.timings)
      let voices = Set(result.segments.map(\.speakerId)).count
      print(
        """
        ETAPAS \(url.lastPathComponent): \(source.sampleCount / 16_000) s de áudio
          carga dos modelos          \(seconds(modelLoad))
          carga do áudio             \(seconds(audioLoad))
          prepare (seg. + embed.)    \(seconds(prepare))
            segmentação (junto)      \(String(format: "%.2f s", timings.segmentationSeconds))
            embeddings (junto)       \(String(format: "%.2f s", timings.embeddingExtractionSeconds))
          cluster (total)            \(seconds(cluster))
            agrupamento (AHC + VBx)  \(String(format: "%.2f s", timings.speakerClusteringSeconds))
          soma                       \(seconds(whole))
          janelas de segmentação     \(prepared.segmentationChunkCount)
          embeddings                 \(prepared.embeddingCount)
          vozes                      \(voices), turnos \(result.segments.count)
        """)
    }
  }
}
