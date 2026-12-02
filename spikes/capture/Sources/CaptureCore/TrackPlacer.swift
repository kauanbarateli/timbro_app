import Foundation

/// Posiciona os buffers de uma faixa na linha do tempo pelo horário de host do primeiro quadro.
///
/// - Buffers contínuos são encadeados sem mexer. O jitter do horário de cada buffer (comum no
///   `AVAudioEngine`) não vira correção: só um desvio que se mantém (média dos últimos buffers
///   acima da tolerância) insere ou descarta amostras. É o "desvio acima de 20 ms" da especificação,
///   sem picotar a fala a cada buffer atrasado.
/// - Um salto grande (≥ `immediateThreshold`) é corrigido na hora. Acima de `gapThreshold` é lacuna.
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
        /// Desvio sustentado entre a tolerância e o limiar de lacuna: o gravador inseriu ou descartou amostras.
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
        /// Desvio bruto do horário de host em relação à faixa sem correções, em quadros (positivo: o relógio
        /// do dispositivo anda mais devagar que o de host). Um por buffer, depois do início da faixa.
        public var rawOffsets: [Int64] = []
        /// Quando a faixa passou do fim da linha do tempo: tamanho final, em quadros, para cortar o excesso.
        public var truncateToFrames: Int64?
    }

    public let sampleRate: Double
    /// Desvio máximo entre o horário de host e a posição contínua antes de corrigir (spec, seção 6: 20 ms).
    public let tolerance: Double
    /// A partir de quantos segundos uma descontinuidade conta como lacuna.
    public let gapThreshold: Double
    /// Desvio a partir do qual a correção é imediata, sem esperar a média.
    public let immediateThreshold: Double
    public let smoothingWindow: Int
    public let minSamplesToCorrect: Int
    public private(set) var framesWritten: Int64 = 0
    public private(set) var hasStarted = false
    private var corrections: Int64 = 0
    private var history: [Int64] = []
    private var pendingDrop: Int64 = 0

    public init(sampleRate: Double = 16_000, tolerance: Double = 0.020, gapThreshold: Double = 0.5,
                immediateThreshold: Double = 0.1, smoothingWindow: Int = 10, minSamplesToCorrect: Int = 4) {
        self.sampleRate = sampleRate
        self.tolerance = tolerance
        self.gapThreshold = gapThreshold
        self.immediateThreshold = immediateThreshold
        self.smoothingWindow = smoothingWindow
        self.minSamplesToCorrect = minSamplesToCorrect
    }

    private func frames(_ seconds: Double) -> Int64 { Int64((seconds * sampleRate).rounded()) }

    public mutating func place(hostStart: Double, frameCount: Int, timeline: Timeline) -> Result {
        var result = Result()
        guard frameCount > 0 else { return result }
        let duration = Double(frameCount) / sampleRate
        let toleranceFrames = frames(tolerance)
        let immediateFrames = frames(immediateThreshold)
        let gapFrames = frames(gapThreshold)

        for interval in timeline.activeIntervals(hostStart: hostStart, hostEnd: hostStart + duration) {
            var lo = Int(((interval.start - hostStart) * sampleRate).rounded())
            var hi = Int(((interval.end - hostStart) * sampleRate).rounded())
            lo = max(0, min(frameCount, lo))
            hi = max(lo, min(frameCount, hi))
            if hi == lo { continue }

            // Descarte pendente de uma correção que não coube no buffer anterior.
            if pendingDrop > 0 {
                let d = min(pendingDrop, Int64(hi - lo))
                lo += Int(d)
                pendingDrop -= d
                if lo >= hi { continue }
            }

            let firstHost = hostStart + Double(lo) / sampleRate
            let expected = frames(timeline.timelineSeconds(forHost: firstHost))
            let delta = expected - framesWritten

            if !hasStarted {
                if delta > toleranceFrames {
                    result.ops.append(.silence(frames: Int(delta)))
                    result.events.append(Event(kind: .leadIn, atFrame: framesWritten, frames: Int(delta)))
                    framesWritten += delta
                    corrections += delta
                }
            } else {
                result.rawOffsets.append(delta + corrections)
                if abs(delta) >= immediateFrames {
                    // Salto grande: corrige agora e esquece o histórico.
                    history.removeAll()
                    if delta > 0 {
                        let kind: EventKind = delta >= gapFrames ? .gap : .resync
                        result.ops.append(.silence(frames: Int(delta)))
                        result.events.append(Event(kind: kind, atFrame: framesWritten, frames: Int(delta)))
                        framesWritten += delta
                        corrections += delta
                    } else {
                        let drop = -delta
                        result.events.append(Event(kind: .resync, atFrame: framesWritten, frames: -Int(drop)))
                        corrections -= drop
                        let d = min(drop, Int64(hi - lo))
                        lo += Int(d)
                        pendingDrop += drop - d
                        if lo >= hi { continue }
                    }
                } else {
                    history.append(delta)
                    if history.count > smoothingWindow { history.removeFirst() }
                    if history.count >= minSamplesToCorrect {
                        let m = Self.mean(history)
                        if abs(m) > toleranceFrames {
                            history = history.map { $0 - m }
                            if m > 0 {
                                result.ops.append(.silence(frames: Int(m)))
                                result.events.append(Event(kind: .resync, atFrame: framesWritten, frames: Int(m)))
                                framesWritten += m
                                corrections += m
                            } else {
                                let drop = -m
                                result.events.append(Event(kind: .resync, atFrame: framesWritten, frames: -Int(drop)))
                                corrections -= drop
                                let d = min(drop, Int64(hi - lo))
                                lo += Int(d)
                                pendingDrop += drop - d
                                if lo >= hi { continue }
                            }
                        }
                    }
                }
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
        let target = frames(timeline.totalDuration)
        let missing = target - framesWritten
        if missing < 0 {
            result.truncateToFrames = target
            framesWritten = target
        } else if missing > 0 {
            result.ops.append(.silence(frames: Int(missing)))
            // Só vira evento quando passa da tolerância: abaixo disso é arredondamento do último buffer.
            if missing > frames(tolerance) || !hasStarted {
                result.events.append(Event(kind: hasStarted ? .tail : .leadIn, atFrame: framesWritten, frames: Int(missing)))
            }
            framesWritten += missing
        }
        return result
    }

    private static func mean(_ values: [Int64]) -> Int64 {
        Int64((Double(values.reduce(0, +)) / Double(values.count)).rounded())
    }
}
