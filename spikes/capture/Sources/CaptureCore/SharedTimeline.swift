import Foundation
import Synchronization

/// Pedaço de áudio mono em Float32, com o horário de host do primeiro quadro.
public struct AudioChunk: Sendable {
    public var hostSeconds: Double
    public var sampleRate: Double
    public var samples: [Float]
    public init(hostSeconds: Double, sampleRate: Double, samples: [Float]) {
        self.hostSeconds = hostSeconds; self.sampleRate = sampleRate; self.samples = samples
    }
}

/// `Timeline` compartilhada entre as duas faixas e o controle de pausa.
public final class SharedTimeline: Sendable {
    private let state: Mutex<Timeline>

    public init(origin: Double) { state = Mutex(Timeline(origin: origin)) }

    public func snapshot() -> Timeline { state.withLock { $0 } }

    @discardableResult
    public func beginPause(at host: Double = HostClock.now()) -> Bool { state.withLock { $0.beginPause(at: host) } }

    @discardableResult
    public func endPause(at host: Double = HostClock.now()) -> Bool { state.withLock { $0.endPause(at: host) } }

    public func finish(at host: Double = HostClock.now()) { state.withLock { $0.finish(at: host) } }

    public var isPaused: Bool { state.withLock { $0.isPaused } }
}
