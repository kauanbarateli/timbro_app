import Foundation

/// Estatísticas do desvio bruto entre o horário de host e a posição da faixa (sem as correções do gravador).
public struct OffsetStats: Codable, Equatable, Sendable {
    public var samples: Int
    /// Inclinação da reta ajustada: quanto o relógio do dispositivo se afasta do de host, em ms por minuto.
    public var slopeMsPerMinute: Double
    public var medianMs: Double
    public var maxAbsMs: Double
    /// Percentil 95 do resíduo em relação à reta (jitter do horário de cada buffer), em ms.
    public var jitterP95Ms: Double
    public var jitterMaxMs: Double

    public init(samples: Int, slopeMsPerMinute: Double, medianMs: Double, maxAbsMs: Double, jitterP95Ms: Double, jitterMaxMs: Double) {
        self.samples = samples; self.slopeMsPerMinute = slopeMsPerMinute; self.medianMs = medianMs
        self.maxAbsMs = maxAbsMs; self.jitterP95Ms = jitterP95Ms; self.jitterMaxMs = jitterMaxMs
    }

    /// `points`: (segundos na linha do tempo, desvio bruto em ms).
    public static func compute(points: [(t: Double, ms: Double)]) -> OffsetStats? {
        guard points.count >= 2 else { return nil }
        let n = Double(points.count)
        let meanT = points.reduce(0) { $0 + $1.t } / n
        let meanY = points.reduce(0) { $0 + $1.ms } / n
        var sxx = 0.0, sxy = 0.0
        for p in points { sxx += (p.t - meanT) * (p.t - meanT); sxy += (p.t - meanT) * (p.ms - meanY) }
        let slope = sxx > 0 ? sxy / sxx : 0                      // ms por segundo
        let residuals = points.map { abs($0.ms - (meanY + slope * ($0.t - meanT))) }.sorted()
        let sortedY = points.map(\.ms).sorted()
        return OffsetStats(
            samples: points.count, slopeMsPerMinute: slope * 60, medianMs: sortedY[sortedY.count / 2],
            maxAbsMs: sortedY.map(abs).max() ?? 0,
            jitterP95Ms: residuals[Int(Double(residuals.count - 1) * 0.95)], jitterMaxMs: residuals.last ?? 0)
    }
}
