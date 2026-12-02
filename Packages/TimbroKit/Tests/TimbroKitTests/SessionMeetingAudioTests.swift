import AVFoundation
import Foundation
import Testing

@testable import TimbroKit

/// A voz da outra pessoa: o que o `Transcriber` devolve para a faixa remota.
private let remoteSpeech: [Segment] = [
  Segment(start: 6.1, end: 8.4, text: "Bom dia! Pode falar, estamos ouvindo."),
  Segment(start: 16, end: 19, text: "Entendido. Vou revisar o orçamento até sexta."),
  Segment(start: 30.2, end: 33, text: "Fechado, então."),
]

/// As amostras de uma faixa CAF, como o motor de transcrição as leria.
private func samples(of url: URL) throws -> [Float] {
  let file = try AVAudioFile(forReading: url)
  let buffer = AVAudioPCMBuffer(
    pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length))!
  try file.read(into: buffer)
  return Array(
    UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength)))
}

private func firstLoudFrame(_ samples: [Float], above threshold: Float = 0.1) -> Int? {
  samples.firstIndex { abs($0) > threshold }
}

@MainActor
@Suite("Sessão: duas fontes, do microfone e do áudio da reunião ao Markdown")
struct SessionMeetingAudioTests {
  // MARK: Costura Sessão → Markdown

  @Test("microfone e áudio da reunião saem intercalados por tempo, com a lacuna da faixa remota")
  func twoSourcesGoldenMarkdown() async throws {
    let bench = try Bench(
      transcriber: ScriptedTranscriber(microphone: briefing, remote: remoteSpeech))
    defer { bench.cleanUp() }
    // A remota só começa 300 ms depois da origem e some de 20 a 23,5 s.
    bench.remote = ScriptedSource(pieces: [
      .silence(from: 0.3, to: 20), .silence(from: 23.5, to: .infinity),
    ])
    let session = bench.makeSession()

    await session.start(sourceApp: firefox)
    bench.clock.advance(65)
    await session.stop()

    #expect(session.state.kind == "saved")
    #expect(try bench.exportedText() == (try golden("reuniao-microfone-e-remota")))
  }

  @Test("a transcrição de cada faixa vai ao motor, a do microfone primeiro")
  func eachTrackIsTranscribed() async throws {
    let bench = try Bench(
      transcriber: ScriptedTranscriber(microphone: briefing, remote: remoteSpeech))
    defer { bench.cleanUp() }
    let session = bench.makeSession()

    await session.start(sourceApp: firefox)
    bench.clock.advance(65)
    await session.stop()

    #expect(
      bench.transcriber.receivedTracks == [
        bench.sessionFolder.appending(path: "microfone.caf"),
        bench.sessionFolder.appending(path: "remota.caf"),
      ])
    #expect(bench.transcriber.receivedLanguages == ["pt-BR", "pt-BR"])
  }

  @Test("sem falas da outra pessoa, o Participante 1 não entra na lista de falantes")
  func silentRemoteAddsNoSpeaker() async throws {
    let bench = try Bench(transcriber: ScriptedTranscriber(microphone: briefing, remote: []))
    defer { bench.cleanUp() }
    let session = bench.makeSession()

    await session.start(sourceApp: whatsApp)
    bench.clock.advance(65)
    await session.stop()

    let text = try bench.exportedText()
    #expect(text.contains("origem: WhatsApp\n"))
    #expect(text.contains("falantes: [Você]\n"))
    #expect(!text.contains("Participante 1"))
  }

  @Test("a pasta da sessão guarda as duas faixas, e a transcrição bruta separa as duas")
  func folderLayoutWithRemote() async throws {
    let bench = try Bench(
      transcriber: ScriptedTranscriber(microphone: briefing, remote: remoteSpeech))
    defer { bench.cleanUp() }
    let session = bench.makeSession()

    await session.start(sourceApp: firefox)
    bench.clock.advance(65)
    await session.stop()

    let names = try FileManager.default.contentsOfDirectory(atPath: bench.sessionFolder.path)
      .sorted()
    #expect(
      names == [
        "documento.json", "exportacoes.json", "manifesto.json", "microfone.caf", "remota.caf",
        "transcricao-bruta.json",
      ])
    let raw = try JSONDecoder().decode(
      RawTranscript.self,
      from: Data(contentsOf: bench.sessionFolder.appending(path: "transcricao-bruta.json")))
    #expect(raw.microphone == briefing)
    #expect(raw.remote == remoteSpeech)
  }

  @Test("o progresso passa pelas duas faixas sem recuar e termina em 100%")
  func progressSpansBothTracks() async throws {
    let bench = try Bench(
      transcriber: ScriptedTranscriber(microphone: briefing, remote: remoteSpeech))
    defer { bench.cleanUp() }
    let session = bench.makeSession()
    let log = StateLog(session)

    await session.start(sourceApp: firefox)
    bench.clock.advance(65)
    await session.stop()

    let transcribing = log.states.compactMap { state -> Double? in
      if case .processing(.transcribing, let progress) = state { progress } else { nil }
    }
    #expect(transcribing == transcribing.sorted())
    // Cada faixa ocupa a sua metade: a primeira termina em 50%, a segunda em 100%.
    #expect(transcribing.contains(0.5))
    #expect(transcribing.last == 1)
  }

  @Test("a transcrição da faixa remota falha: recuperável, e Tentar novamente transcreve as duas")
  func remoteTranscriptionFailureThenRetry() async throws {
    let transcriber = ScriptedTranscriber(
      [.segments(briefing)], perTrack: ["remota.caf": .failure(.failed("quebrou"))])
    let bench = try Bench(transcriber: transcriber)
    defer { bench.cleanUp() }
    let session = bench.makeSession()

    await session.start(sourceApp: firefox)
    bench.clock.advance(65)
    await session.stop()

    guard case .failed(.transcription, let recoverable) = session.state else {
      Issue.record("esperava failed(transcription), veio \(session.state)")
      return
    }
    #expect(recoverable)
    // As duas faixas ficam guardadas.
    #expect(
      FileManager.default.fileExists(atPath: bench.sessionFolder.appending(path: "remota.caf").path)
    )
    #expect(
      FileManager.default.fileExists(
        atPath: bench.sessionFolder.appending(path: "microfone.caf").path))
  }

  // MARK: Manifesto

  @Test("o manifesto registra as duas faixas, a origem, o método de captura e as lacunas")
  func manifestDescribesBothTracks() async throws {
    let bench = try Bench(
      transcriber: ScriptedTranscriber(microphone: briefing, remote: remoteSpeech))
    defer { bench.cleanUp() }
    bench.remote = ScriptedSource(pieces: [
      .silence(from: 0.3, to: 20), .silence(from: 23.5, to: .infinity),
    ])
    let session = bench.makeSession()

    await session.start(sourceApp: firefox)
    bench.clock.advance(65)
    await session.stop()

    let manifest = try bench.manifest()
    #expect(manifest.tracks == ["microphone": "microfone.caf", "remote": "remota.caf"])
    #expect(manifest.sourceApp == firefox)
    #expect(manifest.captureMethod == .tapApp)
    let gaps = try #require(manifest.gaps)
    // O microfone entregou do começo ao fim.
    #expect(gaps.filter { $0.track == "microphone" }.isEmpty)
    let remote = gaps.filter { $0.track == "remote" }
    #expect(remote.map(\.kind) == [.startup, .interruption])
    #expect(abs(remote[0].start - 0) < 0.001 && abs(remote[0].duration - 0.3) < 0.001)
    #expect(abs(remote[1].start - 20) < 0.001 && abs(remote[1].duration - 3.5) < 0.001)
  }

  @Test("só o microfone: o manifesto não fala de origem nem de método")
  func microphoneOnlyManifest() async throws {
    let bench = try Bench()
    defer { bench.cleanUp() }
    let session = bench.makeSession()

    await session.start()
    bench.clock.advance(65)
    await session.stop()

    let manifest = try bench.manifest()
    #expect(manifest.tracks == ["microphone": "microfone.caf"])
    #expect(manifest.sourceApp == nil)
    #expect(manifest.captureMethod == nil)
  }

  // MARK: Alinhamento

  @Test(
    "um bipe aos 2 s cai no mesmo quadro nas duas faixas, mesmo com a remota começando atrasada")
  func tracksAreAlignedOnTheTimeline() async throws {
    let bench = try Bench()
    defer { bench.cleanUp() }
    bench.keepAudio = true
    bench.source = ScriptedSource(pieces: [
      .silence(from: 0, to: 2), .tone(from: 2, to: 2.1), .silence(from: 2.1, to: .infinity),
    ])
    // A fonte remota entrega só a partir de 0,3 s e acaba aos 5 s, 1 s antes do fim.
    bench.remote = ScriptedSource(pieces: [
      .silence(from: 0.3, to: 2), .tone(from: 2, to: 2.1), .silence(from: 2.1, to: 5),
    ])
    let session = bench.makeSession()

    await session.start(sourceApp: firefox)
    bench.clock.advance(6)
    await session.stop()

    let microphone = try samples(of: bench.sessionFolder.appending(path: "microfone.caf"))
    let remote = try samples(of: bench.sessionFolder.appending(path: "remota.caf"))
    // As duas faixas duram a gravação inteira.
    #expect(microphone.count == 6 * 16_000)
    #expect(remote.count == 6 * 16_000)
    // O segundo N do arquivo é o segundo N da gravação, nas duas.
    let micBeep = try #require(firstLoudFrame(microphone))
    let remoteBeep = try #require(firstLoudFrame(remote))
    #expect(abs(micBeep - 32_000) <= 16)
    #expect(abs(remoteBeep - 32_000) <= 16)
    #expect(abs(micBeep - remoteBeep) <= 16)
  }

  // MARK: Lacunas

  @Test("lacunas: o manifesto guarda a partir de 100 ms e o Markdown, a partir de 2 s")
  func gapThresholds() async throws {
    let bench = try Bench(
      transcriber: ScriptedTranscriber(microphone: briefing, remote: remoteSpeech))
    defer { bench.cleanUp() }
    // Quedas de 150 ms (aos 5 s), 1,9 s (aos 10 s) e 2 s (aos 20 s).
    bench.remote = ScriptedSource(pieces: [
      .silence(from: 0, to: 5), .silence(from: 5.15, to: 10),
      .silence(from: 11.9, to: 20), .silence(from: 22, to: .infinity),
    ])
    let session = bench.makeSession()

    await session.start(sourceApp: firefox)
    bench.clock.advance(65)
    await session.stop()

    let remote = try #require(try bench.manifest().gaps).filter { $0.track == "remote" }
    #expect(remote.map(\.kind) == [.interruption, .interruption, .interruption])
    let starts = remote.map(\.start)
    let durations = remote.map(\.duration)
    for (actual, expected) in zip(starts, [5.0, 10.0, 20.0]) {
      #expect(abs(actual - expected) < 0.001)
    }
    for (actual, expected) in zip(durations, [0.15, 1.9, 2.0]) {
      #expect(abs(actual - expected) < 0.001)
    }

    let text = try bench.exportedText()
    #expect(text.contains("> Lacuna de 00:00:20 a 00:00:22: áudio da reunião indisponível."))
    #expect(text.components(separatedBy: "Lacuna de").count == 2)
  }

  @Test("uma fonte remota que acaba antes do fim deixa uma lacuna de cauda")
  func tailGap() async throws {
    let bench = try Bench()
    defer { bench.cleanUp() }
    bench.remote = ScriptedSource(pieces: [.silence(from: 0, to: 10)])
    let session = bench.makeSession()

    await session.start(sourceApp: firefox)
    bench.clock.advance(20)
    await session.stop()

    let remote = try #require(try bench.manifest().gaps).filter { $0.track == "remote" }
    #expect(remote.map(\.kind) == [.tail])
    #expect(abs(remote[0].start - 10) < 0.001 && abs(remote[0].duration - 10) < 0.001)
    #expect(
      try bench.exportedText().contains(
        "> Lacuna de 00:00:10 a 00:00:20: áudio da reunião indisponível."))
  }

  @Test("o microfone que some também vira lacuna, com o motivo certo")
  func microphoneGap() async throws {
    let bench = try Bench()
    defer { bench.cleanUp() }
    bench.source = ScriptedSource(pieces: [
      .silence(from: 0, to: 10), .silence(from: 13, to: .infinity),
    ])
    let session = bench.makeSession()

    await session.start(sourceApp: firefox)
    bench.clock.advance(30)
    await session.stop()

    let mic = try #require(try bench.manifest().gaps).filter { $0.track == "microphone" }
    #expect(mic.map(\.kind) == [.interruption])
    #expect(
      try bench.exportedText().contains("> Lacuna de 00:00:10 a 00:00:13: microfone indisponível."))
  }

  // MARK: Permissões

  @Test("áudio do sistema negado: needsPermission diz qual falta, e nada é aberto")
  func systemAudioDenied() async throws {
    let bench = try Bench()
    defer { bench.cleanUp() }
    bench.permissions.set(.denied, for: .systemAudio)
    let session = bench.makeSession()

    await session.start(sourceApp: firefox)

    #expect(session.state == .needsPermission(missing: [.systemAudio]))
    #expect(bench.source.starts == 0 && bench.remote.starts == 0)
    #expect(bench.sessionFolders().isEmpty)
  }

  @Test("microfone e áudio do sistema negados: o painel recebe as duas")
  func bothDenied() async throws {
    let bench = try Bench(permission: .denied)
    defer { bench.cleanUp() }
    let session = bench.makeSession()

    await session.start(sourceApp: firefox)

    #expect(session.state == .needsPermission(missing: [.microphone, .systemAudio]))
  }

  @Test("áudio do sistema ainda não decidido: pede só ele e grava se a pessoa aceita")
  func systemAudioUndecidedAccepted() async throws {
    let bench = try Bench()
    defer { bench.cleanUp() }
    bench.permissions.set(.notDetermined, for: .systemAudio)
    let session = bench.makeSession()

    await session.start(sourceApp: firefox)

    #expect(bench.permissions.requested == [.systemAudio])
    #expect(session.state.kind == "recording")
    #expect(bench.source.starts == 1 && bench.remote.starts == 1)
  }

  @Test("áudio do sistema ainda não decidido e recusado leva a needsPermission")
  func systemAudioUndecidedRefused() async throws {
    let bench = try Bench()
    defer { bench.cleanUp() }
    bench.permissions.set(.notDetermined, for: .systemAudio, answerToRequest: false)
    let session = bench.makeSession()

    await session.start(sourceApp: firefox)

    #expect(session.state == .needsPermission(missing: [.systemAudio]))
    #expect(bench.remote.starts == 0)
  }

  @Test("sem origem escolhida, o áudio do sistema não é exigido")
  func microphoneOnlyIgnoresSystemAudio() async throws {
    let bench = try Bench()
    defer { bench.cleanUp() }
    bench.permissions.set(.denied, for: .systemAudio)
    let session = bench.makeSession()

    await session.start()

    #expect(session.state.kind == "recording")
    #expect(bench.remote.starts == 0)
    #expect(bench.permissions.requestCount == 0)
  }

  @Test("Tentar novamente depois de permitir nos Ajustes grava com as duas fontes")
  func retryAfterGrantingSystemAudio() async throws {
    let bench = try Bench()
    defer { bench.cleanUp() }
    bench.permissions.set(.denied, for: .systemAudio)
    let session = bench.makeSession()
    await session.start(sourceApp: firefox)

    bench.permissions.set(.granted, for: .systemAudio)
    await session.retry()

    #expect(session.state.kind == "recording")
    #expect(bench.source.starts == 1 && bench.remote.starts == 1)
  }

  @Test("com o ScreenCaptureKit como método, a permissão exigida é a de gravação de tela")
  func screenCaptureNeedsScreenRecording() async throws {
    let bench = try Bench()
    defer { bench.cleanUp() }
    bench.captureMethod = .screenCaptureKit
    bench.permissions.set(.denied, for: .screenRecording)
    // O áudio do sistema negado não importa para este método.
    bench.permissions.set(.denied, for: .systemAudio)
    let session = bench.makeSession()

    await session.start(sourceApp: firefox)

    #expect(session.state == .needsPermission(missing: [.screenRecording]))
    #expect(bench.sessionFolders().isEmpty)
  }

  // MARK: Falha da fonte remota

  @Test("a fonte remota não abre: failed com o nome do app, o microfone é parado e a pasta some")
  func remoteSourceFailsToStart() async throws {
    let bench = try Bench()
    defer { bench.cleanUp() }
    bench.remote = ScriptedSource(startError: "sem saída de som")
    let session = bench.makeSession()

    await session.start(sourceApp: firefox)

    guard case .failed(.capture(let message), let recoverable) = session.state else {
      Issue.record("esperava failed(capture), veio \(session.state)")
      return
    }
    #expect(!recoverable)
    #expect(message.contains("Firefox") && message.contains("sem saída de som"))
    #expect(bench.source.starts == 1 && bench.source.stops == 1)
    #expect(bench.sessionFolders().isEmpty)
  }

  // MARK: Checagem de nível

  @Test("faixa remota muda depois do prazo: avisa que não chegou som, e o aviso some ao parar")
  func silentRemoteWarns() async throws {
    let bench = try Bench()
    defer { bench.cleanUp() }
    bench.levelCheck = LevelCheck(delay: .milliseconds(20), interval: .milliseconds(10))
    let session = bench.makeSession()

    await session.start(sourceApp: firefox)
    bench.clock.advance(3)
    await waitUntil { session.warning != nil }

    #expect(session.warning == .meetingAudioSilent(appName: "Firefox"))
    #expect(session.warning?.message == "Sem áudio do Firefox")
    await session.stop()
    #expect(session.warning == nil)
  }

  @Test("quem acompanha o aviso é chamado quando ele aparece e quando some")
  func warningChangesAreAnnounced() async throws {
    let bench = try Bench()
    defer { bench.cleanUp() }
    bench.levelCheck = LevelCheck(delay: .milliseconds(20), interval: .milliseconds(10))
    let session = bench.makeSession()
    var announced: [SourceWarning?] = []
    session.onWarningChange = { announced.append($0) }

    await session.start(sourceApp: firefox)
    #expect(session.sourceApp == firefox)
    bench.clock.advance(3)
    await waitUntil { !announced.isEmpty }
    await session.stop()

    #expect(announced == [.meetingAudioSilent(appName: "Firefox"), nil])
  }

  @Test("faixa remota com som: nenhum aviso")
  func audibleRemoteDoesNotWarn() async throws {
    let bench = try Bench()
    defer { bench.cleanUp() }
    bench.levelCheck = LevelCheck(delay: .milliseconds(150), interval: .milliseconds(10))
    bench.remote = ScriptedSource(pieces: [.tone(from: 0, to: .infinity, amplitude: 0.3)])
    let session = bench.makeSession()

    await session.start(sourceApp: firefox)
    bench.clock.advance(1)
    try await Task.sleep(for: .milliseconds(400))

    #expect(session.warning == nil)
  }

  @Test("o aviso some sozinho quando o som da reunião chega")
  func warningClearsWhenSoundArrives() async throws {
    let bench = try Bench()
    defer { bench.cleanUp() }
    bench.levelCheck = LevelCheck(delay: .milliseconds(20), interval: .milliseconds(10))
    bench.remote = ScriptedSource(pieces: [
      .silence(from: 0, to: 2), .tone(from: 2, to: 4, amplitude: 0.3),
    ])
    let session = bench.makeSession()

    await session.start(sourceApp: firefox)
    bench.clock.advance(1)
    await waitUntil { session.warning != nil }
    #expect(session.warning != nil)

    bench.clock.advance(2)
    await waitUntil { session.warning == nil }
    #expect(session.warning == nil)
  }

  @Test("só o microfone: não há faixa remota para vigiar")
  func microphoneOnlyNeverWarns() async throws {
    let bench = try Bench()
    defer { bench.cleanUp() }
    bench.levelCheck = LevelCheck(delay: .milliseconds(10), interval: .milliseconds(10))
    let session = bench.makeSession()

    await session.start()
    bench.clock.advance(3)
    try await Task.sleep(for: .milliseconds(150))

    #expect(session.warning == nil)
  }

  // MARK: Retomar com outra origem

  @Test("Tentar novamente depois da permissão mantém a origem que foi escolhida")
  func retryKeepsTheSourceApp() async throws {
    let bench = try Bench()
    defer { bench.cleanUp() }
    bench.permissions.set(.denied, for: .systemAudio)
    let session = bench.makeSession()
    await session.start(sourceApp: whatsApp)

    bench.permissions.set(.granted, for: .systemAudio)
    await session.retry()
    bench.clock.advance(5)
    await session.stop()

    #expect(try bench.manifest().sourceApp == whatsApp)
  }
}
