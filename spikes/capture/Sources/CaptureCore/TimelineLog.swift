import Foundation

/// Conteúdo de `linha-do-tempo.json`, escrito pelo `record` e lido pelo `analyze`.
public struct TimelineLog: Codable, Sendable {
    public struct Format: Codable, Sendable {
        public var sampleRate: Double
        public var channels: Int
        public var bitsPerSample: Int

        public init(sampleRate: Double, channels: Int, bitsPerSample: Int) {
            self.sampleRate = sampleRate
            self.channels = channels
            self.bitsPerSample = bitsPerSample
        }
    }

    public struct PauseEntry: Codable, Sendable {
        /// Posição da pausa na linha do tempo (segundos, sem contar as pausas).
        public var atSeconds: Double
        public var durationSeconds: Double
        public var hostStart: Double
        public var hostEnd: Double

        public init(atSeconds: Double, durationSeconds: Double, hostStart: Double, hostEnd: Double) {
            self.atSeconds = atSeconds
            self.durationSeconds = durationSeconds
            self.hostStart = hostStart
            self.hostEnd = hostEnd
        }
    }

    public struct EventEntry: Codable, Sendable {
        public var kind: String
        public var track: String?
        /// Segundos na linha do tempo.
        public var atSeconds: Double
        public var hostSeconds: Double
        public var detail: String

        public init(kind: String, track: String?, atSeconds: Double, hostSeconds: Double, detail: String) {
            self.kind = kind
            self.track = track
            self.atSeconds = atSeconds
            self.hostSeconds = hostSeconds
            self.detail = detail
        }
    }

    public struct GapEntry: Codable, Sendable {
        public var track: String
        public var kind: String
        public var atSeconds: Double
        public var durationSeconds: Double

        public init(track: String, kind: String, atSeconds: Double, durationSeconds: Double) {
            self.track = track
            self.kind = kind
            self.atSeconds = atSeconds
            self.durationSeconds = durationSeconds
        }
    }

    public struct ResyncStats: Codable, Sendable {
        public var count: Int
        public var insertedFrames: Int64
        public var droppedFrames: Int64
        public var worstMilliseconds: Double

        public init(count: Int, insertedFrames: Int64, droppedFrames: Int64, worstMilliseconds: Double) {
            self.count = count
            self.insertedFrames = insertedFrames
            self.droppedFrames = droppedFrames
            self.worstMilliseconds = worstMilliseconds
        }
    }

    public struct TrackEntry: Codable, Sendable {
        public var file: String
        public var frames: Int64
        public var durationSeconds: Double
        /// Atraso entre a origem da linha do tempo e o primeiro buffer da faixa.
        public var firstBufferDelaySeconds: Double?
        public var buffers: Int
        public var inputSampleRate: Double?
        public var bytes: Int64

        public init(file: String, frames: Int64, durationSeconds: Double, firstBufferDelaySeconds: Double?, buffers: Int, inputSampleRate: Double?, bytes: Int64) {
            self.file = file
            self.frames = frames
            self.durationSeconds = durationSeconds
            self.firstBufferDelaySeconds = firstBufferDelaySeconds
            self.buffers = buffers
            self.inputSampleRate = inputSampleRate
            self.bytes = bytes
        }
    }

    public struct Resources: Codable, Sendable {
        public var memoryStartMB: Double
        public var memoryPeakMB: Double
        public var memoryEndMB: Double
        public var cpuSeconds: Double
        public var bytesPerMinute: Double

        public init(memoryStartMB: Double, memoryPeakMB: Double, memoryEndMB: Double, cpuSeconds: Double, bytesPerMinute: Double) {
            self.memoryStartMB = memoryStartMB
            self.memoryPeakMB = memoryPeakMB
            self.memoryEndMB = memoryEndMB
            self.cpuSeconds = cpuSeconds
            self.bytesPerMinute = bytesPerMinute
        }
    }

    public var version = 1
    public var method: String
    public var source: String
    public var sourceDetail: [String]
    public var microphone: String
    public var startedAt: String
    public var originHostSeconds: Double
    public var wallClockSeconds: Double
    public var durationSeconds: Double
    public var format: Format
    public var pauses: [PauseEntry]
    public var events: [EventEntry]
    public var gaps: [GapEntry]
    public var resyncs: [String: ResyncStats]
    public var tracks: [String: TrackEntry]
    public var resources: Resources?
    public var notes: [String]
    public var clockOffsets: [String: OffsetStats]?

    public init(method: String, source: String, sourceDetail: [String], microphone: String, startedAt: String,
                originHostSeconds: Double, wallClockSeconds: Double, durationSeconds: Double, format: Format,
                pauses: [PauseEntry], events: [EventEntry], gaps: [GapEntry], resyncs: [String: ResyncStats],
                tracks: [String: TrackEntry], resources: Resources?, notes: [String], clockOffsets: [String: OffsetStats]? = nil) {
        self.method = method; self.source = source; self.sourceDetail = sourceDetail; self.microphone = microphone
        self.startedAt = startedAt; self.originHostSeconds = originHostSeconds; self.wallClockSeconds = wallClockSeconds
        self.durationSeconds = durationSeconds; self.format = format; self.pauses = pauses; self.events = events
        self.gaps = gaps; self.resyncs = resyncs; self.tracks = tracks; self.resources = resources; self.notes = notes
        self.clockOffsets = clockOffsets
    }

    public static func load(from folder: URL) -> TimelineLog? {
        guard let data = try? Data(contentsOf: folder.appendingPathComponent("linha-do-tempo.json")) else { return nil }
        return try? JSONDecoder().decode(TimelineLog.self, from: data)
    }

    public func write(to folder: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(self).write(to: folder.appendingPathComponent("linha-do-tempo.json"))
    }
}
