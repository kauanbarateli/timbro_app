import Foundation

/// RMS por bloco de quadros (100 ms a 16 kHz = 1600 quadros), alimentado em sequência com o que vai para a faixa.
public struct LevelMeter: Sendable {
    public let blockFrames: Int
    /// RMS linear (0 a 1) de cada bloco completo.
    public private(set) var blocks: [Float] = []
    private var sumSquares: Double = 0
    private var count = 0

    public init(blockFrames: Int = 1_600) { self.blockFrames = blockFrames }

    public mutating func feed(_ samples: [Float]) {
        for s in samples {
            sumSquares += Double(s) * Double(s)
            count += 1
            if count == blockFrames { closeBlock() }
        }
    }

    public mutating func feedSilence(frames: Int) {
        var remaining = frames
        while remaining > 0 {
            let n = min(remaining, blockFrames - count)
            count += n
            remaining -= n
            if count == blockFrames { closeBlock() }
        }
    }

    /// Fecha o bloco parcial, se houver.
    public mutating func flush() {
        if count > 0 { closeBlock() }
    }

    private mutating func closeBlock() {
        blocks.append(Float((sumSquares / Double(count)).squareRoot()))
        sumSquares = 0
        count = 0
    }

    /// RMS linear em dBFS, com piso em -120.
    public static func dbfs(_ rms: Float) -> Float {
        rms <= 1e-6 ? -120 : max(-120, 20 * log10(rms))
    }
}
