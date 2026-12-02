import Foundation

public enum TrackAnalyzer {
    /// RMS em dBFS de `samples[from ..< to]` (segundos).
    public static func rmsDbfs(_ samples: [Float], from: Double, to: Double, sampleRate: Double) -> Double {
        let a = max(0, Int((from * sampleRate).rounded()))
        let b = min(samples.count, Int((to * sampleRate).rounded()))
        guard b > a else { return -120 }
        var sum = 0.0
        for i in a..<b { sum += Double(samples[i]) * Double(samples[i]) }
        let rms = (sum / Double(b - a)).squareRoot()
        return rms <= 1e-6 ? -120 : max(-120, 20 * log10(rms))
    }

    /// RMS em dBFS de cada bloco de `blockSeconds`.
    public static func blockLevels(_ samples: [Float], blockSeconds: Double, sampleRate: Double) -> [Float] {
        var meter = LevelMeter(blockFrames: max(1, Int(blockSeconds * sampleRate)))
        meter.feed(samples)
        meter.flush()
        return meter.blocks.map(LevelMeter.dbfs)
    }
}

public struct LeakEstimate: Equatable, Sendable, Codable {
    /// Mediana de (nível do microfone − nível da faixa remota) nos blocos em que a remota está ativa. Perto de -∞: sem vazamento.
    public var leakDb: Double
    /// Mediana do nível do microfone enquanto a remota está ativa.
    public var micDuringRemoteDb: Double
    /// Piso de ruído do microfone (percentil 10).
    public var micFloorDb: Double
    public var activeBlocks: Int
    /// Quantos dB o microfone fica acima do próprio piso enquanto a remota fala. Abaixo de uns 3 dB, o vazamento não aparece.
    public var micAboveFloorDb: Double { micDuringRemoteDb - micFloorDb }
}

public enum LeakEstimator {
    public static func estimate(mic: [Float], remote: [Float], sampleRate: Double = 16_000) -> LeakEstimate? {
        let m = TrackAnalyzer.blockLevels(mic, blockSeconds: 0.1, sampleRate: sampleRate)
        let r = TrackAnalyzer.blockLevels(remote, blockSeconds: 0.1, sampleRate: sampleRate)
        let n = min(m.count, r.count)
        guard n >= 10 else { return nil }
        let sortedRemote = r.prefix(n).sorted()
        let p90 = Double(sortedRemote[Int(Double(n - 1) * 0.9)])
        let threshold = max(-45, p90 - 30)
        var diffs: [Double] = []
        var micActive: [Double] = []
        for i in 0..<n where Double(r[i]) >= threshold {
            diffs.append(Double(m[i]) - Double(r[i]))
            micActive.append(Double(m[i]))
        }
        guard diffs.count >= 10 else { return nil }
        let floorDb = Double(m.prefix(n).sorted()[Int(Double(n - 1) * 0.1)])
        return LeakEstimate(leakDb: median(diffs), micDuringRemoteDb: median(micActive), micFloorDb: floorDb, activeBlocks: diffs.count)
    }

    private static func median(_ v: [Double]) -> Double {
        let s = v.sorted()
        return s[s.count / 2]
    }
}

public struct BeepMeasurement: Codable, Sendable {
    public var atSeconds: Double
    public var beeps: Int
    /// Quanto o bipe do microfone atrasa em relação ao da faixa remota, em ms. nil se não houver bipe nas duas faixas.
    public var lagMilliseconds: Double?
    public var coefficient: Double?
    public var micLevelDbfs: Double
    public var remoteLevelDbfs: Double
    /// Nível do bipe no microfone menos o nível na faixa remota, em dB.
    public var levelDifferenceDb: Double { micLevelDbfs - remoteLevelDbfs }
    public var inMic: Bool
    public var inRemote: Bool
}

public struct TrackReport: Codable, Sendable {
    public var file: String
    public var frames: Int64
    public var sampleRate: Double
    public var durationSeconds: Double
    public var rmsDbfs: Double
    public var peak: Float
}

public struct SpanLevel: Codable, Sendable {
    public var fromSeconds: Double
    public var toSeconds: Double
    public var micDbfs: Double
    public var remoteDbfs: Double
}

public struct AnalysisReport: Codable, Sendable {
    public var folder: String
    public var mic: TrackReport?
    public var remote: TrackReport?
    public var durationDifferenceMilliseconds: Double?
    public var beeps: [BeepMeasurement]
    /// Atraso do último bipe menos o do primeiro, em ms (deriva entre as faixas ao longo da gravação).
    public var driftMilliseconds: Double?
    public var driftSpanSeconds: Double?
    public var leak: LeakEstimate?
    public var windows: [SpanLevel]
    public var spans: [SpanLevel]
}

public enum Analyzer {
    /// `beepHz` é a faixa de frequência aceita para o bipe de prova (o `beep` gera 1 kHz). Sem esse filtro, trechos
    /// tonais de voz (vogais sustentadas) viravam "bipes" e o agrupamento emendava a fala inteira num padrão só.
    public static func analyze(folder: URL, windowSeconds: Double = 10, spans: [ClosedRange<Double>] = [],
                               beepHz: ClosedRange<Double> = 850...1_150) throws -> AnalysisReport {
        let micURL = folder.appendingPathComponent("microfone.caf")
        let remoteURL = folder.appendingPathComponent("remota.caf")
        let fm = FileManager.default
        var report = AnalysisReport(folder: folder.path, mic: nil, remote: nil, durationDifferenceMilliseconds: nil,
                                    beeps: [], driftMilliseconds: nil, driftSpanSeconds: nil, leak: nil, windows: [], spans: [])
        var micSamples: [Float] = []
        var remoteSamples: [Float] = []
        var rate = 16_000.0

        if fm.fileExists(atPath: micURL.path) {
            let info = try AudioFileReader.info(url: micURL)
            micSamples = try AudioFileReader.readMono(url: micURL)
            rate = info.sampleRate
            report.mic = trackReport(file: micURL.lastPathComponent, info: info, samples: micSamples)
        }
        if fm.fileExists(atPath: remoteURL.path) {
            let info = try AudioFileReader.info(url: remoteURL)
            remoteSamples = try AudioFileReader.readMono(url: remoteURL)
            rate = info.sampleRate
            report.remote = trackReport(file: remoteURL.lastPathComponent, info: info, samples: remoteSamples)
        }
        if let m = report.mic, let r = report.remote {
            report.durationDifferenceMilliseconds = (m.durationSeconds - r.durationSeconds) * 1000
        }

        // Níveis por janela e por trecho pedido.
        let duration = max(report.mic?.durationSeconds ?? 0, report.remote?.durationSeconds ?? 0)
        var t = 0.0
        while t < duration {
            let end = min(duration, t + windowSeconds)
            report.windows.append(SpanLevel(fromSeconds: t, toSeconds: end,
                                            micDbfs: TrackAnalyzer.rmsDbfs(micSamples, from: t, to: end, sampleRate: rate),
                                            remoteDbfs: TrackAnalyzer.rmsDbfs(remoteSamples, from: t, to: end, sampleRate: rate)))
            t = end
        }
        for s in spans {
            report.spans.append(SpanLevel(fromSeconds: s.lowerBound, toSeconds: s.upperBound,
                                          micDbfs: TrackAnalyzer.rmsDbfs(micSamples, from: s.lowerBound, to: s.upperBound, sampleRate: rate),
                                          remoteDbfs: TrackAnalyzer.rmsDbfs(remoteSamples, from: s.lowerBound, to: s.upperBound, sampleRate: rate)))
        }

        // Bipes: detecta nas duas faixas, agrupa por proximidade no tempo e mede a defasagem onde há nas duas.
        guard !micSamples.isEmpty, !remoteSamples.isEmpty else { return report }
        let detector = BeepDetector(sampleRate: rate)
        // Um pulso do bipe de prova dura 200 ms; tons bem mais curtos ou mais longos não são o bipe.
        func isBeep(_ b: DetectedBeep) -> Bool { beepHz.contains(b.frequency) && (0.12...0.45).contains(b.duration) }
        let micBeeps = detector.detect(micSamples).filter(isBeep)
        let remoteBeeps = detector.detect(remoteSamples).filter(isBeep)
        let all = (micBeeps + remoteBeeps)
        for group in BeepAligner.group(all, maxGap: 1.5) {
            let inMic = micBeeps.contains { $0.start >= group.start - 1 && $0.end <= group.end + 1 }
            let inRemote = remoteBeeps.contains { $0.start >= group.start - 1 && $0.end <= group.end + 1 }
            let window = max(1.5, group.end - group.start + 1.0)
            let lag = (inMic && inRemote)
                ? BeepAligner.lag(reference: remoteSamples, signal: micSamples, around: group.center, window: window, maxLag: 1.0, sampleRate: rate)
                : nil
            let from = group.start - 0.05, to = group.end + 0.05
            report.beeps.append(BeepMeasurement(
                atSeconds: group.start, beeps: group.count,
                lagMilliseconds: lag.map { $0.lagSeconds * 1000 }, coefficient: lag?.coefficient,
                micLevelDbfs: peakBlockDbfs(micSamples, from: from, to: to, sampleRate: rate),
                remoteLevelDbfs: peakBlockDbfs(remoteSamples, from: from, to: to, sampleRate: rate),
                inMic: inMic, inRemote: inRemote))
        }
        let measured = report.beeps.filter { $0.lagMilliseconds != nil && ($0.coefficient ?? 0) > 0.5 }
        if let first = measured.first, let last = measured.last, measured.count >= 2,
           let a = first.lagMilliseconds, let b = last.lagMilliseconds {
            report.driftMilliseconds = b - a
            report.driftSpanSeconds = last.atSeconds - first.atSeconds
        }
        report.leak = LeakEstimator.estimate(mic: micSamples, remote: remoteSamples, sampleRate: rate)
        return report
    }

    /// Maior nível RMS de 50 ms dentro do intervalo, em dBFS (o bipe é curto: a média do trecho o diluiria).
    private static func peakBlockDbfs(_ s: [Float], from: Double, to: Double, sampleRate: Double) -> Double {
        let a = max(0, Int(from * sampleRate)), b = min(s.count, Int(to * sampleRate))
        guard b > a else { return -120 }
        let levels = TrackAnalyzer.blockLevels(Array(s[a..<b]), blockSeconds: 0.05, sampleRate: sampleRate)
        return Double(levels.max() ?? -120)
    }

    private static func trackReport(file: String, info: AudioFileReader.Info, samples: [Float]) -> TrackReport {
        TrackReport(file: file, frames: info.frames, sampleRate: info.sampleRate, durationSeconds: info.durationSeconds,
                    rmsDbfs: TrackAnalyzer.rmsDbfs(samples, from: 0, to: info.durationSeconds, sampleRate: info.sampleRate),
                    peak: samples.reduce(0) { max($0, abs($1)) })
    }
}
