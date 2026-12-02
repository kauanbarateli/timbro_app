import EnginesCore
import FluidAudio
import Foundation

/// Resultado de uma diarização, gravado em JSON.
struct DiarizationRun: Codable {
    var engine: String
    var audio: String
    var audioSeconds: Double
    var loadSeconds: Double
    var processSeconds: Double
    var realTimeFactor: Double { audioSeconds > 0 ? processSeconds / audioSeconds : 0 }
    var peakFootprintMB: Double
    var peakResidentMB: Double
    var peakSystemDeltaMB: Double?
    var modelSizeMB: Double
    var segments: [SpeakerSegment]
}

enum DiarizeCommand {
    static func run(_ rest: [String]) async throws {
        let args = try Arguments(rest)
        let engineName = args.value("engine") ?? "offline"
        let audioURL = expand(try args.required("audio"))
        let outDir = expand(try args.required("out"))
        try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)
        let seconds = try audioDuration(audioURL)

        let sampler = MemorySampler()
        sampler.start()

        var segments: [SpeakerSegment] = []
        var loadSeconds = 0.0
        var processSeconds = 0.0
        var modelsFolder: URL?

        switch engineName {
        case "offline":
            // Pyannote Community-1 (segmentação powerset) + WeSpeaker + agrupamento VBx, do FluidAudio.
            let manager = OfflineDiarizerManager(config: .default)
            let t0 = now()
            try await manager.prepareModels()
            loadSeconds = now() - t0
            let t1 = now()
            let result = try await manager.process(audioURL)
            processSeconds = now() - t1
            segments = result.segments.map {
                SpeakerSegment(label: $0.speakerId, start: Double($0.startTimeSeconds), end: Double($0.endTimeSeconds))
            }
            // A pasta padrão é a pai de todos os modelos do FluidAudio (inclui o Parakeet); os da diarização ficam em speaker-diarization.
            modelsFolder = OfflineDiarizerModels.defaultModelsDirectory().appendingPathComponent("speaker-diarization")
        default:
            throw CLIError("diarização desconhecida: \(engineName) (offline)")
        }

        let memory = sampler.stop()
        let run = DiarizationRun(
            engine: engineName, audio: audioURL.path, audioSeconds: seconds, loadSeconds: loadSeconds,
            processSeconds: processSeconds, peakFootprintMB: memory.footprintMB, peakResidentMB: memory.residentMB,
            peakSystemDeltaMB: memory.systemDeltaMB, modelSizeMB: folderSizeMB(modelsFolder), segments: segments)

        let stem = audioURL.deletingPathExtension().lastPathComponent
        let target = outDir.appendingPathComponent("\(stem).diar-\(engineName).json")
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(run).write(to: target)

        let labels = Set(segments.map(\.label))
        print("""
            diarização \(engineName) · \(stem)
              \(labels.count) grupos, \(segments.count) trechos · fator de tempo real \(String(format: "%.3f", run.realTimeFactor)) · \
            pico \(mb(run.peakFootprintMB)) · modelos \(mb(run.modelSizeMB))
              gravado em \(target.path)
            """)
    }
}
