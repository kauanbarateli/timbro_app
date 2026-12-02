import Foundation

/// Posiciona os buffers de uma faixa na linha do tempo pelo horário de host do primeiro quadro.
///
/// - Buffers contínuos (dentro da tolerância) são encadeados sem mexer.
/// - Um salto para frente vira silêncio (lacuna). Um salto para trás descarta o início do buffer.
/// - O que cai numa pausa não é gravado, e a pausa não deixa lacuna depois de continuar.
///
/// O segundo N do arquivo é, portanto, o segundo N da linha do tempo.
public struct TrackPlacer: Sendable {
    public enum Op: Equatable, Sendable {
        /// Escrever `frames` quadros de silêncio.
        case silence(frames: Int)
        /// Escrever esses quadros do buffer de entrada.
        case samples(Range<Int>)
    }

    public enum EventKind: String, Codable, Sendable {
        /// A faixa só começou depois da origem (ou nunca começou).
        case leadIn
        /// Descontinuidade acima do limiar de lacuna: a fonte deixou de entregar áudio.
        case gap
        /// Desvio entre a tolerância e o limiar de lacuna: o gravador inseriu ou descartou amostras.
        case resync
        /// A fonte parou de entregar antes do fim da gravação.
        case tail
    }

    public struct Event: Equatable, Sendable {
        public var kind: EventKind
        /// Posição, em quadros da faixa, onde o evento aconteceu.
        public var atFrame: Int64
        /// Quadros inseridos (positivo) ou descartados (negativo).
        public var frames: Int
        public init(kind: EventKind, atFrame: Int64, frames: Int) {
            self.kind = kind; self.atFrame = atFrame; self.frames = frames
        }
    }

    public struct Result: Equatable, Sendable {
        public var ops: [Op] = []
        public var events: [Event] = []
    }

    public let sampleRate: Double
    /// Desvio máximo entre o horário de host e a posição contínua antes de corrigir (spec, seção 6: 20 ms).
    public let tolerance: Double
    /// A partir de quantos segundos uma descontinuidade conta como lacuna.
    public let gapThreshold: Double
    public private(set) var framesWritten: Int64 = 0
    public private(set) var hasStarted = false

    public init(sampleRate: Double = 16_000, tolerance: Double = 0.020, gapThreshold: Double = 0.5) {
        self.sampleRate = sampleRate
        self.tolerance = tolerance
        self.gapThreshold = gapThreshold
    }

    private var toleranceFrames: Int64 { Int64((tolerance * sampleRate).rounded()) }

    public mutating func place(hostStart: Double, frameCount: Int, timeline: Timeline) -> Result {
        var result = Result()
        guard frameCount > 0 else { return result }
        let duration = Double(frameCount) / sampleRate
        for interval in timeline.activeIntervals(hostStart: hostStart, hostEnd: hostStart + duration) {
            var lo = Int(((interval.start - hostStart) * sampleRate).rounded())
            var hi = Int(((interval.end - hostStart) * sampleRate).rounded())
            lo = max(0, min(frameCount, lo))
            hi = max(lo, min(frameCount, hi))
            if hi == lo { continue }

            let firstHost = hostStart + Double(lo) / sampleRate
            let expected = Int64((timeline.timelineSeconds(forHost: firstHost) * sampleRate).rounded())
            let delta = expected - framesWritten
            if delta > toleranceFrames {
                let kind: EventKind
                if !hasStarted { kind = .leadIn }
                else if Double(delta) / sampleRate >= gapThreshold { kind = .gap }
                else { kind = .resync }
                result.ops.append(.silence(frames: Int(delta)))
                result.events.append(Event(kind: kind, atFrame: framesWritten, frames: Int(delta)))
                framesWritten += delta
            } else if delta < -toleranceFrames {
                let drop = Int(-delta)
                result.events.append(Event(kind: .resync, atFrame: framesWritten, frames: -drop))
                lo += drop
                if lo >= hi { continue }
            }
            result.ops.append(.samples(lo ..< hi))
            framesWritten += Int64(hi - lo)
            hasStarted = true
        }
        return result
    }

    /// Completa a faixa com silêncio até o fim da linha do tempo, para as duas faixas terminarem juntas.
    public mutating func finish(timeline: Timeline) -> Result {
        var result = Result()
        guard timeline.end != nil else { return result }
        let target = Int64((timeline.totalDuration * sampleRate).rounded())
        let missing = target - framesWritten
        if missing > toleranceFrames {
            result.ops.append(.silence(frames: Int(missing)))
            result.events.append(Event(kind: hasStarted ? .tail : .leadIn, atFrame: framesWritten, frames: Int(missing)))
            framesWritten += missing
        }
        return result
    }
}
