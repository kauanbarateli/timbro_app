import AVFoundation
import Foundation
import Testing

@testable import TimbroKit

private func samples(of url: URL) throws -> [Float] {
  let file = try AVAudioFile(forReading: url)
  let buffer = AVAudioPCMBuffer(
    pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length))!
  try file.read(into: buffer)
  return Array(
    UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength)))
}

/// Os quadros acima do limiar, agrupados em bipes: o primeiro quadro de cada um.
private func beeps(in samples: [Float], above threshold: Float = 0.1) -> [Int] {
  var starts: [Int] = []
  var quiet = 0
  for (index, sample) in samples.enumerated() {
    if abs(sample) > threshold {
      // Um bipe de 440 Hz cruza o zero a cada 18 quadros; 800 quadros (50 ms) de calma separam bipes.
      if starts.isEmpty || quiet > 800 { starts.append(index) }
      quiet = 0
    } else {
      quiet += 1
    }
  }
  return starts
}

/// Os estados `status` que o vínculo enviou à extensão, na ordem.
@MainActor
private final class StatusLog {
  var phases: [AppPhase] = []
  init(_ link: Link) {
    link.send = { [self] outbound in
      for message in outbound {
        if case .status(let app, _, _, _) = message.message { phases.append(app) }
      }
    }
  }
}

@MainActor
@Suite("Sessão: pausa, quedas e disco")
struct SessionPauseTests {
  // MARK: Pausar e continuar

  /// Três pausas, uma delas de cinco minutos. A fonte falsa entrega um bipe em cada trecho; a
  /// `honorsPause: false` teima em entregar durante a pausa, e o gravador tem de descartar.
  @Test(
    "três pausas: o Markdown e as faixas contam só o que foi gravado", arguments: [true, false])
  func threePausesGoldenMarkdown(honorsPause: Bool) async throws {
    let bench = try Bench(
      transcriber: ScriptedTranscriber(microphone: briefing, remote: []))
    defer { bench.cleanUp() }
    bench.keepAudio = true
    // Bipes aos 5 s, 45 s, 365 s e 380 s do relógio. Na linha do tempo, caem em 5 s, 15 s, 35 s e
    // 45 s. O bipe aos 20 s cai dentro da primeira pausa e não pode aparecer.
    bench.source = ScriptedSource(
      pieces: [
        .silence(from: 0, to: 5), .tone(from: 5, to: 5.1), .silence(from: 5.1, to: 20),
        .tone(from: 20, to: 20.1), .silence(from: 20.1, to: 45), .tone(from: 45, to: 45.1),
        .silence(from: 45.1, to: 365), .tone(from: 365, to: 365.1),
        .silence(from: 365.1, to: 380), .tone(from: 380, to: 380.1),
        .silence(from: 380.1, to: .infinity),
      ], honorsPause: honorsPause)
    let session = bench.makeSession()
    let log = StateLog(session, watching: bench)

    await session.start()
    bench.clock.advance(12)  // linha do tempo 0 a 12
    await session.pause()
    bench.clock.advance(30)  // pausa de 30 s
    await session.resume()
    bench.clock.advance(18)  // 12 a 30
    await session.pause()
    bench.clock.advance(300)  // pausa de 5 minutos
    await session.resume()
    bench.clock.advance(10)  // 30 a 40
    await session.pause()
    bench.clock.advance(5)  // pausa de 5 s
    await session.resume()
    bench.clock.advance(25)  // 40 a 65
    await session.stop()

    #expect(session.state.kind == "saved")
    #expect(
      log.kinds == [
        "recording", "paused", "recording", "paused", "recording", "paused", "recording",
        "processing", "saved",
      ])
    #expect(try bench.exportedText() == (try golden("tres-pausas")))

    // As faixas têm a duração gravada, e cada bipe cai na sua posição da linha do tempo.
    let track = try samples(of: bench.sessionFolder.appending(path: "microfone.caf"))
    #expect(track.count == 65 * 16_000)
    let positions = beeps(in: track).map { Double($0) / 16_000 }
    #expect(positions.count == 4)
    for (actual, expected) in zip(positions, [5.0, 15.0, 35.0, 45.0]) {
      #expect(abs(actual - expected) < 0.01)
    }

    // A pausa não é lacuna, e o manifesto a registra com a posição, a duração e o motivo.
    let manifest = try bench.manifest()
    #expect(manifest.gaps?.isEmpty ?? true)
    #expect(manifest.duration == 65)
    #expect(manifest.pauses?.map(\.reason) == ["user", "user", "user"])
    #expect(manifest.pauses?.map(\.start) == [12, 30, 40])
    #expect(manifest.pauses?.map(\.duration) == [30, 300, 5])
  }

  @Test("pausar entrega o tempo gravado até aqui, e continuar desloca o início do contador")
  func pausedStateCarriesElapsedAndResumeShiftsTheCounter() async throws {
    let bench = try Bench()
    defer { bench.cleanUp() }
    let session = bench.makeSession()
    let wallStart = bench.clock.now()

    await session.start()
    bench.clock.advance(12)
    await session.pause()
    #expect(session.state == .paused(elapsed: 12))
    #expect(session.pauseReason == .user)

    bench.clock.advance(30)
    // Parado: o contador continua em 12 s, por mais que o relógio ande.
    #expect(session.state == .paused(elapsed: 12))
    await session.resume()
    // O início efetivo andou 30 s para a frente: o contador (agora - início) volta a mostrar 12 s.
    #expect(session.state == .recording(startedAt: wallStart.addingTimeInterval(30)))
    #expect(session.pauseReason == nil)
    await session.stop()
  }

  @Test("pausar e continuar fora do lugar são ignorados e não tocam nas fontes")
  func pauseOutsideRecordingIsIgnored() async throws {
    let bench = try Bench()
    defer { bench.cleanUp() }
    let session = bench.makeSession()

    await session.pause()
    await session.resume()
    #expect(session.state == .ready)

    await session.start()
    await session.resume()  // gravando: nada a continuar
    #expect(session.state.kind == "recording")
    #expect(bench.source.resumes == 0)

    await session.pause()
    await session.pause()  // já pausada
    #expect(bench.source.pauses == 1)
    await session.resume()
    #expect(bench.source.resumes == 1)

    bench.clock.advance(5)
    await session.stop()
    await session.pause()  // salvo
    #expect(session.state.kind == "saved")
    #expect(bench.source.pauses == 1)
  }

  @Test("as duas fontes são pausadas e retomadas")
  func bothSourcesArePaused() async throws {
    let bench = try Bench()
    defer { bench.cleanUp() }
    let session = bench.makeSession()

    await session.start(sourceApp: firefox)
    await session.pause()
    #expect(bench.source.pauses == 1 && bench.remote.pauses == 1)
    await session.resume()
    #expect(bench.source.resumes == 1 && bench.remote.resumes == 1)
    await session.stop()
  }

  @Test("encerrar durante a pausa salva o que foi gravado, e a pausa em aberto fecha no fim")
  func stopWhilePaused() async throws {
    let bench = try Bench(transcriber: ScriptedTranscriber(segments: []))
    defer { bench.cleanUp() }
    bench.keepAudio = true
    let session = bench.makeSession()

    await session.start()
    bench.clock.advance(10)
    await session.pause()
    bench.clock.advance(5)
    await session.stop()

    #expect(session.state.kind == "saved")
    let track = try samples(of: bench.sessionFolder.appending(path: "microfone.caf"))
    #expect(track.count == 10 * 16_000)
    let manifest = try bench.manifest()
    #expect(manifest.duration == 10)
    #expect(manifest.pauses?.map(\.duration) == [5])
  }

  @Test("o manifesto grava a pausa em aberto assim que ela começa")
  func manifestShowsTheOpenPause() async throws {
    let bench = try Bench()
    defer { bench.cleanUp() }
    let session = bench.makeSession()

    await session.start()
    bench.clock.advance(7)
    await session.pause()

    let manifest = try bench.manifest()
    #expect(manifest.state == "paused")
    let pause = try #require(manifest.pauses?.first)
    #expect(pause.start == 7 && pause.duration == nil && pause.reason == "user")
    await session.stop()
  }

  @Test("o vínculo é avisado da pausa e da retomada")
  func linkFollowsPauseAndResume() async throws {
    let bench = try Bench()
    defer { bench.cleanUp() }
    let session = bench.makeSession()
    let link = Link(clock: bench.clock)
    let status = StatusLog(link)
    session.link = link

    await session.start()
    await session.pause()
    await session.resume()
    bench.clock.advance(3)
    await session.stop()

    #expect(status.phases.prefix(3) == [.recording, .paused, .recording])
  }

  // MARK: Quedas de fonte

  @Test("o microfone some por 4 s: aviso na hora, lacuna no manifesto e no Markdown")
  func microphoneDropWarnsAndLeavesAGap() async throws {
    let bench = try Bench()
    defer { bench.cleanUp() }
    bench.stallCheck = StallCheck(pollInterval: .milliseconds(5))
    bench.source = ScriptedSource(pieces: [
      .silence(from: 0, to: 20), .silence(from: 24, to: .infinity),
    ])
    let session = bench.makeSession()
    var seen: [SourceWarning?] = []
    session.onWarningChange = { seen.append($0) }

    await session.start()
    bench.clock.advance(20)
    bench.clock.advance(4)  // 4 s sem buffers
    await waitUntil { session.warning != nil }
    #expect(session.warning == .microphoneStalled)
    #expect(session.warning?.message == "Microfone sem sinal")

    bench.clock.advance(6)  // a fonte volta
    await waitUntil { session.warning == nil }
    #expect(session.warning == nil)
    #expect(seen == [.microphoneStalled, nil])

    await session.stop()
    let gaps = try #require(try bench.manifest().gaps)
    #expect(gaps.map(\.kind) == [.interruption])
    #expect(abs(gaps[0].start - 20) < 0.001 && abs(gaps[0].duration - 4) < 0.001)
    #expect(
      try bench.exportedText().contains("> Lacuna de 00:00:20 a 00:00:24: microfone indisponível."))
  }

  @Test("a fonte da reunião cai: o aviso cita o app, e o microfone segue sem aviso")
  func meetingAudioDropNamesTheApp() async throws {
    let bench = try Bench()
    defer { bench.cleanUp() }
    bench.stallCheck = StallCheck(pollInterval: .milliseconds(5))
    bench.remote = ScriptedSource(pieces: [
      .silence(from: 0, to: 10), .silence(from: 18, to: .infinity),
    ])
    let session = bench.makeSession()

    await session.start(sourceApp: firefox)
    bench.clock.advance(10)
    bench.clock.advance(8)
    await waitUntil { session.warning != nil }
    #expect(session.warning == .meetingAudioStalled(appName: "Firefox"))
    #expect(session.warning?.message == "Firefox sem sinal")
    #expect(session.warning?.explanation.contains("Firefox") == true)

    bench.clock.advance(4)
    await waitUntil { session.warning == nil }
    #expect(session.warning == nil)
    await session.stop()
  }

  @Test("menos de 3 s sem buffers não é queda")
  func shortHoleIsNotADrop() async throws {
    let bench = try Bench()
    defer { bench.cleanUp() }
    bench.stallCheck = StallCheck(pollInterval: .milliseconds(5))
    bench.source = ScriptedSource(pieces: [
      .silence(from: 0, to: 10), .silence(from: 12.9, to: .infinity),
    ])
    let session = bench.makeSession()

    await session.start()
    bench.clock.advance(10)
    bench.clock.advance(2.9)
    try await Task.sleep(for: .milliseconds(60))
    #expect(session.warning == nil)
    bench.clock.advance(5)
    await session.stop()
  }

  @Test("pausada, a fonte não cai: a vigília para na pausa e conta de novo ao continuar")
  func pauseSuspendsTheDropWatch() async throws {
    let bench = try Bench()
    defer { bench.cleanUp() }
    bench.stallCheck = StallCheck(pollInterval: .milliseconds(5))
    let session = bench.makeSession()

    await session.start()
    bench.clock.advance(10)
    await session.pause()
    bench.clock.advance(120)  // longe de 3 s, e a fonte nem entrega
    try await Task.sleep(for: .milliseconds(60))
    #expect(session.warning == nil)

    await session.resume()
    try await Task.sleep(for: .milliseconds(60))
    // A fonte teve 0 s desde que voltou: ainda não é queda.
    #expect(session.warning == nil)
    bench.clock.advance(2)
    await session.stop()
  }

  @Test("o microfone trocado avisa com o novo dispositivo, até a gravação acabar")
  func microphoneSwitchWarns() async throws {
    let bench = try Bench()
    defer { bench.cleanUp() }
    let session = bench.makeSession()

    await session.start()
    bench.source.emit(
      SourceEvent(kind: SourceEvent.microphoneSwitched, detail: "MacBook Pro Microphone"))
    await waitUntil { session.warning != nil }

    #expect(session.warning == .microphoneSwitched(deviceName: "MacBook Pro Microphone"))
    #expect(session.warning?.message == "Microfone trocado")
    #expect(session.warning?.explanation.contains("MacBook Pro Microphone") == true)

    bench.clock.advance(5)
    await session.stop()
    #expect(session.warning == nil)
  }

  @Test("eventos que a sessão não conhece só vão ao log")
  func unknownSourceEventsAreOnlyLogged() async throws {
    let bench = try Bench()
    defer { bench.cleanUp() }
    let session = bench.makeSession()

    await session.start()
    bench.source.emit(SourceEvent(kind: "tap-rebuilt", detail: "qualquer coisa"))
    try await Task.sleep(for: .milliseconds(30))
    #expect(session.warning == nil)
    await session.stop()
  }

  @Test("a troca de microfone dura pouco: a lacuna do intervalo fica no manifesto")
  func microphoneSwitchLeavesItsGap() async throws {
    let bench = try Bench()
    defer { bench.cleanUp() }
    // O headset sai aos 10 s e o microfone novo entrega de novo aos 12,5 s.
    bench.source = ScriptedSource(pieces: [
      .silence(from: 0, to: 10), .silence(from: 12.5, to: .infinity),
    ])
    let session = bench.makeSession()

    await session.start()
    bench.clock.advance(30)
    bench.source.emit(SourceEvent(kind: SourceEvent.microphoneSwitched, detail: "Built-in"))
    await session.stop()

    let gaps = try #require(try bench.manifest().gaps)
    #expect(gaps.map(\.kind) == [.interruption])
    #expect(abs(gaps[0].start - 10) < 0.001 && abs(gaps[0].duration - 2.5) < 0.001)
  }

  // MARK: Repouso do Mac

  @Test("o Mac vai dormir: a sessão pausa com o motivo no manifesto, e continuar é manual")
  func macSleepPausesAndResumeIsManual() async throws {
    let bench = try Bench(transcriber: ScriptedTranscriber(segments: briefing))
    defer { bench.cleanUp() }
    let session = bench.makeSession()
    let log = StateLog(session)

    await session.start()
    bench.clock.advance(40)
    bench.power.sleep()
    await waitUntil { session.state.kind == "paused" }

    #expect(session.state == .paused(elapsed: 40))
    #expect(session.pauseReason == .systemSleep)
    let manifest = try bench.manifest()
    #expect(manifest.state == "paused")
    #expect(manifest.pauses?.map(\.reason) == ["systemSleep"])

    // O Mac dormiu uma hora e acordou: a sessão continua pausada até a pessoa continuar.
    bench.clock.advance(3_600)
    try await Task.sleep(for: .milliseconds(30))
    #expect(session.state == .paused(elapsed: 40))

    await session.resume()
    bench.clock.advance(25)
    await session.stop()

    #expect(log.kinds == ["recording", "paused", "recording", "processing", "saved"])
    let text = try bench.exportedText()
    // A hora de repouso não conta: 40 s antes e 25 s depois.
    #expect(text.contains("duracao: \"00:01:05\"\n"))
    #expect(!text.contains("Lacuna"))
    let final = try bench.manifest()
    #expect(final.pauses?.map(\.duration) == [3_600])
    #expect(final.pauses?.map(\.reason) == ["systemSleep"])
  }

  @Test("repouso com a sessão já pausada, ou sem gravar, não muda nada")
  func sleepOutsideRecordingIsIgnored() async throws {
    let bench = try Bench()
    defer { bench.cleanUp() }
    let session = bench.makeSession()

    await session.start()
    await session.pause()
    bench.power.sleep()
    try await Task.sleep(for: .milliseconds(30))
    // Continua a pausa da pessoa, com o motivo dela.
    #expect(session.pauseReason == .user)
    #expect(try bench.manifest().pauses?.count == 1)
    await session.stop()

    bench.power.sleep()
    try await Task.sleep(for: .milliseconds(30))
    #expect(session.state.kind == "saved")
  }

  // MARK: Disco

  @Test("menos de 500 MB livres no início: não grava, e diz quanto falta")
  func lowDiskBlocksTheStart() async throws {
    let bench = try Bench()
    defer { bench.cleanUp() }
    bench.disk.set(megabytes: 499)
    let session = bench.makeSession()

    await session.start()

    guard case .failed(.storage(let message), let recoverable) = session.state else {
      Issue.record("esperava failed(storage), veio \(session.state)")
      return
    }
    #expect(message.contains("500 MB"))
    #expect(!recoverable)
    #expect(bench.source.starts == 0)
    #expect(bench.sessionFolders().isEmpty)

    // Liberou espaço: dispensa o aviso e grava.
    session.dismiss()
    bench.disk.set(megabytes: 500)
    await session.start()
    #expect(session.state.kind == "recording")
    await session.stop()
  }

  @Test("sem como medir o espaço, a gravação começa")
  func unknownFreeSpaceDoesNotBlock() async throws {
    let bench = try Bench()
    defer { bench.cleanUp() }
    bench.disk.set(megabytes: nil)
    let session = bench.makeSession()

    await session.start()
    #expect(session.state.kind == "recording")
    await session.stop()
  }

  @Test("disco abaixo de 200 MB: a gravação encerra sozinha, preserva o trecho e anota a lacuna")
  func diskFullStopsAndKeepsTheStretch() async throws {
    let bench = try Bench(
      transcriber: ScriptedTranscriber(segments: [
        Segment(start: 2.9, end: 5.4, text: "Bom dia, vamos começar a reunião."),
        Segment(start: 9, end: 15, text: "O disco está acabando, vou encerrar por aqui."),
      ]))
    defer { bench.cleanUp() }
    bench.keepAudio = true
    bench.disk.set(megabytes: 800)
    let session = bench.makeSession()
    let log = StateLog(session)

    await session.start()
    bench.clock.advance(30)
    bench.disk.set(megabytes: 150)
    // A folga é para a suíte inteira rodando junto: o prazo só importa se a sessão não encerrar.
    await waitUntil(timeout: .seconds(30)) { session.state.kind == "saved" }

    #expect(log.kinds == ["recording", "processing", "saved"])
    #expect(try bench.exportedText() == (try golden("disco-cheio")))
    // O trecho gravado está inteiro na faixa.
    let track = try samples(of: bench.sessionFolder.appending(path: "microfone.caf"))
    #expect(track.count == 30 * 16_000)
    let manifest = try bench.manifest()
    #expect(manifest.endReason == "diskFull")
    #expect(manifest.duration == 30)
    #expect(session.stopReason == .diskFull)
  }

  @Test("entre 200 e 500 MB a gravação continua: só o início exige 500")
  func betweenTheThresholdsKeepsRecording() async throws {
    let bench = try Bench()
    defer { bench.cleanUp() }
    let session = bench.makeSession()

    await session.start()
    bench.disk.set(megabytes: 300)
    try await Task.sleep(for: .milliseconds(60))
    #expect(session.state.kind == "recording")
    await session.stop()
    #expect(session.stopReason == nil)
  }

  @Test("com a sessão pausada o disco não encerra, mas continuar com disco cheio encerra")
  func resumeWithAFullDiskStops() async throws {
    let bench = try Bench(transcriber: ScriptedTranscriber(segments: []))
    defer { bench.cleanUp() }
    let session = bench.makeSession()

    await session.start()
    bench.clock.advance(20)
    await session.pause()
    bench.disk.set(megabytes: 100)
    try await Task.sleep(for: .milliseconds(60))
    #expect(session.state == .paused(elapsed: 20))

    await session.resume()
    await waitUntil { session.state.kind == "saved" }
    #expect(session.state.kind == "saved")
    let manifest = try bench.manifest()
    #expect(manifest.endReason == "diskFull")
    #expect(manifest.duration == 20)
  }

  // MARK: Amplitude

  @Test("a amplitude sai por faixa, separada do estado, e volta a zero ao parar")
  func levelsPerTrack() async throws {
    let bench = try Bench()
    defer { bench.cleanUp() }
    bench.source = ScriptedSource(pieces: [.tone(from: 0, to: 10, amplitude: 0.5)])
    bench.remote = ScriptedSource(pieces: [.tone(from: 0, to: 10, amplitude: 0.25)])
    let session = bench.makeSession()

    await session.start(sourceApp: firefox)
    bench.clock.advance(1)
    await waitUntil { session.levels.microphone > 0 && session.levels.remote > 0 }

    #expect(abs(session.levels.microphone - 0.354) < 0.02)
    #expect(abs(session.levels.remote - 0.177) < 0.02)
    #expect(session.amplitude == session.levels.microphone)

    await session.stop()
    #expect(session.levels == TrackLevels())
  }

  @Test("pausada, a amplitude cai a zero")
  func levelsDropToZeroWhenPaused() async throws {
    let bench = try Bench()
    defer { bench.cleanUp() }
    bench.source = ScriptedSource(pieces: [.tone(from: 0, to: 10, amplitude: 0.5)])
    let session = bench.makeSession()

    await session.start()
    bench.clock.advance(1)
    await waitUntil { session.levels.microphone > 0 }
    await session.pause()

    #expect(session.levels == TrackLevels())
    await session.stop()
  }
}

@Suite("Resumo do painel Pausado")
struct PauseSummaryTests {
  @Test("pausa da pessoa: só diz de que fontes é, sem motivo")
  func userPause() {
    let summary = PauseSummary(sourceApp: firefox, reason: .user)
    #expect(summary.subtitle == "Microfone e áudio da reunião pausados")
    #expect(summary.detail == nil)
    #expect(PauseSummary(sourceApp: nil, reason: .user).subtitle == "Microfone pausado")
  }

  @Test("pausa do repouso do Mac: o motivo aparece")
  func sleepPause() {
    let summary = PauseSummary(sourceApp: nil, reason: .systemSleep)
    #expect(summary.detail == "O Mac entrou em repouso. Continue quando quiser.")
    #expect(summary.spokenState.contains("repouso"))
  }

  @Test("o painel Gravando não afirma que uma fonte caída está ativa")
  func recordingSubtitleWithDroppedSources() {
    #expect(
      RecordingSourcesSummary(sourceApp: firefox, warning: .microphoneStalled).subtitle
        == "Áudio da reunião ativo")
    #expect(
      RecordingSourcesSummary(sourceApp: firefox, warning: .meetingAudioStalled(appName: "Firefox"))
        .subtitle == "Microfone ativo")
    // A troca de microfone só informa: as duas fontes seguem ativas.
    #expect(
      RecordingSourcesSummary(sourceApp: firefox, warning: .microphoneSwitched(deviceName: "X"))
        .subtitle == "Microfone e áudio da reunião ativos")
  }
}
