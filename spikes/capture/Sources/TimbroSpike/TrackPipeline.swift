import CaptureCore
import Foundation
import Synchronization

/// Estado lido pelo painel de status sem travar a fila de áudio.
final class TrackStatus: Sendable {
    private struct State { var levelDb: Float = -120; var buffers = 0; var lastArrival = 0.0 }
    private let state = Mutex(State())
    func arrived() { state.withLock { $0.buffers += 1; $0.lastArrival = HostClock.now() } }
    func setLevel(_ db: Float) { state.withLock { $0.levelDb = db } }
    var levelDb: Float { state.withLock { $0.levelDb } }
    var buffers: Int { state.withLock { $0.buffers } }
    var lastArrival: Double { state.withLock { $0.lastArrival } }
}

/// Uma faixa: recebe `AudioChunk`s, reamostra para 16 kHz, posiciona na linha do tempo,
/// escreve o CAF e alimenta o medidor de nível. Tudo numa fila serial própria.
final class TrackPipeline: @unchecked Sendable {
    struct Summary {
        var name: String
        var file: String
        var frames: Int64
        var durationSeconds: Double
        var firstBufferDelaySeconds: Double?
        var firstChunkAgeMilliseconds: Double?
        var buffers: Int
        var inputRate: Double?
        var bytes: Int64
        var events: [TrackPlacer.Event]
        var tailPaddingSeconds: Double
        var levels: [Float]
        var errors: [String]
        var offsets: [(t: Double, ms: Double)]
    }

    let name: String
    let status = TrackStatus()
    private let queue: DispatchQueue
    private let timeline: SharedTimeline
    private let url: URL
    private let writer: CAFWriter
    private let resampler = MonoResampler(targetRate: 16_000)
    private var placer = TrackPlacer(sampleRate: 16_000)
    private var meter = LevelMeter(blockFrames: 1_600)
    private var events: [TrackPlacer.Event] = []
    private var errors: [String] = []
    private var offsets: [(t: Double, ms: Double)] = []
    private var buffers = 0
    private var firstHost: Double?
    private var firstAge: Double?
    private var inputRate: Double?
    private let onEvent: @Sendable (String, TrackPlacer.Event) -> Void

    init(name: String, url: URL, timeline: SharedTimeline, onEvent: @escaping @Sendable (String, TrackPlacer.Event) -> Void) throws {
        self.name = name
        self.url = url
        self.timeline = timeline
        self.onEvent = onEvent
        queue = DispatchQueue(label: "timbro.track.\(name)", qos: .userInitiated)
        writer = try CAFWriter(url: url, sampleRate: 16_000)
    }

    /// Chamado pela fonte, em qualquer fila.
    func ingest(_ chunk: AudioChunk) {
        status.arrived()
        queue.async { self.process(chunk) }
    }

    private func process(_ chunk: AudioChunk) {
        if firstHost == nil {
            firstHost = chunk.hostSeconds
            firstAge = (HostClock.now() - chunk.hostSeconds) * 1000
            inputRate = chunk.sampleRate
        }
        buffers += 1
        let mono: [Float]
        do { mono = try resampler.convert(chunk.samples, inputRate: chunk.sampleRate) }
        catch { errors.append("reamostragem: \(error)"); return }
        guard !mono.isEmpty else { return }
        let result = placer.place(hostStart: chunk.hostSeconds, frameCount: mono.count, timeline: timeline.snapshot())
        apply(result, samples: mono)
    }

    private func apply(_ result: TrackPlacer.Result, samples: [Float]) {
        for event in result.events {
            events.append(event)
            onEvent(name, event)
        }
        for raw in result.rawOffsets {
            offsets.append((t: Double(placer.framesWritten) / 16_000, ms: Double(raw) * 1000 / 16_000))
        }
        do {
            for op in result.ops {
                switch op {
                case .silence(let n):
                    try writer.appendSilence(frames: n)
                    meter.feedSilence(frames: n)
                case .samples(let range):
                    let slice = Array(samples[range])
                    try writer.append(slice)
                    meter.feed(slice)
                }
            }
        } catch {
            errors.append("escrita: \(error)")
        }
        if let last = meter.blocks.last { status.setLevel(LevelMeter.dbfs(last)) }
    }

    /// Completa a cauda com silêncio, fecha o CAF e devolve o resumo. Chamar depois de `timeline.finish`.
    func finish() -> Summary {
        queue.sync {
            let tail = placer.finish(timeline: timeline.snapshot())
            apply(tail, samples: [])
            if let frames = tail.truncateToFrames {
                do { try writer.truncate(toFrames: frames) } catch { errors.append("truncar: \(error)") }
            }
            meter.flush()
            do { try writer.close() } catch { errors.append("fechar: \(error)") }
            let bytes = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int64) ?? nil
            let tailPad = tail.events.filter { $0.kind == .tail }.reduce(0) { $0 + Double($1.frames) / 16_000 }
            return Summary(
                name: name, file: url.lastPathComponent, frames: writer.framesWritten,
                durationSeconds: Double(writer.framesWritten) / 16_000,
                firstBufferDelaySeconds: firstHost.map { $0 - timeline.snapshot().origin },
                firstChunkAgeMilliseconds: firstAge, buffers: buffers, inputRate: inputRate,
                bytes: bytes ?? 0, events: events, tailPaddingSeconds: tailPad, levels: meter.blocks, errors: errors, offsets: offsets)
        }
    }
}

/// Eventos da gravação, com o horário na linha do tempo.
final class EventLog: @unchecked Sendable {
    private let timeline: SharedTimeline
    private let entries = Mutex<[TimelineLog.EventEntry]>([])
    private let interactive: Bool

    init(timeline: SharedTimeline, interactive: Bool) {
        self.timeline = timeline
        self.interactive = interactive
    }

    func add(_ kind: String, track: String? = nil, _ detail: String, host: Double = HostClock.now(), quiet: Bool = false) {
        let t = timeline.snapshot().timelineSeconds(forHost: host)
        entries.withLock {
            $0.append(TimelineLog.EventEntry(kind: kind, track: track, atSeconds: t, hostSeconds: host, detail: detail))
        }
        if !quiet {
            let prefix = interactive ? "\r\u{1B}[K" : ""
            printErr("\(prefix)  [evento] \(Self.format(t)) \(kind)\(track.map { " (\($0))" } ?? ""): \(detail)")
        }
    }

    var all: [TimelineLog.EventEntry] { entries.withLock { $0 } }

    static func format(_ seconds: Double) -> String {
        let total = Int(seconds)
        return String(format: "%02d:%02d.%d", total / 60, total % 60, Int((seconds - Double(total)) * 10))
    }
}
