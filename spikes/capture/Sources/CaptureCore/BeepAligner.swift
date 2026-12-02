import Foundation

/// Envelope de energia a 1 kHz (RMS em janelas de 4 ms), usado para comparar o formato de um bipe
/// entre duas faixas sem depender da fase do tom.
enum Envelope {
    static let rate = 1_000.0

    /// Envelope de `samples[start ..< start + count]`; fora do vetor vale zero.
    static func make(_ samples: [Float], start: Int, count: Int, sampleRate: Double) -> [Float] {
        let hop = max(1, Int(sampleRate / rate))
        let win = hop * 4
        let n = count / hop
        var out = [Float](repeating: 0, count: n)
        for i in 0..<n {
            let a = start + i * hop
            var sum: Float = 0
            var c = 0
            for j in a..<(a + win) where j >= 0 && j < samples.count {
                sum += samples[j] * samples[j]
                c += 1
            }
            out[i] = c > 0 ? (sum / Float(win)).squareRoot() : 0
        }
        return out
    }
}

public struct LagResult: Equatable, Sendable {
    /// Quanto o `signal` atrasa em relação ao `reference`, em segundos. Positivo: o evento aparece mais tarde no `signal`.
    public var lagSeconds: Double
    /// Coeficiente de correlação normalizada dos envelopes no pico, de -1 a 1.
    public var coefficient: Double
}

public struct BeepGroup: Equatable, Sendable {
    public var start: Double
    public var end: Double
    public var count: Int
    public var center: Double { (start + end) / 2 }
}

public enum BeepAligner {
    /// Defasagem de um evento (bipe) entre duas faixas, por correlação cruzada dos envelopes.
    ///
    /// - Parameters:
    ///   - around: centro da janela, em segundos, no tempo do `reference`.
    ///   - window: tamanho total da janela do `reference`.
    ///   - maxLag: defasagem máxima procurada, para os dois lados.
    public static func lag(reference: [Float], signal: [Float], around: Double, window: Double, maxLag: Double, sampleRate: Double) -> LagResult? {
        let t0 = around - window / 2
        let startSample = Int((t0 * sampleRate).rounded())
        let count = Int(window * sampleRate)
        let L = Int((maxLag * Envelope.rate).rounded())
        let x = Envelope.make(reference, start: startSample, count: count, sampleRate: sampleRate)
        let extra = Int(Double(L) / Envelope.rate * sampleRate)
        let yFull = Envelope.make(signal, start: startSample - extra, count: count + 2 * extra, sampleRate: sampleRate)
        let n = x.count
        guard n > 0, yFull.count >= n + 2 * L - 2 else { return nil }
        let xMean = x.reduce(0, +) / Float(n)
        let yMean = yFull.reduce(0, +) / Float(yFull.count)
        let xd = x.map { $0 - xMean }
        let yd = yFull.map { $0 - yMean }
        let xNorm = xd.reduce(0) { $0 + $1 * $1 }.squareRoot()
        guard xNorm > 1e-9 else { return nil }
        // Soma acumulada de y² para a norma local de cada deslocamento.
        var cumulative = [Double](repeating: 0, count: yd.count + 1)
        for i in 0..<yd.count { cumulative[i + 1] = cumulative[i] + Double(yd[i]) * Double(yd[i]) }

        var ncc = [Double](repeating: 0, count: 2 * L + 1)
        for k in 0...(2 * L) {
            guard k + n <= yd.count else { break }
            var dot: Float = 0
            for i in 0..<n { dot += xd[i] * yd[i + k] }
            let yNorm = (cumulative[k + n] - cumulative[k]).squareRoot()
            ncc[k] = yNorm > 1e-9 ? Double(dot) / (Double(xNorm) * yNorm) : 0
        }
        guard let best = ncc.indices.max(by: { ncc[$0] < ncc[$1] }) else { return nil }
        var offset = 0.0
        if best > 0, best < ncc.count - 1 {
            let a = ncc[best - 1], b = ncc[best], c = ncc[best + 1]
            let denom = a - 2 * b + c
            if abs(denom) > 1e-12 { offset = 0.5 * (a - c) / denom }
        }
        return LagResult(lagSeconds: (Double(best - L) + offset) / Envelope.rate, coefficient: ncc[best])
    }

    /// Junta bipes separados por no máximo `maxGap` segundos num único padrão. Um padrão não passa de `maxSpan`
    /// segundos do primeiro ao último bipe (o de prova tem 3 pulsos em 1,4 s), para uma sequência de falsos
    /// positivos não virar um padrão só.
    public static func group(_ beeps: [DetectedBeep], maxGap: Double, maxSpan: Double = 3) -> [BeepGroup] {
        var groups: [BeepGroup] = []
        for beep in beeps.sorted(by: { $0.start < $1.start }) {
            if var last = groups.last, beep.start - last.end <= maxGap, beep.end - last.start <= maxSpan {
                last.end = max(last.end, beep.end)
                last.count += 1
                groups[groups.count - 1] = last
            } else {
                groups.append(BeepGroup(start: beep.start, end: beep.end, count: 1))
            }
        }
        return groups
    }
}
