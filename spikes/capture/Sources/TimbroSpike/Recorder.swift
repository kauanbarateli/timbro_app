import AVFoundation
import CaptureCore
import CoreAudio
import Foundation
import Synchronization

struct RecordOptions {
    var mic: String
    var method: String
    var source: String
    var out: URL
    var minutes: Double?
    var wait: Double
    var overwrite: Bool
}

private enum Control: Sendable {
    case togglePause
    case quit(String)
}

final class Recorder: @unchecked Sendable {
    private let options: RecordOptions
    private let keys = TerminalKeys()

    init(options: RecordOptions) { self.options = options }

    func run() async throws {
        let fm = FileManager.default
        try fm.createDirectory(at: options.out, withIntermediateDirectories: true)
        let micURL = options.out.appendingPathComponent("microfone.caf")
        let remoteURL = options.out.appendingPathComponent("remota.caf")
        if !options.overwrite, fm.fileExists(atPath: micURL.path) || fm.fileExists(atPath: remoteURL.path) {
            throw CLIError.message("\(options.out.path) já tem uma gravação. Use outra pasta ou --sobrescrever.")
        }
        if let attrs = try? fm.attributesOfItem(atPath: options.out.path), let _ = attrs[.size] {
            let values = try? options.out.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
            if let free = values?.volumeAvailableCapacityForImportantUsage, free < 500_000_000 {
                throw CLIError.message("menos de 500 MB livres no disco")
            }
        }

        // Fontes e permissões, antes de a linha do tempo começar.
        let mic = MicSource(uid: options.mic)
        let remote = try makeRemoteSource()
        try await mic.prepare()
        try await remote.prepare()

        // Linha do tempo.
        let origin = HostClock.now()
        let startedAt = Date()
        let timeline = SharedTimeline(origin: origin)
        let interactive = keys.isInteractive
        let events = EventLog(timeline: timeline, interactive: interactive)
        let sink: @Sendable (String, TrackPlacer.Event) -> Void = { track, event in
            let seconds = Double(event.atFrame) / 16_000
            let length = Double(abs(event.frames)) / 16_000
            switch event.kind {
            case .gap:
                events.add("gap", track: track, "\(String(format: "%.2f", length)) s de silêncio inserido em \(EventLog.format(seconds))")
            case .leadIn where length >= 0.5:
                events.add("lead-in", track: track, "a faixa só começou \(String(format: "%.2f", length)) s depois da origem")
            case .resync:
                events.add("resync", track: track, "\(event.frames > 0 ? "+" : "")\(event.frames * 1000 / 16_000) ms em \(EventLog.format(seconds))", quiet: true)
            default: break
            }
        }
        let micTrack = try TrackPipeline(name: "microfone", url: micURL, timeline: timeline, onEvent: sink)
        let remoteTrack = try TrackPipeline(name: "remota", url: remoteURL, timeline: timeline, onEvent: sink)

        let micEvents: @Sendable (SourceEvent) -> Void = { events.add($0.kind, track: "microfone", $0.detail) }
        let remoteEvents: @Sendable (SourceEvent) -> Void = { events.add($0.kind, track: "remota", $0.detail) }
        do {
            async let micStart: Void = mic.start(handler: { micTrack.ingest($0) }, onEvent: micEvents)
            async let remoteStart: Void = remote.start(handler: { remoteTrack.ingest($0) }, onEvent: remoteEvents)
            try await micStart
            try await remoteStart
        } catch {
            await mic.stop()
            await remote.stop()
            _ = micTrack.finish()
            _ = remoteTrack.finish()
            throw error
        }
        let watcher = DeviceWatcher(events: events)
        watcher.start()

        let startMemory = Resources.footprintMB()
        let peakMemory = Mutex<Double>(startMemory)
        let startCPU = Resources.cpuSeconds()

        printErr("""
        Gravando em \(options.out.path)
          fonte remota: \(remote.label) · microfone: \(mic.deviceName)
          \(keys.isInteractive ? "p = pausa e continua · q = encerra" : "sem terminal: kill -USR1 \(getpid()) alterna a pausa · kill -INT \(getpid()) encerra")\(options.minutes.map { " · termina sozinho em \($0) min" } ?? "")
        """)

        // Controle: teclas, sinais e tempo.
        let (stream, continuation) = AsyncStream<Control>.makeStream()
        keys.start { key in
            switch key {
            case "p", "P": continuation.yield(.togglePause)
            case "q", "Q": continuation.yield(.quit("tecla q"))
            default: break
            }
        }
        signal(SIGINT, SIG_IGN); signal(SIGTERM, SIG_IGN); signal(SIGUSR1, SIG_IGN)
        let signalSources: [DispatchSourceSignal] = [
            (SIGINT, Control.quit("SIGINT")), (SIGTERM, Control.quit("SIGTERM")), (SIGUSR1, Control.togglePause),
        ].map { signo, control in
            let s = DispatchSource.makeSignalSource(signal: signo, queue: .global())
            s.setEventHandler { continuation.yield(control) }
            s.resume()
            return s
        }
        var durationTimer: DispatchSourceTimer?
        if let minutes = options.minutes {
            let t = DispatchSource.makeTimerSource(queue: .global())
            t.schedule(deadline: .now() + minutes * 60)
            t.setEventHandler { continuation.yield(.quit("tempo (\(minutes) min)")) }
            t.resume()
            durationTimer = t
        }

        // Painel de status e amostragem de memória.
        let statusTimer = DispatchSource.makeTimerSource(queue: .global(qos: .utility))
        let statusEvery = interactive ? 1.0 : 10.0
        let lastNoBuffers = Mutex<[String: Bool]>([:])
        statusTimer.schedule(deadline: .now() + statusEvery, repeating: statusEvery)
        statusTimer.setEventHandler {
            let footprint = Resources.footprintMB()
            peakMemory.withLock { $0 = max($0, footprint) }
            let snapshot = timeline.snapshot()
            let now = HostClock.now()
            let elapsed = snapshot.timelineSeconds(forHost: now)
            let paused = snapshot.isPaused
            let line = String(format: "[%@] %@ mic %@ dB · remota %@ dB · %.0f MB",
                              EventLog.format(elapsed), paused ? "PAUSADO" : "gravando",
                              String(format: "%4.0f", micTrack.status.levelDb), String(format: "%4.0f", remoteTrack.status.levelDb), footprint)
            if interactive { FileHandle.standardError.write(Data(("\r\u{1B}[K" + line).utf8)) } else { printErr(line) }
            if !paused {
                for track in [micTrack, remoteTrack] {
                    let last = track.status.lastArrival
                    let silent = last > 0 && now - last > 3
                    let was = lastNoBuffers.withLock { state -> Bool in let old = state[track.name] ?? false; state[track.name] = silent; return old }
                    if silent && !was {
                        events.add("no-buffers", track: track.name, "3 s sem buffers (queda da fonte)")
                    }
                    if !silent && was {
                        events.add("buffers-back", track: track.name, "a fonte voltou a entregar buffers")
                    }
                }
            }
        }
        statusTimer.resume()

        // Espera pelo encerramento.
        var reason = "desconhecido"
        loop: for await control in stream {
            switch control {
            case .togglePause:
                if timeline.isPaused {
                    timeline.endPause()
                    events.add("resume", "gravação continuou")
                } else {
                    timeline.beginPause()
                    events.add("pause", "gravação pausada")
                }
            case .quit(let why):
                reason = why
                break loop
            }
        }

        // Encerramento.
        let stopHost = HostClock.now()
        statusTimer.cancel()
        durationTimer?.cancel()
        signalSources.forEach { $0.cancel() }
        keys.restore()
        timeline.finish(at: stopHost)
        events.add("stop", "encerrada (\(reason))", host: stopHost, quiet: true)
        watcher.stop()
        await mic.stop()
        await remote.stop()
        let micSummary = micTrack.finish()
        let remoteSummary = remoteTrack.finish()
        let finalTimeline = timeline.snapshot()
        if interactive { FileHandle.standardError.write(Data("\r\u{1B}[K".utf8)) }

        let endMemory = Resources.footprintMB()
        let cpu = Resources.cpuSeconds() - startCPU
        let wall = stopHost - origin
        try writeOutputs(
            mic: micSummary, remote: remoteSummary, timeline: finalTimeline, events: events.all,
            startedAt: startedAt, wall: wall, micSource: mic, remoteSource: remote,
            memory: (startMemory, peakMemory.withLock { max($0, endMemory) }, endMemory), cpu: cpu)
    }

    private func makeRemoteSource() throws -> AudioSource {
        switch options.method {
        case "tap-app":
            if pid_t(options.source) != nil { throw CLIError.message("tap-app espera um bundle ID (como org.mozilla.firefox), não um PID. Para PID use --method tap-pid.") }
            return ProcessTapSource(target: .app(bundleID: options.source), waitSeconds: options.wait)
        case "tap-pid":
            guard let pid = pid_t(options.source) else { throw CLIError.message("tap-pid espera um PID numérico em --source (veja `timbro-spike list`).") }
            return ProcessTapSource(target: .pid(pid), waitSeconds: options.wait)
        case "sck":
            return ScreenCaptureSource(source: options.source)
        default:
            throw CLIError.message("método desconhecido: \(options.method) (use tap-app, tap-pid ou sck)")
        }
    }

    // MARK: Saídas

    private func driftText(_ s: OffsetStats?) -> String {
        guard let s else { return "n/d" }
        return String(format: "%+.2f · %.1f", s.slopeMsPerMinute, s.jitterP95Ms)
    }

    private func writeOutputs(mic: TrackPipeline.Summary, remote: TrackPipeline.Summary, timeline: Timeline, events: [TimelineLog.EventEntry],
                              startedAt: Date, wall: Double, micSource: AudioSource, remoteSource: AudioSource,
                              memory: (start: Double, peak: Double, end: Double), cpu: Double) throws {
        // niveis.csv: RMS a cada 100 ms por faixa, alinhado pela linha do tempo.
        var csv = "t_s,microfone_rms,microfone_dbfs,remota_rms,remota_dbfs\n"
        let blocks = max(mic.levels.count, remote.levels.count)
        for i in 0..<blocks {
            let m = i < mic.levels.count ? mic.levels[i] : 0
            let r = i < remote.levels.count ? remote.levels[i] : 0
            csv += String(format: "%.1f,%.6f,%.1f,%.6f,%.1f\n", Double(i) * 0.1, m, LevelMeter.dbfs(m), r, LevelMeter.dbfs(r))
        }
        try csv.write(to: options.out.appendingPathComponent("niveis.csv"), atomically: true, encoding: .utf8)

        // deriva.csv: desvio bruto do horário de host por buffer, antes das correções.
        var drift = "t_s,faixa,desvio_bruto_ms\n"
        for summary in [mic, remote] {
            for point in summary.offsets { drift += String(format: "%.3f,%@,%.2f\n", point.t, summary.name, point.ms) }
        }
        try drift.write(to: options.out.appendingPathComponent("deriva.csv"), atomically: true, encoding: .utf8)
        var clockOffsets: [String: OffsetStats] = [:]
        for summary in [mic, remote] {
            if let stats = OffsetStats.compute(points: summary.offsets) { clockOffsets[summary.name] = stats }
        }

        // linha-do-tempo.json
        var gaps: [TimelineLog.GapEntry] = []
        var resyncs: [String: TimelineLog.ResyncStats] = [:]
        for summary in [mic, remote] {
            var stats = TimelineLog.ResyncStats(count: 0, insertedFrames: 0, droppedFrames: 0, worstMilliseconds: 0)
            for e in summary.events {
                let length = Double(abs(e.frames)) / 16_000
                switch e.kind {
                case .gap:
                    gaps.append(.init(track: summary.name, kind: "gap", atSeconds: Double(e.atFrame) / 16_000, durationSeconds: length))
                case .leadIn where length >= 0.5, .tail where length >= 0.5:
                    gaps.append(.init(track: summary.name, kind: e.kind.rawValue, atSeconds: Double(e.atFrame) / 16_000, durationSeconds: length))
                case .resync:
                    stats.count += 1
                    if e.frames > 0 { stats.insertedFrames += Int64(e.frames) } else { stats.droppedFrames += Int64(-e.frames) }
                    stats.worstMilliseconds = max(stats.worstMilliseconds, length * 1000)
                default: break
                }
            }
            resyncs[summary.name] = stats
        }
        let pauses = timeline.pauses.compactMap { p -> TimelineLog.PauseEntry? in
            guard let end = p.end else { return nil }
            return .init(atSeconds: timeline.timelineSeconds(forHost: p.start), durationSeconds: end - p.start, hostStart: p.start, hostEnd: end)
        }
        func entry(_ s: TrackPipeline.Summary) -> TimelineLog.TrackEntry {
            .init(file: s.file, frames: s.frames, durationSeconds: s.durationSeconds, firstBufferDelaySeconds: s.firstBufferDelaySeconds,
                  buffers: s.buffers, inputSampleRate: s.inputRate, bytes: s.bytes)
        }
        let duration = timeline.totalDuration
        let log = TimelineLog(
            method: options.method, source: options.source,
            sourceDetail: remoteSource.details, microphone: micSource.details.joined(separator: "; "),
            startedAt: ISO8601DateFormatter().string(from: startedAt), originHostSeconds: timeline.origin,
            wallClockSeconds: wall, durationSeconds: duration,
            format: .init(sampleRate: 16_000, channels: 1, bitsPerSample: 16),
            pauses: pauses, events: events, gaps: gaps, resyncs: resyncs,
            tracks: ["microfone": entry(mic), "remota": entry(remote)],
            resources: .init(memoryStartMB: memory.start, memoryPeakMB: memory.peak, memoryEndMB: memory.end, cpuSeconds: cpu,
                             bytesPerMinute: duration > 0 ? Double(mic.bytes + remote.bytes) / (duration / 60) : 0),
            notes: (mic.errors + remote.errors).map { "erro: \($0)" }
                + [
                    String(format: "primeiro buffer: microfone chegou %.0f ms depois do horário de captura, remota %.0f ms", mic.firstChunkAgeMilliseconds ?? 0, remote.firstChunkAgeMilliseconds ?? 0),
                    String(format: "preenchimento da cauda: microfone %.0f ms, remota %.0f ms", mic.tailPaddingSeconds * 1000, remote.tailPaddingSeconds * 1000),
                ],
            clockOffsets: clockOffsets)
        try log.write(to: options.out)

        // Resumo no terminal.
        func line(_ s: TrackPipeline.Summary) -> String {
            String(format: "  %@  %.2f s · %.1f MB · %d buffers · entrada %@ Hz · começou %.0f ms depois da origem",
                   s.file.padding(toLength: 13, withPad: " ", startingAt: 0), s.durationSeconds, Double(s.bytes) / 1_048_576, s.buffers,
                   s.inputRate.map { String(Int($0)) } ?? "?", (s.firstBufferDelaySeconds ?? 0) * 1000)
        }
        print("""

        Gravação encerrada
          linha do tempo: \(String(format: "%.2f", duration)) s (relógio \(String(format: "%.2f", wall)) s, \(pauses.count) pausa(s) somando \(String(format: "%.2f", pauses.reduce(0) { $0 + $1.durationSeconds })) s)
        \(line(mic))
        \(line(remote))
          diferença de duração: \(String(format: "%.1f", (mic.durationSeconds - remote.durationSeconds) * 1000)) ms
          lacunas: \(gaps.count) · ressincronizações: microfone \(resyncs["microfone"]?.count ?? 0), remota \(resyncs["remota"]?.count ?? 0)
          memória: início \(String(format: "%.0f", memory.start)) MB, pico \(String(format: "%.0f", memory.peak)) MB, fim \(String(format: "%.0f", memory.end)) MB · CPU \(String(format: "%.1f", cpu)) s · \(String(format: "%.1f", (log.resources?.bytesPerMinute ?? 0) / 1_048_576)) MB por minuto (as duas faixas)
          relógio do dispositivo contra o de host (deriva ms/min · jitter p95 ms): microfone \(driftText(clockOffsets["microfone"])) · remota \(driftText(clockOffsets["remota"]))
          arquivos: microfone.caf, remota.caf, linha-do-tempo.json, niveis.csv, deriva.csv
        """)
        if !(mic.errors + remote.errors).isEmpty { printErr("Erros durante a gravação: \((mic.errors + remote.errors).joined(separator: "; "))") }
        printErr("Próximo passo: timbro-spike analyze \(options.out.path)")
    }
}

/// Registra na linha do tempo as mudanças de dispositivo do sistema (microfone padrão, saída padrão, lista de dispositivos).
final class DeviceWatcher: @unchecked Sendable {
    private let events: EventLog
    private let queue = DispatchQueue(label: "timbro.devices")
    private var listeners: [(AudioObjectPropertySelector, AudioObjectPropertyListenerBlock)] = []

    init(events: EventLog) { self.events = events }

    func start() {
        let events = self.events
        for selector in [kAudioHardwarePropertyDefaultInputDevice, kAudioHardwarePropertyDefaultOutputDevice, kAudioHardwarePropertyDevices] {
            var addr = HAL.address(selector)
            let block: AudioObjectPropertyListenerBlock = { _, _ in
                let input = HAL.deviceName(HAL.defaultInputID) ?? "?"
                let output = HAL.deviceName(HAL.defaultOutputID) ?? "?"
                let kind = selector == kAudioHardwarePropertyDevices ? "devices-changed" : (selector == kAudioHardwarePropertyDefaultInputDevice ? "default-input-changed" : "default-output-changed")
                events.add(kind, "entrada padrão: \(input) · saída padrão: \(output)")
            }
            listeners.append((selector, block))
            AudioObjectAddPropertyListenerBlock(HAL.system, &addr, queue, block)
        }
    }

    func stop() {
        for (selector, block) in listeners {
            var addr = HAL.address(selector)
            AudioObjectRemovePropertyListenerBlock(HAL.system, &addr, queue, block)
        }
        listeners = []
    }
}
