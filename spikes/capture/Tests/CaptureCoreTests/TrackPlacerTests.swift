import Testing
@testable import CaptureCore

/// Simula uma fonte de áudio entregando buffers de `bufferFrames` quadros a 16 kHz,
/// e devolve quantos quadros cada faixa teria depois de aplicar as operações do posicionador.
private struct FakeTrack {
    var placer: TrackPlacer
    /// Quadros escritos, registrando onde há "som" (1) e silêncio inserido (0).
    var written: [UInt8] = []

    init(sampleRate: Double = 16_000) {
        placer = TrackPlacer(sampleRate: sampleRate)
    }

    mutating func apply(_ result: TrackPlacer.Result) {
        for op in result.ops {
            switch op {
            case .silence(let n): written.append(contentsOf: repeatElement(0, count: n))
            case .samples(let r): written.append(contentsOf: repeatElement(1, count: r.count))
            }
        }
    }

    /// Entrega buffers contínuos de `frames` quadros começando em `hostStart`.
    mutating func feed(from hostStart: Double, seconds: Double, bufferFrames: Int, timeline: Timeline, skipping: ClosedRange<Double>? = nil) {
        let rate = placer.sampleRate
        let total = Int(seconds * rate)
        var offset = 0
        while offset < total {
            let n = min(bufferFrames, total - offset)
            let start = hostStart + Double(offset) / rate
            if let skip = skipping, skip.contains(start) { offset += n; continue }
            apply(placer.place(hostStart: start, frameCount: n, timeline: timeline))
            offset += n
        }
    }
}

@Suite("Linha do tempo e pausas")
struct TimelineTests {
    @Test func semPausasATimelineEhOTempoDoHost() {
        let t = Timeline(origin: 100)
        #expect(t.timelineSeconds(forHost: 100) == 0)
        #expect(t.timelineSeconds(forHost: 112.5) == 12.5)
    }

    @Test func pausaFechadaDescontaDuracaoDepoisDelaEFicaCongeladaDentro() throws {
        var t = Timeline(origin: 100)
        let began = t.beginPause(at: 110)
        let ended = t.endPause(at: 115)
        #expect(began && ended)
        #expect(t.timelineSeconds(forHost: 109) == 9)
        #expect(t.timelineSeconds(forHost: 112) == 10)          // dentro da pausa: congelada
        #expect(t.timelineSeconds(forHost: 120) == 15)          // 20 s de host menos 5 s de pausa
    }

    @Test func pausaAbertaContaAteOFimDaGravacao() {
        var t = Timeline(origin: 0)
        let began = t.beginPause(at: 4)
        #expect(began)
        #expect(t.isPaused)
        #expect(t.timelineSeconds(forHost: 10) == 4)
        let beganAgain = t.beginPause(at: 6)                    // já está pausada
        #expect(!beganAgain)
        let ended = t.endPause(at: 8)
        #expect(ended)
        let endedAgain = t.endPause(at: 9)                      // não está pausada
        #expect(!endedAgain)
        #expect(t.timelineSeconds(forHost: 10) == 6)
    }

    @Test func intervalosAtivosRecortamAPausa() {
        var t = Timeline(origin: 0)
        _ = t.beginPause(at: 10); _ = t.endPause(at: 20)
        _ = t.beginPause(at: 30); _ = t.endPause(at: 31)
        let a = t.activeIntervals(hostStart: 8, hostEnd: 33)
        #expect(a.count == 3)
        #expect(a[0].start == 8 && a[0].end == 10)
        #expect(a[1].start == 20 && a[1].end == 30)
        #expect(a[2].start == 31 && a[2].end == 33)
        #expect(t.activeIntervals(hostStart: 12, hostEnd: 18).isEmpty)
    }

    @Test func intervalosAtivosRespeitamOrigemEFim() {
        var t = Timeline(origin: 5)
        t.finish(at: 15)
        let a = t.activeIntervals(hostStart: 0, hostEnd: 20)
        #expect(a.count == 1)
        #expect(a[0].start == 5 && a[0].end == 15)
    }

    @Test func duracaoTotalDescontaAsPausas() {
        var t = Timeline(origin: 0)
        _ = t.beginPause(at: 60); _ = t.endPause(at: 90)
        t.finish(at: 300)
        #expect(t.totalDuration == 270)
    }
}

@Suite("Posicionamento por horário de host")
struct TrackPlacerTests {
    let rate = 16_000.0

    @Test func buffersContinuosViramUmaFaixaSemLacunas() {
        let timeline = Timeline(origin: 0)
        var track = FakeTrack()
        track.feed(from: 0, seconds: 2, bufferFrames: 1_600, timeline: timeline)
        #expect(track.written.count == 32_000)
        #expect(!track.written.contains(0))
    }

    @Test func jitterDentroDaToleranciaNaoMexeNaFaixa() {
        let timeline = Timeline(origin: 0)
        var p = TrackPlacer(sampleRate: rate)
        var total = 0
        for i in 0..<100 {
            // 10 ms de jitter para mais ou para menos
            let jitter = (i % 2 == 0 ? 0.010 : -0.010)
            let r = p.place(hostStart: Double(i) * 0.1 + (i == 0 ? 0 : jitter), frameCount: 1_600, timeline: timeline)
            #expect(r.events.isEmpty)
            for case .samples(let range) in r.ops { total += range.count }
        }
        #expect(total == 160_000)
    }

    @Test func faixaQueComecaTardeGanhaSilencioInicial() {
        let timeline = Timeline(origin: 0)
        var p = TrackPlacer(sampleRate: rate)
        let r = p.place(hostStart: 0.5, frameCount: 1_600, timeline: timeline)
        #expect(r.ops.first == .silence(frames: 8_000))
        #expect(r.events.first?.kind == .leadIn)
        #expect(p.framesWritten == 9_600)
    }

    @Test func lacunaMaiorQueOLimiarViraSilencioERegistro() {
        let timeline = Timeline(origin: 0)
        var track = FakeTrack()
        // Fonte cai entre 2 s e 5 s.
        track.feed(from: 0, seconds: 2, bufferFrames: 1_600, timeline: timeline)
        let r = track.placer.place(hostStart: 5, frameCount: 1_600, timeline: timeline)
        track.apply(r)
        #expect(r.events.count == 1)
        #expect(r.events[0].kind == .gap)
        #expect(r.events[0].atFrame == 32_000)
        #expect(r.events[0].frames == 48_000)                   // 3 s
        #expect(track.written.count == 32_000 + 48_000 + 1_600)
        #expect(track.written[32_000 ..< 80_000].allSatisfy { $0 == 0 })
    }

    @Test func desvioSustentadoEntreVinteEOitentaMsViraRessincronizacaoESegueOHost() {
        let timeline = Timeline(origin: 0)
        var track = FakeTrack()
        track.feed(from: 0, seconds: 1, bufferFrames: 1_600, timeline: timeline)
        // A partir de 1 s, a fonte entrega tudo 60 ms mais tarde que o horário previsto.
        var events: [TrackPlacer.Event] = []
        for i in 0..<40 {
            let r = track.placer.place(hostStart: 1.0 + 0.06 + Double(i) * 0.1, frameCount: 1_600, timeline: timeline)
            track.apply(r)
            events += r.events
        }
        #expect(!events.isEmpty)
        #expect(events.allSatisfy { $0.kind == .resync && $0.frames > 0 })
        #expect(events.reduce(0) { $0 + $1.frames } >= 640)     // corrigiu o bastante para ficar dentro da tolerância
        // Depois das correções, a faixa acompanha o horário de host com erro menor que a tolerância.
        let hostPosition = Int64((1.0 + 0.06 + 4.0) * 16_000)
        #expect(abs(track.placer.framesWritten - hostPosition) <= 320)
    }

    @Test func jitterDe30MsParaUmLadoEOutroNaoViraCorrecao() {
        let timeline = Timeline(origin: 0)
        var p = TrackPlacer(sampleRate: rate)
        var events: [TrackPlacer.Event] = []
        let jitters: [Double] = [0, 0.030, -0.025, 0.028, -0.030, 0.022, -0.027, 0.03, -0.021, 0.026, -0.03, 0.025]
        var total = 0
        for (i, j) in jitters.enumerated() {
            let r = p.place(hostStart: Double(i) * 0.1 + j, frameCount: 1_600, timeline: timeline)
            events += r.events
            for case .samples(let range) in r.ops { total += range.count }
        }
        #expect(events.isEmpty)
        #expect(total == jitters.count * 1_600)
    }

    @Test func saltoDeCemMsOuMaisECorrigidoNaHora() {
        let timeline = Timeline(origin: 0)
        var p = TrackPlacer(sampleRate: rate)
        _ = p.place(hostStart: 0, frameCount: 1_600, timeline: timeline)
        let r = p.place(hostStart: 0.1 + 0.2, frameCount: 1_600, timeline: timeline)
        #expect(r.events.first?.kind == .resync)
        #expect(r.events.first?.frames == 3_200)
    }

    @Test func relogioDoDispositivoMaisLentoGeraCorrecoesPequenasEEsparsas() {
        let timeline = Timeline(origin: 0)
        var p = TrackPlacer(sampleRate: rate)
        var events: [TrackPlacer.Event] = []
        // O dispositivo entrega 1600 quadros a cada 100,5 ms de host (5000 ppm mais lento). Em 60 s, 0,3 s de deriva.
        for i in 0..<597 {
            events += p.place(hostStart: Double(i) * 0.1005, frameCount: 1_600, timeline: timeline).events
        }
        let hostEnd = 597 * 0.1005
        let error = abs(Double(p.framesWritten) / rate - hostEnd)
        #expect(error < 0.06)
        #expect(events.count >= 5 && events.count <= 20)
        #expect(events.allSatisfy { $0.kind == .resync && $0.frames > 0 })
    }

    @Test func desvioBrutoIndependeDasCorrecoes() {
        let timeline = Timeline(origin: 0)
        var p = TrackPlacer(sampleRate: rate)
        var offsets: [Int64] = []
        for i in 0..<100 {
            offsets += p.place(hostStart: Double(i) * 0.1005, frameCount: 1_600, timeline: timeline).rawOffsets
        }
        // 99 buffers depois do primeiro, cada um 0,5 ms (8 quadros) mais tarde que o anterior.
        #expect(offsets.count == 99)
        #expect(abs(offsets.last! - 99 * 8) <= 2)
    }

    @Test func sobreposicaoGrandeDescartaAmostrasDoInicio() {
        let timeline = Timeline(origin: 10)
        var p = TrackPlacer(sampleRate: rate)
        _ = p.place(hostStart: 10.5, frameCount: 1_600, timeline: timeline)     // faixa começa 0,5 s depois da origem
        // Próximo buffer chega 150 ms cedo (2400 quadros a menos): tudo o que ele traz já foi gravado.
        let r = p.place(hostStart: 10.5 + 0.1 - 0.15, frameCount: 1_600, timeline: timeline)
        #expect(r.events.first?.kind == .resync)
        #expect(r.events.first?.frames == -2_400)
        #expect(r.ops.isEmpty)
        // O descarte que sobrou corta o começo do buffer seguinte.
        let r2 = p.place(hostStart: 10.5 + 0.1 - 0.15 + 0.1, frameCount: 1_600, timeline: timeline)
        #expect(r2.ops == [.samples(800 ..< 1_600)])
    }

    @Test func pausaNaoGravaENaoDeixaLacunaDepoisDeContinuar() {
        var timeline = Timeline(origin: 0)
        var track = FakeTrack()
        track.feed(from: 0, seconds: 10, bufferFrames: 1_600, timeline: timeline)
        _ = timeline.beginPause(at: 10)
        _ = timeline.endPause(at: 15)
        // Durante a pausa a fonte continua entregando buffers.
        track.feed(from: 10, seconds: 5, bufferFrames: 1_600, timeline: timeline)
        track.feed(from: 15, seconds: 5, bufferFrames: 1_600, timeline: timeline)
        #expect(track.written.count == 15 * 16_000)             // 20 s de host menos 5 s de pausa
        #expect(!track.written.contains(0))                     // sem silêncio inserido
    }

    @Test func pausaNoMeioDeUmBufferCortaOBuffer() {
        var timeline = Timeline(origin: 0)
        _ = timeline.beginPause(at: 0.05)
        _ = timeline.endPause(at: 0.5)
        var p = TrackPlacer(sampleRate: rate)
        // Buffer de 0 a 0,1 s: só os primeiros 50 ms entram.
        let r = p.place(hostStart: 0, frameCount: 1_600, timeline: timeline)
        #expect(r.ops == [.samples(0 ..< 800)])
        // Buffer de 0,45 a 0,55 s: só os últimos 50 ms entram, colados no fim do anterior.
        let r2 = p.place(hostStart: 0.45, frameCount: 1_600, timeline: timeline)
        #expect(r2.ops == [.samples(800 ..< 1_600)])
        #expect(r2.events.isEmpty)
        #expect(p.framesWritten == 1_600)
    }

    @Test func tresPausasDeixamAsDuasFaixasComAMesmaDuracao() {
        var timeline = Timeline(origin: 100)
        var mic = FakeTrack()
        var remote = FakeTrack()
        // Cada faixa chega com um tamanho de buffer e uma defasagem de início diferentes.
        let pauses: [(Double, Double)] = [(120, 125), (160, 170), (200, 203)]
        var hostNow = 100.0
        func advance(to end: Double) {
            mic.feed(from: hostNow, seconds: end - hostNow, bufferFrames: 4_096 / 3, timeline: timeline)
            remote.feed(from: hostNow + 0.0004, seconds: end - hostNow, bufferFrames: 480, timeline: timeline)
            hostNow = end
        }
        for (start, end) in pauses {
            advance(to: start)
            _ = timeline.beginPause(at: start)
            advance(to: end)
            _ = timeline.endPause(at: end)
        }
        advance(to: 240)
        timeline.finish(at: 240)
        apply(&mic, timeline)
        apply(&remote, timeline)
        let expected = Int64((240 - 100 - 18) * 16_000)         // 18 s de pausas
        #expect(abs(mic.placer.framesWritten - expected) <= 16)
        #expect(abs(remote.placer.framesWritten - expected) <= 16)
        #expect(abs(mic.placer.framesWritten - remote.placer.framesWritten) <= 16)
    }

    private func apply(_ track: inout FakeTrack, _ timeline: Timeline) {
        track.apply(track.placer.finish(timeline: timeline))
    }

    @Test func finishPreencheACaudaQuandoAFonteParouDeEntregar() {
        var timeline = Timeline(origin: 0)
        var p = TrackPlacer(sampleRate: rate)
        _ = p.place(hostStart: 0, frameCount: 16_000, timeline: timeline)       // 1 s
        timeline.finish(at: 10)
        let r = p.finish(timeline: timeline)
        #expect(r.ops == [.silence(frames: 144_000)])
        #expect(r.events.first?.kind == .tail)
        #expect(p.framesWritten == 160_000)
    }

    @Test func finishPreencheArredondamentoDoUltimoBufferSemVirarEvento() {
        var timeline = Timeline(origin: 0)
        var p = TrackPlacer(sampleRate: rate)
        _ = p.place(hostStart: 0, frameCount: 16_000, timeline: timeline)
        timeline.finish(at: 1.005)
        let r = p.finish(timeline: timeline)
        #expect(r.ops == [.silence(frames: 80)])
        #expect(r.events.isEmpty)
        #expect(p.framesWritten == 16_080)
    }

    @Test func finishCortaOExcessoQuandoAFaixaPassouDoFim() {
        var timeline = Timeline(origin: 0)
        var p = TrackPlacer(sampleRate: rate)
        _ = p.place(hostStart: 0, frameCount: 16_000, timeline: timeline)
        timeline.finish(at: 0.99)                                // a faixa tem 1,00 s, a linha do tempo 0,99 s
        let r = p.finish(timeline: timeline)
        #expect(r.truncateToFrames == 15_840)
        #expect(p.framesWritten == 15_840)
    }

    @Test func bufferDepoisDoFimDaGravacaoEhIgnorado() {
        var timeline = Timeline(origin: 0)
        timeline.finish(at: 1)
        var p = TrackPlacer(sampleRate: rate)
        let r = p.place(hostStart: 1.2, frameCount: 1_600, timeline: timeline)
        #expect(r.ops.isEmpty)
        #expect(p.framesWritten == 0)
    }

    @Test func bufferAnteriorAOrigemEhCortado() {
        let timeline = Timeline(origin: 1)
        var p = TrackPlacer(sampleRate: rate)
        // Buffer de 0,95 a 1,05: só os 50 ms depois da origem entram.
        let r = p.place(hostStart: 0.95, frameCount: 1_600, timeline: timeline)
        #expect(r.ops == [.samples(800 ..< 1_600)])
        #expect(r.events.isEmpty)
    }
}
