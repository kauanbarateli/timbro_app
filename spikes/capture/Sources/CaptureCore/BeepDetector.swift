import Accelerate
import Foundation

public struct DetectedBeep: Equatable, Sendable, Codable {
    public var start: Double
    public var end: Double
    public var frequency: Double
    public var rmsDbfs: Float
    public var duration: Double { end - start }
}

/// Detecta tons puros curtos (bipes) pela concentração de energia num único pico do espectro.
/// Fala tem energia espalhada em várias harmônicas e fica abaixo do limiar de tonalidade.
public struct BeepDetector: Sendable {
    public var sampleRate: Double
    public var frameSize: Int
    public var hop: Int
    /// Fração da energia da banda (150 Hz a 7,5 kHz) que precisa estar no pico (± 2 bins).
    public var minTonality: Float
    public var minDuration: Double
    public var minRmsDbfs: Float

    public init(sampleRate: Double = 16_000, frameSize: Int = 1_024, hop: Int = 512,
                minTonality: Float = 0.65, minDuration: Double = 0.09, minRmsDbfs: Float = -60) {
        self.sampleRate = sampleRate; self.frameSize = frameSize; self.hop = hop
        self.minTonality = minTonality; self.minDuration = minDuration; self.minRmsDbfs = minRmsDbfs
    }

    public func detect(_ x: [Float]) -> [DetectedBeep] {
        let n = frameSize
        guard x.count >= n else { return [] }
        let log2n = vDSP_Length(log2(Double(n)).rounded())
        guard let setup = vDSP_create_fftsetup(log2n, FFTRadix(kFFTRadix2)) else { return [] }
        defer { vDSP_destroy_fftsetup(setup) }

        var window = [Float](repeating: 0, count: n)
        vDSP_hann_window(&window, vDSP_Length(n), Int32(vDSP_HANN_NORM))
        let binWidth = sampleRate / Double(n)
        let lowBin = max(2, Int(150 / binWidth))
        let highBin = min(n / 2 - 3, Int(7_500 / binWidth))

        var windowed = [Float](repeating: 0, count: n)
        var real = [Float](repeating: 0, count: n / 2)
        var imag = [Float](repeating: 0, count: n / 2)
        var mags = [Float](repeating: 0, count: n / 2)

        struct Frame { var tonal: Bool; var bin: Int; var rmsDbfs: Float }
        let frameCount = (x.count - n) / hop + 1
        var frames: [Frame] = []
        frames.reserveCapacity(frameCount)

        for f in 0..<frameCount {
            let start = f * hop
            var energy: Float = 0
            x.withUnsafeBufferPointer { src in
                vDSP_vmul(src.baseAddress! + start, 1, window, 1, &windowed, 1, vDSP_Length(n))
                vDSP_svesq(src.baseAddress! + start, 1, &energy, vDSP_Length(n))
            }
            let rmsDb = LevelMeter.dbfs((energy / Float(n)).squareRoot())
            if rmsDb < minRmsDbfs { frames.append(Frame(tonal: false, bin: 0, rmsDbfs: rmsDb)); continue }

            real.withUnsafeMutableBufferPointer { rp in
                imag.withUnsafeMutableBufferPointer { ip in
                    var split = DSPSplitComplex(realp: rp.baseAddress!, imagp: ip.baseAddress!)
                    windowed.withUnsafeBufferPointer { wp in
                        wp.baseAddress!.withMemoryRebound(to: DSPComplex.self, capacity: n / 2) { cp in
                            vDSP_ctoz(cp, 2, &split, 1, vDSP_Length(n / 2))
                        }
                    }
                    vDSP_fft_zrip(setup, &split, 1, log2n, FFTDirection(FFT_FORWARD))
                    vDSP_zvmags(&split, 1, &mags, 1, vDSP_Length(n / 2))
                }
            }
            var total: Float = 0
            var peakBin = lowBin
            var peakValue: Float = 0
            for k in lowBin...highBin {
                total += mags[k]
                if mags[k] > peakValue { peakValue = mags[k]; peakBin = k }
            }
            var peakEnergy: Float = 0
            for k in max(lowBin, peakBin - 2)...min(highBin, peakBin + 2) { peakEnergy += mags[k] }
            let tonality = total > 0 ? peakEnergy / total : 0
            frames.append(Frame(tonal: tonality >= minTonality, bin: peakBin, rmsDbfs: rmsDb))
        }

        // Agrupa quadros tonais consecutivos com o mesmo pico.
        var beeps: [DetectedBeep] = []
        var runStart: Int?
        var runBin = 0
        var runEnergy: Float = -120
        func closeRun(upTo last: Int) {
            guard let s = runStart else { return }
            let hopSeconds = Double(hop) / sampleRate
            let first = Double(s) * hopSeconds + Double(n) / 2 / sampleRate - hopSeconds / 2
            let end = Double(last) * hopSeconds + Double(n) / 2 / sampleRate + hopSeconds / 2
            if end - first >= minDuration {
                beeps.append(DetectedBeep(start: first, end: end, frequency: Double(runBin) * binWidth, rmsDbfs: runEnergy))
            }
            runStart = nil
        }
        for (i, fr) in frames.enumerated() {
            if fr.tonal {
                if runStart != nil, abs(fr.bin - runBin) <= 3 {
                    runEnergy = max(runEnergy, fr.rmsDbfs)
                } else {
                    closeRun(upTo: i - 1)
                    runStart = i; runBin = fr.bin; runEnergy = fr.rmsDbfs
                }
            } else {
                closeRun(upTo: i - 1)
            }
        }
        closeRun(upTo: frames.count - 1)
        return beeps
    }
}
