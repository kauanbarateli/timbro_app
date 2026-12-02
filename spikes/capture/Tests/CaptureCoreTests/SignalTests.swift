import AVFoundation
import Foundation
import Testing
@testable import CaptureCore

func sineRMS(_ amplitude: Float) -> Float { amplitude / Float(2).squareRoot() }
func sineAmplitude(forRMS rms: Float) -> Float { rms * Float(2).squareRoot() }

/// Gera sinais sintéticos para os testes.
enum Synth {
    static func sine(hz: Double, seconds: Double, rate: Double = 16_000, amplitude: Float = 0.5) -> [Float] {
        let n = Int(seconds * rate)
        return (0..<n).map { amplitude * Float(sin(2 * .pi * hz * Double($0) / rate)) }
    }

    /// Pulso de tom com subida e descida de 5 ms.
    static func beep(hz: Double = 1_000, seconds: Double = 0.2, rate: Double = 16_000, amplitude: Float = 0.5) -> [Float] {
        var s = sine(hz: hz, seconds: seconds, rate: rate, amplitude: amplitude)
        let ramp = Int(0.005 * rate)
        for i in 0..<min(ramp, s.count) {
            let g = Float(i) / Float(ramp)
            s[i] *= g
            s[s.count - 1 - i] *= g
        }
        return s
    }

    static func noise(seconds: Double, rate: Double = 16_000, amplitude: Float = 0.01, seed: UInt64 = 7) -> [Float] {
        var state = seed
        return (0..<Int(seconds * rate)).map { _ in
            state = state &* 6364136223846793005 &+ 1442695040888963407
            let u = Float(state >> 40) / Float(1 << 24) - 0.5
            return u * 2 * amplitude
        }
    }

    /// Coloca `signal` em `at` segundos dentro de um fundo de ruído de `total` segundos.
    static func place(_ signal: [Float], at: Double, total: Double, rate: Double = 16_000, noise amp: Float = 0.002, seed: UInt64 = 7) -> [Float] {
        var out = noise(seconds: total, rate: rate, amplitude: amp, seed: seed)
        let start = Int(at * rate)
        for (i, v) in signal.enumerated() where start + i < out.count { out[start + i] += v }
        return out
    }
}

@Suite("Medidor de nível")
struct LevelMeterTests {
    @Test func senoideTemRMSDeAmplitudeSobreRaizDeDois() {
        var meter = LevelMeter(blockFrames: 1_600)
        meter.feed(Synth.sine(hz: 440, seconds: 1, amplitude: 0.5))
        #expect(meter.blocks.count == 10)
        for rms in meter.blocks { #expect(abs(rms - sineRMS(0.5)) < 0.005) }
    }

    @Test func silencioFicaNoPisoDeMenos120dB() {
        var meter = LevelMeter(blockFrames: 1_600)
        meter.feedSilence(frames: 3_200)
        #expect(meter.blocks == [0, 0])
        #expect(LevelMeter.dbfs(0) == -120)
        #expect(abs(LevelMeter.dbfs(1) - 0) < 1e-6)
    }

    @Test func blocoParcialSoFechaQuandoCompleta() {
        var meter = LevelMeter(blockFrames: 1_600)
        meter.feed(Synth.sine(hz: 440, seconds: 0.05))
        #expect(meter.blocks.isEmpty)
        meter.feed(Synth.sine(hz: 440, seconds: 0.05))
        #expect(meter.blocks.count == 1)
    }

    @Test func fechamentoDescarregaOBlocoParcial() {
        var meter = LevelMeter(blockFrames: 1_600)
        meter.feed(Synth.sine(hz: 440, seconds: 0.15))
        meter.flush()
        #expect(meter.blocks.count == 2)
    }
}

@Suite("CAF PCM 16 bits mono 16 kHz")
struct CAFWriterTests {
    private func temporaryURL() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("caf-\(UUID().uuidString).caf")
    }

    @Test func arquivoFechadoEhLidoPeloAVAudioFile() throws {
        let url = temporaryURL()
        defer { try? FileManager.default.removeItem(at: url) }
        let writer = try CAFWriter(url: url)
        let tone = Synth.sine(hz: 1_000, seconds: 1, amplitude: 0.5)
        try writer.append(tone)
        try writer.appendSilence(frames: 8_000)
        try writer.close()
        #expect(writer.framesWritten == 24_000)

        let file = try AVAudioFile(forReading: url)
        #expect(file.length == 24_000)
        #expect(file.fileFormat.sampleRate == 16_000)
        #expect(file.fileFormat.channelCount == 1)
        #expect(file.fileFormat.commonFormat == .pcmFormatInt16)

        let samples = try AudioFileReader.readMono(url: url)
        #expect(samples.count == 24_000)
        #expect(abs(samples[4] - tone[4]) < 0.001)
        #expect(samples[20_000] == 0)
    }

    @Test func arquivoNaoFechadoContinuaLegivelComoSeOProcessoTivesseCaido() throws {
        let url = temporaryURL()
        defer { try? FileManager.default.removeItem(at: url) }
        let writer = try CAFWriter(url: url)
        try writer.append(Synth.sine(hz: 1_000, seconds: 2))
        // Sem close(): o cabeçalho ficou com o tamanho do bloco de dados desconhecido.
        let samples = try AudioFileReader.readMono(url: url)
        #expect(samples.count == 32_000)
        try writer.close()
    }

    @Test func truncarCortaOExcessoEOArquivoFechadoTemOTamanhoCerto() throws {
        let url = temporaryURL()
        defer { try? FileManager.default.removeItem(at: url) }
        let writer = try CAFWriter(url: url)
        try writer.append(Synth.sine(hz: 1_000, seconds: 2))
        try writer.truncate(toFrames: 24_000)
        try writer.append(Synth.sine(hz: 1_000, seconds: 0.5))
        try writer.close()
        #expect(writer.framesWritten == 32_000)
        #expect(try AudioFileReader.info(url: url).frames == 32_000)
    }

    @Test func amostrasForaDaFaixaSaoLimitadas() throws {
        let url = temporaryURL()
        defer { try? FileManager.default.removeItem(at: url) }
        let writer = try CAFWriter(url: url)
        try writer.append([2.0, -2.0, 0.5])
        try writer.close()
        let samples = try AudioFileReader.readMono(url: url)
        #expect(samples[0] > 0.999)
        #expect(samples[1] < -0.999)
        #expect(abs(samples[2] - 0.5) < 0.001)
    }
}

@Suite("Reamostragem para 16 kHz mono")
struct ResamplerTests {
    @Test func senoideDe48kViraMonoDe16kComAMesmaAmplitude() throws {
        let resampler = MonoResampler(targetRate: 16_000)
        var out: [Float] = []
        let tone = Synth.sine(hz: 1_000, seconds: 2, rate: 48_000, amplitude: 0.5)
        var offset = 0
        while offset < tone.count {
            let n = min(4_096, tone.count - offset)
            out += try resampler.convert(Array(tone[offset ..< offset + n]), inputRate: 48_000)
            offset += n
        }
        #expect(abs(out.count - 32_000) <= 200)
        var meter = LevelMeter(blockFrames: 1_600)
        meter.feed(Array(out[2_000...]))
        let rms = meter.blocks.dropLast().reduce(0, +) / Float(max(1, meter.blocks.count - 1))
        #expect(abs(rms - sineRMS(0.5)) < 0.02)
    }

    @Test func mudancaDeTaxaDeEntradaRecriaOConversor() throws {
        let resampler = MonoResampler(targetRate: 16_000)
        let a = try resampler.convert(Synth.sine(hz: 500, seconds: 0.5, rate: 48_000), inputRate: 48_000)
        let b = try resampler.convert(Synth.sine(hz: 500, seconds: 0.5, rate: 24_000), inputRate: 24_000)
        #expect(a.count > 6_000)
        #expect(b.count > 6_000)
    }

    @Test func taxaIgualASaidaNaoMudaOsDados() throws {
        let resampler = MonoResampler(targetRate: 16_000)
        let tone = Synth.sine(hz: 500, seconds: 0.2)
        #expect(try resampler.convert(tone, inputRate: 16_000) == tone)
    }
}

@Suite("Correlação cruzada e defasagem de bipe")
struct CorrelationTests {
    let rate = 16_000.0

    @Test func acharDefasagemConhecidaDeUmBipe() {
        // Bipe a 5 s na faixa remota e a 5,137 s no microfone (vazamento acústico).
        let remote = Synth.place(Synth.beep(), at: 5.0, total: 12, seed: 1)
        let mic = Synth.place(Synth.beep(amplitude: 0.1), at: 5.137, total: 12, seed: 2)
        let r = BeepAligner.lag(reference: remote, signal: mic, around: 5.1, window: 1.0, maxLag: 1.0, sampleRate: rate)
        #expect(r != nil)
        #expect(abs((r?.lagSeconds ?? 0) - 0.137) < 0.002)
        #expect((r?.coefficient ?? 0) > 0.8)
    }

    @Test func defasagemNegativaQuandoOMicrofoneChegaAntes() {
        let remote = Synth.place(Synth.beep(), at: 5.3, total: 12, seed: 1)
        let mic = Synth.place(Synth.beep(), at: 5.0, total: 12, seed: 2)
        let r = BeepAligner.lag(reference: remote, signal: mic, around: 5.2, window: 1.0, maxLag: 1.0, sampleRate: rate)
        #expect(abs((r?.lagSeconds ?? 0) - (-0.3)) < 0.002)
    }

    @Test func padraoDeTresBipesNaoConfundeOCiclo() {
        var pattern: [Float] = []
        for _ in 0..<3 { pattern += Synth.beep(seconds: 0.15); pattern += [Float](repeating: 0, count: Int(0.2 * rate)) }
        let remote = Synth.place(pattern, at: 3.0, total: 10, seed: 3)
        let mic = Synth.place(pattern, at: 3.043, total: 10, seed: 4)
        let r = BeepAligner.lag(reference: remote, signal: mic, around: 3.5, window: 1.5, maxLag: 1.0, sampleRate: rate)
        #expect(abs((r?.lagSeconds ?? 0) - 0.043) < 0.002)
    }

    @Test func semBipeNaJanelaOCoeficienteFicaBaixo() {
        let remote = Synth.noise(seconds: 10, amplitude: 0.01, seed: 11)
        let mic = Synth.noise(seconds: 10, amplitude: 0.01, seed: 12)
        let r = BeepAligner.lag(reference: remote, signal: mic, around: 5, window: 1.0, maxLag: 1.0, sampleRate: rate)
        #expect((r?.coefficient ?? 0) < 0.5)
    }
}

@Suite("Detecção de bipes")
struct BeepDetectorTests {
    @Test func encontraUmBipeDe1kHzEmRuido() {
        let samples = Synth.place(Synth.beep(hz: 1_000, seconds: 0.3), at: 4.0, total: 10)
        let beeps = BeepDetector().detect(samples)
        #expect(beeps.count == 1)
        #expect(abs((beeps.first?.start ?? 0) - 4.0) < 0.1)
        #expect(abs((beeps.first?.frequency ?? 0) - 1_000) < 40)
    }

    @Test func naoConfundeRuidoComBipe() {
        let beeps = BeepDetector().detect(Synth.noise(seconds: 10, amplitude: 0.2))
        #expect(beeps.isEmpty)
    }

    @Test func tresPulsosViramTresBipesQueOAlinhadorAgrupa() {
        var pattern: [Float] = []
        for _ in 0..<3 { pattern += Synth.beep(seconds: 0.15); pattern += [Float](repeating: 0, count: Int(0.2 * 16_000)) }
        let samples = Synth.place(pattern, at: 2.0, total: 8)
        let beeps = BeepDetector().detect(samples)
        #expect(beeps.count == 3)
        let groups = BeepAligner.group(beeps, maxGap: 1.5)
        #expect(groups.count == 1)
        #expect(abs(groups[0].start - 2.0) < 0.1)
    }

    @Test func variaFrequenciaDoBipeNaoImporta() {
        for hz in [440.0, 800, 2_000, 3_000] {
            let samples = Synth.place(Synth.beep(hz: hz, seconds: 0.25), at: 1.0, total: 4)
            #expect(BeepDetector().detect(samples).count == 1, "falhou em \(hz) Hz")
        }
    }
}

@Suite("Análise de faixas")
struct AnalyzerTests {
    @Test func vazamentoEstimadoComoDiferencaEmDbEntreMicEFaixaRemota() {
        // Remota com fala (tom) a -20 dB; microfone com o mesmo som 30 dB abaixo.
        var remote: [Float] = []
        var mic: [Float] = []
        for _ in 0..<5 {
            remote += Synth.sine(hz: 300, seconds: 1, amplitude: sineAmplitude(forRMS: 0.1))
            mic += Synth.sine(hz: 300, seconds: 1, amplitude: sineAmplitude(forRMS: 0.1) * Float(pow(10.0, -30.0 / 20.0)))
        }
        let leak = LeakEstimator.estimate(mic: mic, remote: remote)
        #expect(leak != nil)
        #expect(abs((leak?.leakDb ?? 0) - (-30)) < 1.0)
    }

    @Test func rmsDeUmTrechoEmDbfs() {
        let s = Synth.sine(hz: 440, seconds: 4, amplitude: 0.5)
        let db = TrackAnalyzer.rmsDbfs(s, from: 1, to: 3, sampleRate: 16_000)
        #expect(abs(db - (-9.03)) < 0.1)
    }
}

@Suite("Análise de uma pasta de gravação")
struct FolderAnalysisTests {
    private func makeFolder() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("analise-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func write(_ samples: [Float], to url: URL) throws {
        let writer = try CAFWriter(url: url)
        try writer.append(samples)
        try writer.close()
    }

    @Test func medeDefasagemEDerivaEntreBipesDoInicioEDoFim() throws {
        let folder = try makeFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        var pattern: [Float] = []
        for _ in 0..<3 { pattern += Synth.beep(seconds: 0.2); pattern += [Float](repeating: 0, count: Int(0.3 * 16_000)) }

        // Faixa remota: bipes em 5 s e 65 s. Microfone: 137 ms depois no início e 177 ms depois no fim (deriva de 40 ms).
        var remote = Synth.noise(seconds: 70, amplitude: 0.002, seed: 21)
        var mic = Synth.noise(seconds: 70, amplitude: 0.002, seed: 22)
        func mix(_ track: inout [Float], _ signal: [Float], at: Double, gain: Float) {
            let start = Int(at * 16_000)
            for (i, v) in signal.enumerated() { track[start + i] += v * gain }
        }
        mix(&remote, pattern, at: 5.0, gain: 1)
        mix(&remote, pattern, at: 65.0, gain: 1)
        mix(&mic, pattern, at: 5.137, gain: 0.2)
        mix(&mic, pattern, at: 65.177, gain: 0.2)
        try write(mic, to: folder.appendingPathComponent("microfone.caf"))
        try write(remote, to: folder.appendingPathComponent("remota.caf"))

        let report = try Analyzer.analyze(folder: folder)
        let micFrames: Int64 = report.mic?.frames ?? 0
        #expect(micFrames == Int64(70 * 16_000))
        #expect(abs(report.durationDifferenceMilliseconds ?? 99) < 0.001)
        #expect(report.beeps.count == 2)
        #expect(report.beeps.allSatisfy { $0.inMic && $0.inRemote })
        let lags = report.beeps.compactMap(\.lagMilliseconds)
        #expect(lags.count == 2)
        #expect(abs(lags[0] - 137) < 3)
        #expect(abs(lags[1] - 177) < 3)
        #expect(abs((report.driftMilliseconds ?? 0) - 40) < 4)
        // Nível do bipe no microfone 14 dB abaixo da remota (ganho 0,2).
        #expect(abs(report.beeps[0].levelDifferenceDb - (-14)) < 1.5)
    }

    @Test func bipeSoNaRemotaNaoGeraDefasagem() throws {
        let folder = try makeFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let remote = Synth.place(Synth.beep(seconds: 0.3), at: 4, total: 10, seed: 31)
        let mic = Synth.noise(seconds: 10, amplitude: 0.002, seed: 32)
        try write(mic, to: folder.appendingPathComponent("microfone.caf"))
        try write(remote, to: folder.appendingPathComponent("remota.caf"))
        let report = try Analyzer.analyze(folder: folder)
        #expect(report.beeps.count == 1)
        #expect(report.beeps[0].inRemote && !report.beeps[0].inMic)
        #expect(report.beeps[0].lagMilliseconds == nil)
        #expect(report.driftMilliseconds == nil)
    }

    @Test func tomLongoOuForaDe1kHzNaoViraBipe() throws {
        let folder = try makeFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        // Remota: zumbido de 1 kHz por 1,2 s (como uma vogal sustentada) e três pulsos de 440 Hz. Nenhum é o bipe de prova.
        var remote = Synth.noise(seconds: 12, amplitude: 0.002, seed: 41)
        var pattern440: [Float] = []
        for _ in 0..<3 { pattern440 += Synth.beep(hz: 440, seconds: 0.2); pattern440 += [Float](repeating: 0, count: Int(0.3 * 16_000)) }
        for (i, v) in Synth.sine(hz: 1_000, seconds: 1.2, amplitude: 0.4).enumerated() { remote[Int(2 * 16_000) + i] += v }
        for (i, v) in pattern440.enumerated() { remote[Int(7 * 16_000) + i] += v }
        try write(Synth.noise(seconds: 12, amplitude: 0.002, seed: 42), to: folder.appendingPathComponent("microfone.caf"))
        try write(remote, to: folder.appendingPathComponent("remota.caf"))
        let report = try Analyzer.analyze(folder: folder)
        #expect(report.beeps.isEmpty)
    }

    @Test func padraoDeBipesNaoEmendaAFalaQueVemDepois() {
        // Pulsos a cada 0,5 s durante 10 s (como tons de voz em sequência) viram vários padrões, não um só.
        let beeps = (0..<20).map { DetectedBeep(start: Double($0) * 0.5, end: Double($0) * 0.5 + 0.2, frequency: 1_000, rmsDbfs: -20) }
        let groups = BeepAligner.group(beeps, maxGap: 1.5)
        #expect(groups.count >= 3)
        #expect(groups.allSatisfy { $0.end - $0.start <= 3.0 })
    }

    @Test func linhaDoTempoVoltaDoJSON() throws {
        let folder = try makeFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let log = TimelineLog(
            method: "tap-pid", source: "123", sourceDetail: ["a"], microphone: "m", startedAt: "2026-12-01T10:00:00Z",
            originHostSeconds: 100, wallClockSeconds: 20, durationSeconds: 15,
            format: .init(sampleRate: 16_000, channels: 1, bitsPerSample: 16),
            pauses: [.init(atSeconds: 5, durationSeconds: 5, hostStart: 105, hostEnd: 110)],
            events: [.init(kind: "pause", track: nil, atSeconds: 5, hostSeconds: 105, detail: "x")],
            gaps: [.init(track: "remota", kind: "gap", atSeconds: 7, durationSeconds: 1.5)],
            resyncs: ["microfone": .init(count: 1, insertedFrames: 10, droppedFrames: 0, worstMilliseconds: 25)],
            tracks: [:], resources: nil, notes: [])
        try log.write(to: folder)
        let back = TimelineLog.load(from: folder)
        #expect(back?.pauses.first?.durationSeconds == 5)
        #expect(back?.gaps.first?.durationSeconds == 1.5)
        #expect(back?.method == "tap-pid")
    }
}

@Suite("Estatísticas do desvio de relógio")
struct OffsetStatisticsTests {
    @Test func retaComJitterDaInclinacaoEJitterResidual() {
        // 600 pontos em 60 s: deriva de 0,5 ms/s (30 ms/min) e jitter de ±3 ms alternado.
        let points = (0..<600).map { i -> (t: Double, ms: Double) in
            let t = Double(i) * 0.1
            return (t, 0.5 * t + (i % 2 == 0 ? 3 : -3))
        }
        let stats = OffsetStats.compute(points: points)
        #expect(abs((stats?.slopeMsPerMinute ?? 0) - 30) < 0.5)
        #expect(abs((stats?.jitterP95Ms ?? 0) - 3) < 0.3)
        #expect(stats?.samples == 600)
    }

    @Test func poucosPontosNaoGeramEstatistica() {
        #expect(OffsetStats.compute(points: [(t: 0, ms: 1)]) == nil)
    }
}
