import CaptureCore
import Foundation

enum AnalyzeCommand {
    static func run(_ args: [String]) throws {
        let parsed = try Arguments(args, flagNames: ["json"])
        try parsed.checkKnown(["janela", "trecho"], flagNames: ["json"])
        guard let path = parsed.positional.first else { throw CLIError.message("uso: timbro-spike analyze <pasta>") }
        let folder = URL(fileURLWithPath: (path as NSString).expandingTildeInPath)
        guard FileManager.default.fileExists(atPath: folder.appendingPathComponent("microfone.caf").path)
                || FileManager.default.fileExists(atPath: folder.appendingPathComponent("remota.caf").path) else {
            throw CLIError.message("não achei microfone.caf nem remota.caf em \(folder.path)")
        }
        var window = 10.0
        if let w = parsed.value("janela") {
            guard let v = Double(w), v > 0 else { throw CLIError.message("--janela precisa ser um número de segundos") }
            window = v
        }
        let spans = try parsed.values("trecho").map { text -> ClosedRange<Double> in
            let parts = text.split(separator: "-").compactMap { Double($0) }
            guard parts.count == 2, parts[0] < parts[1] else { throw CLIError.message("--trecho espera <de>-<até> em segundos, como 30-45") }
            return parts[0] ... parts[1]
        }
        let report = try Analyzer.analyze(folder: folder, windowSeconds: window, spans: spans)
        let log = TimelineLog.load(from: folder)

        if parsed.flag("json") {
            struct Out: Encodable { var analysis: AnalysisReport; var timeline: TimelineLog? }
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            print(String(decoding: try encoder.encode(Out(analysis: report, timeline: log)), as: UTF8.self))
            return
        }
        render(report, log: log, window: window)
    }

    private static func f(_ v: Double, _ digits: Int = 1) -> String { String(format: "%.\(digits)f", v) }
    private static func db(_ v: Double) -> String { v <= -119.9 ? "  silêncio" : String(format: "%7.1f dB", v) }

    static func render(_ r: AnalysisReport, log: TimelineLog?, window: Double) {
        print("Análise de \(r.folder)\n")
        print("Faixas")
        for t in [r.mic, r.remote].compactMap({ $0 }) {
            print("  \(t.file.padding(toLength: 13, withPad: " ", startingAt: 0)) \(f(t.durationSeconds, 3)) s · \(t.frames) quadros · \(Int(t.sampleRate)) Hz · RMS \(f(t.rmsDbfs)) dBFS · pico \(f(Double(t.peak), 3))")
        }
        if let d = r.durationDifferenceMilliseconds {
            print("  diferença de duração (microfone − remota): \(f(d, 1)) ms")
        }

        if let log {
            print("\nLinha do tempo (linha-do-tempo.json)")
            print("  \(log.method) · fonte \(log.source) · duração \(f(log.durationSeconds, 2)) s · relógio \(f(log.wallClockSeconds, 2)) s")
            let pauseTotal = log.pauses.reduce(0) { $0 + $1.durationSeconds }
            print("  pausas: \(log.pauses.count) (\(f(pauseTotal, 2)) s) · esperado = relógio − pausas = \(f(log.wallClockSeconds - pauseTotal, 2)) s")
            for p in log.pauses { print("    pausa em \(f(p.atSeconds, 1)) s da linha do tempo, \(f(p.durationSeconds, 1)) s") }
            print("  lacunas: \(log.gaps.count)")
            for g in log.gaps { print("    \(g.track): \(g.kind) em \(f(g.atSeconds, 1)) s, \(f(g.durationSeconds, 2)) s") }
            for (name, s) in log.resyncs.sorted(by: { $0.key < $1.key }) {
                print("  ressincronizações \(name): \(s.count) (inseridos \(s.insertedFrames) quadros, descartados \(s.droppedFrames), pior \(f(s.worstMilliseconds, 0)) ms)")
            }
            let interesting = log.events.filter { !["stop", "pause", "resume"].contains($0.kind) }
            if !interesting.isEmpty {
                print("  eventos:")
                for e in interesting { print("    \(f(e.atSeconds, 1)) s  \(e.kind)\(e.track.map { " (\($0))" } ?? ""): \(e.detail)") }
            }
            for (name, o) in (log.clockOffsets ?? [:]).sorted(by: { $0.key < $1.key }) {
                print("  relógio \(name) contra o host: deriva \(f(o.slopeMsPerMinute, 2)) ms/min · jitter p95 \(f(o.jitterP95Ms, 1)) ms (máx \(f(o.jitterMaxMs, 1))) · desvio bruto máx \(f(o.maxAbsMs, 1)) ms · \(o.samples) buffers")
            }
            if let res = log.resources {
                print("  recursos: memória \(f(res.memoryStartMB, 0)) → pico \(f(res.memoryPeakMB, 0)) → \(f(res.memoryEndMB, 0)) MB · CPU \(f(res.cpuSeconds, 1)) s · \(f(res.bytesPerMinute / 1_048_576, 2)) MB por minuto (duas faixas)")
            }
        }

        if !r.spans.isEmpty {
            print("\nTrechos pedidos")
            for s in r.spans { print("  \(f(s.fromSeconds, 0))–\(f(s.toSeconds, 0)) s   microfone \(db(s.micDbfs))   remota \(db(s.remoteDbfs))") }
        }

        print("\nNível por janela de \(f(window, 0)) s (RMS)")
        for w in r.windows { print("  \(f(w.fromSeconds, 0).padding(toLength: 5, withPad: " ", startingAt: 0))–\(f(w.toSeconds, 0).padding(toLength: 5, withPad: " ", startingAt: 0)) s   microfone \(db(w.micDbfs))   remota \(db(w.remoteDbfs))") }

        print("\nBipes (tons puros curtos, detectados nas duas faixas)")
        if r.beeps.isEmpty {
            print("  nenhum bipe encontrado. Toque o bipe de `timbro-spike beep` no início e no fim do cenário.")
        }
        for (i, b) in r.beeps.enumerated() {
            let where_ = b.inMic && b.inRemote ? "nas duas faixas" : (b.inMic ? "só no microfone" : "só na remota")
            var line = "  #\(i + 1) em \(f(b.atSeconds, 1)) s (\(b.beeps) pulso(s)), \(where_)"
            if let lag = b.lagMilliseconds {
                line += " · defasagem microfone−remota \(lag >= 0 ? "+" : "")\(f(lag, 1)) ms (correlação \(f(b.coefficient ?? 0, 2)))"
            }
            line += " · nível microfone \(f(b.micLevelDbfs)) dBFS, remota \(f(b.remoteLevelDbfs)) dBFS, diferença \(f(b.levelDifferenceDb)) dB"
            print(line)
        }
        if let drift = r.driftMilliseconds, let span = r.driftSpanSeconds {
            let perMinute = span > 0 ? drift / (span / 60) : 0
            print("\nDeriva entre as faixas: \(drift >= 0 ? "+" : "")\(f(drift, 1)) ms em \(f(span, 0)) s (\(f(perMinute, 2)) ms por minuto). Limite do piloto: 100 ms em 15 min → \(abs(drift) <= 100 ? "dentro" : "FORA")")
        } else if r.beeps.filter({ $0.lagMilliseconds != nil }).count < 2 {
            print("\nDeriva: não medida. Precisa de bipe nas duas faixas no início e no fim.")
        }

        print("\nVazamento da voz remota no microfone")
        if let leak = r.leak {
            print("  microfone fica \(f(leak.leakDb, 1)) dB em relação à faixa remota enquanto a remota fala (\(leak.activeBlocks) blocos de 100 ms)")
            print("  nível do microfone nesses trechos: \(f(leak.micDuringRemoteDb, 1)) dBFS · piso de ruído do microfone: \(f(leak.micFloorDb, 1)) dBFS · \(f(leak.micAboveFloorDb, 1)) dB acima do piso")
            print("  \(leak.micAboveFloorDb < 3 ? "→ sem vazamento perceptível pelos níveis (confirme de ouvido)" : "→ há vazamento. Ouça microfone.caf enquanto a outra pessoa fala")")
        } else {
            print("  poucos trechos com fala remota para estimar")
        }
    }
}
