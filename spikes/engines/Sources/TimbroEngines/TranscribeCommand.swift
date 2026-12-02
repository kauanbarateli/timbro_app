import EnginesCore
import Foundation

enum TranscribeCommand {
    static func run(_ rest: [String]) async throws {
        let args = try Arguments(rest, flagNames: ["confirmo-permissao"])
        let engineName = try args.required("engine")
        let audioURL = expand(try args.required("audio"))
        let outDir = expand(try args.required("out"))
        let passes = max(1, Int(args.value("passes") ?? "2") ?? 2)

        let engine: TranscriptionEngine
        switch engineName {
        case "whisperkit": engine = WhisperKitEngine(model: try args.required("model"))
        case "parakeet": engine = try ParakeetEngine(model: args.value("model") ?? "v3")
        case "apple":
            guard args.flag("confirmo-permissao") else {
                printErr("""
                    O motor da Apple pode abrir o pedido de Reconhecimento de Fala do macOS, que só você deve aceitar.
                    Rode de novo com --confirmo-permissao quando estiver diante do Mac.
                    """)
                exit(3)
            }
            engine = AppleEngine()
        default: throw CLIError("motor desconhecido: \(engineName) (whisperkit, parakeet ou apple)")
        }

        try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)
        let samples = try loadSamples(audioURL)
        let seconds = Double(samples.count) / 16_000

        let sampler = MemorySampler()
        sampler.start()

        let t0 = now()
        try await engine.load()
        let loadSeconds = now() - t0
        print("carregado em \(String(format: "%.1f", loadSeconds)) s")

        var passTimes: [Double] = []
        var text = ""
        for i in 1...passes {
            let t = now()
            text = try await engine.transcribe(samples: samples, audio: audioURL)
            passTimes.append(now() - t)
            print("passada \(i): \(String(format: "%.2f", passTimes.last!)) s (fator \(String(format: "%.3f", passTimes.last! / seconds)))")
        }
        let memory = sampler.stop()

        let run = EngineRun(
            engine: engine.name, model: engine.model, audio: audioURL.path, audioSeconds: seconds, loadSeconds: loadSeconds,
            transcribeSeconds: passTimes.last!, firstPassSeconds: passes > 1 ? passTimes.first! : nil,
            peakFootprintMB: memory.footprintMB, peakResidentMB: memory.residentMB, peakSystemDeltaMB: memory.systemDeltaMB, modelSizeMB: folderSizeMB(engine.modelFolder),
            text: text)

        let slug = engine.model.replacingOccurrences(of: "/", with: "_")
        let stem = audioURL.deletingPathExtension().lastPathComponent
        let base = outDir.appendingPathComponent("\(stem).\(engine.name)-\(slug)")
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(run).write(to: base.appendingPathExtension("json"))
        try (text + "\n").write(to: base.appendingPathExtension("txt"), atomically: true, encoding: .utf8)

        print("""
            \(engine.name) \(engine.model) · \(stem)
              áudio \(String(format: "%.1f", seconds)) s · fator de tempo real \(String(format: "%.3f", run.realTimeFactor)) · \
            pico \(mb(run.peakFootprintMB)) (footprint) / \(mb(run.peakResidentMB)) (residente) / +\(mb(memory.systemDeltaMB)) (sistema) · modelo \(mb(run.modelSizeMB))
              gravado em \(base.path).json
            """)
    }
}
