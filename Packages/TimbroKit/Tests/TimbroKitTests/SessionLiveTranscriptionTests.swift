import Foundation
import Synchronization
import Testing

@testable import TimbroKit

/// Os testes rodam juntos com a suíte inteira, em build de depuração: a espera por uma fila de
/// fundo precisa de folga.
private let patience = Duration.seconds(30)

/// Um motor em que a faixa da reunião para no primeiro bipe dela até o teste soltar: a faixa que
/// alcança a gravação depois da outra.
private final class LaggingMeetingEngine: StreamingTranscriber {
  private let released = Mutex(false)
  private let base = BeepLiveTranscriber(holdBack: 10)

  func release() { released.withLock { $0 = true } }

  func transcribe(
    live audio: LiveAudio, language: Locale, vocabulary: [String],
    finalized: @escaping FinalizedSpeech
  ) async throws {
    try await base.transcribe(live: audio, language: language, vocabulary: vocabulary) {
      segments, through in
      if segments.contains(where: { $0.text == "bip 1700" }) {
        while !self.released.withLock({ $0 }) { try? await Task.sleep(for: .milliseconds(5)) }
      }
      await finalized(segments, through)
    }
  }
}

private let microphoneBeeps: [(at: Double, frequency: Double)] = [
  (5, 300), (20, 500), (40, 700),
]
private let meetingBeeps: [(at: Double, frequency: Double)] = [(12, 900), (33, 1100)]

/// Os mesmos trechos, a menos de 2 ms (o arquivo guarda 16 bits, o ao vivo vê o Float32).
private func expectSame(
  _ actual: [Segment]?, _ expected: [Segment], sourceLocation: SourceLocation = #_sourceLocation
) {
  let actual = actual ?? []
  #expect(actual.map(\.text) == expected.map(\.text), sourceLocation: sourceLocation)
  guard actual.count == expected.count else { return }
  for (a, e) in zip(actual, expected) {
    #expect(abs(a.start - e.start) < 0.002, sourceLocation: sourceLocation)
    #expect(abs(a.end - e.end) < 0.002, sourceLocation: sourceLocation)
  }
}

extension Bench {
  fileprivate var partialURL: URL { sessionFolder.appending(path: "transcricao-parcial.json") }

  fileprivate func partial() -> PartialTranscript? {
    guard let data = try? Data(contentsOf: partialURL) else { return nil }
    return try? JSONDecoder().decode(PartialTranscript.self, from: data)
  }

  fileprivate func covered(_ role: TrackRole) -> Double {
    partial()?.tracks[role.rawValue]?.covered ?? -1
  }

  fileprivate func rawTranscript() throws -> RawTranscript {
    try JSONDecoder().decode(
      RawTranscript.self,
      from: Data(contentsOf: sessionFolder.appending(path: "transcricao-bruta.json")))
  }

  fileprivate func track(_ name: String) -> URL { sessionFolder.appending(path: name) }
}

@MainActor
@Suite("Sessão: transcrição durante a gravação")
struct SessionLiveTranscriptionTests {
  private func bench(
    live: BeepLiveTranscriber = BeepLiveTranscriber(),
    file: BeepFileTranscriber = BeepFileTranscriber(),
    limits: LiveTranscriptionLimits = quickLimits()
  ) throws -> Bench {
    let bench = try Bench()
    bench.live = live
    bench.fileTranscriber = file
    bench.liveLimits = limits
    bench.keepAudio = true
    bench.source = ScriptedSource(pieces: beepPieces(microphoneBeeps))
    bench.remote = ScriptedSource(pieces: beepPieces(meetingBeeps))
    return bench
  }

  // MARK: Ao parar

  @Test("ao parar, usa o que já foi transcrito e não lê as faixas do disco")
  func usesWhatWasTranscribedLive() async throws {
    let live = BeepLiveTranscriber()
    let file = BeepFileTranscriber()
    let bench = try bench(live: live, file: file)
    defer { bench.cleanUp() }
    let session = bench.makeSession()

    await session.start(sourceApp: firefox)
    bench.clock.tick(45)
    await session.stop()

    #expect(session.state.kind == "saved")
    #expect(live.starts == 2)
    #expect(live.languages == ["pt-BR", "pt-BR"])
    #expect(file.requests.isEmpty)
    let raw = try bench.rawTranscript()
    #expect(raw.microphone.map(\.text) == ["bip 300", "bip 500", "bip 700"])
    #expect(raw.remote?.map(\.text) == ["bip 900", "bip 1100"])
    expectSame(raw.microphone, try Beeps.segments(in: bench.track("microfone.caf")))
    expectSame(raw.remote, try Beeps.segments(in: bench.track("remota.caf")))
    // O documento está pronto: a parte salva não serve mais.
    #expect(!FileManager.default.fileExists(atPath: bench.partialURL.path))
  }

  @Test("com pausa, retomada e queda de fonte, os tempos ao vivo são os do arquivo")
  func pauseAndDropKeepTheSameTimes() async throws {
    let file = BeepFileTranscriber()
    let bench = try bench(file: file)
    defer { bench.cleanUp() }
    // O bipe aos 20 s cai dentro da pausa (a fonte teima em entregar e o gravador descarta), e a
    // fonte deixa de entregar dos 30 aos 36 s.
    bench.source = ScriptedSource(
      pieces: beepPieces([(5, 300), (20, 500), (40, 700), (70, 900)], dropped: 30...36),
      honorsPause: false)
    bench.remote = ScriptedSource(pieces: beepPieces([(8, 1100), (50, 1300)]))
    let session = bench.makeSession()

    await session.start(sourceApp: firefox)
    bench.clock.tick(15)
    await session.pause()
    bench.clock.tick(10)
    await session.resume()
    bench.clock.tick(55)
    await session.stop()

    #expect(session.state.kind == "saved")
    #expect(file.requests.isEmpty)
    let raw = try bench.rawTranscript()
    #expect(raw.microphone.map(\.text) == ["bip 300", "bip 700", "bip 900"])
    #expect(raw.microphone.map { $0.start.rounded() } == [5, 30, 60])
    #expect(raw.remote?.map { $0.start.rounded() } == [8, 40])
    expectSame(raw.microphone, try Beeps.segments(in: bench.track("microfone.caf")))
    expectSame(raw.remote, try Beeps.segments(in: bench.track("remota.caf")))
    #expect(try bench.manifest().gaps?.contains { $0.kind == .interruption } == true)
  }

  @Test("quando o transcritor não acompanha, nada de áudio se perde e a faixa vem do arquivo")
  func laggingTranscriberFallsBackToTheFile() async throws {
    let file = BeepFileTranscriber()
    let bench = try bench(
      live: BeepLiveTranscriber(.stalls), file: file,
      limits: quickLimits(queueBlocks: 4, finishTimeout: .seconds(60)))
    defer { bench.cleanUp() }
    let session = bench.makeSession()
    let started = ContinuousClock.now

    await session.start(sourceApp: firefox)
    bench.clock.tick(45)
    await session.stop()

    #expect(session.state.kind == "saved")
    // Com a fila cheia, parar não espera o motor travado: fica longe do prazo dele. A folga é para
    // a suíte inteira rodando junto.
    #expect(ContinuousClock.now - started < .seconds(30))
    #expect(file.requests.map(\.name) == ["microfone.caf", "remota.caf"])
    for request in file.requests { #expect(abs(request.duration - 45) < 0.01) }
    #expect(try bench.rawTranscript().microphone.map(\.text) == ["bip 300", "bip 500", "bip 700"])
    #expect(!FileManager.default.fileExists(atPath: bench.partialURL.path))
  }

  @Test("quando o motor ao vivo falha, a faixa é transcrita do arquivo, como antes")
  func failingTranscriberFallsBackToTheFile() async throws {
    let file = BeepFileTranscriber()
    let bench = try bench(live: BeepLiveTranscriber(.fails(.failed("roteiro"))), file: file)
    defer { bench.cleanUp() }
    let session = bench.makeSession()

    await session.start(sourceApp: firefox)
    bench.clock.tick(45)
    await session.stop()

    #expect(session.state.kind == "saved")
    #expect(file.requests.map(\.name) == ["microfone.caf", "remota.caf"])
    #expect(try bench.rawTranscript().remote?.map(\.text) == ["bip 900", "bip 1100"])
  }

  @Test("um motor que não termina ao parar não prende a sessão: depois do prazo, vale o arquivo")
  func hungTranscriberTimesOut() async throws {
    let file = BeepFileTranscriber()
    let bench = try bench(
      live: BeepLiveTranscriber(.hangsAtTheEnd), file: file,
      limits: quickLimits(finishTimeout: .milliseconds(100)))
    defer { bench.cleanUp() }
    let session = bench.makeSession()

    await session.start()
    bench.clock.tick(25)
    await session.stop()

    #expect(session.state.kind == "saved")
    #expect(file.requests.map(\.name) == ["microfone.caf"])
  }

  // MARK: Interruptor e motor

  @Test("com a transcrição ao vivo desligada, é o comportamento de antes")
  func switchOffKeepsTheOldBehaviour() async throws {
    let live = BeepLiveTranscriber()
    let file = BeepFileTranscriber()
    let bench = try bench(live: live, file: file, limits: quickLimits(checkpointEvery: 1))
    defer { bench.cleanUp() }
    bench.transcribesLive = false
    let session = bench.makeSession()

    await session.start(sourceApp: firefox)
    bench.clock.tick(45)
    await session.pause()
    try await Task.sleep(for: .milliseconds(40))
    #expect(!FileManager.default.fileExists(atPath: bench.partialURL.path))
    await session.stop()

    #expect(session.state.kind == "saved")
    #expect(live.starts == 0)
    #expect(file.requests.map(\.name) == ["microfone.caf", "remota.caf"])
    #expect(try bench.rawTranscript().microphone.map(\.text) == ["bip 300", "bip 500", "bip 700"])
  }

  @Test("com o Parakeet congelado ao iniciar, nada é transcrito ao vivo")
  func parakeetIsNotTranscribedLive() async throws {
    let live = BeepLiveTranscriber()
    let parakeet = BeepFileTranscriber()
    let bench = try bench(live: live)
    defer { bench.cleanUp() }
    bench.engine = .parakeet
    bench.parakeet = parakeet
    let session = bench.makeSession()

    await session.start()
    bench.clock.tick(25)
    await session.stop()

    #expect(session.state.kind == "saved")
    #expect(live.starts == 0)
    #expect(parakeet.requests.map(\.name) == ["microfone.caf"])
  }

  // MARK: Ponto de salvamento

  @Test("durante a gravação, o que já é final vai para o arquivo parcial, com a marca")
  func savesCheckpointsWhileRecording() async throws {
    let bench = try bench(live: BeepLiveTranscriber(holdBack: 10), limits: quickLimits())
    defer { bench.cleanUp() }
    let session = bench.makeSession()

    await session.start(sourceApp: firefox)
    bench.clock.tick(45)
    await waitUntil(timeout: patience) {
      bench.covered(.microphone) >= 15 && bench.covered(.remote) >= 15
    }

    let partial = try #require(bench.partial())
    #expect(partial.engine == .apple)
    #expect(partial.language == "pt-BR")
    let microphone = try #require(partial.tracks[TrackRole.microphone.rawValue])
    #expect(!microphone.isComplete)
    #expect(microphone.covered <= 35.001)
    #expect(microphone.segments.first?.text == "bip 300")
    #expect(microphone.segments.allSatisfy { $0.end <= microphone.covered + 0.001 })
    await session.stop()
  }

  @Test("pausar salva o que já é final, sem esperar o intervalo")
  func pausingSavesACheckpoint() async throws {
    let live = BeepLiveTranscriber(holdBack: 1)
    let bench = try bench(live: live, limits: quickLimits(checkpointEvery: 3_600))
    defer { bench.cleanUp() }
    let session = bench.makeSession()

    await session.start()
    bench.clock.tick(30)
    await waitUntil(timeout: patience) { (live.consumed.first ?? 0) >= 30 }
    #expect(bench.partial() == nil)
    await session.pause()
    await waitUntil(timeout: patience) { bench.covered(.microphone) >= 28 }

    #expect(bench.partial()?.tracks[TrackRole.microphone.rawValue]?.segments.count == 2)
    await session.stop()
  }

  @Test("a faixa que alcança a gravação depois da outra também vai para o disco")
  func aTrackThatCatchesUpLaterIsSavedToo() async throws {
    let engine = LaggingMeetingEngine()
    let bench = try bench(limits: quickLimits(checkpointEvery: 1))
    defer { bench.cleanUp() }
    bench.live = engine
    bench.source = ScriptedSource(pieces: beepPieces([(5, 300), (60, 900)]))
    bench.remote = ScriptedSource(pieces: beepPieces([(15, 1700), (60, 1900)]))
    let session = bench.makeSession()
    await session.start(sourceApp: firefox)
    bench.clock.tick(97)
    await waitUntil(timeout: patience) { bench.covered(.microphone) >= 86.9 }

    // O relógio da gravação não anda mais: a reunião precisa ser salva pelo que ela mesma avançou.
    engine.release()
    await waitUntil(timeout: patience) { bench.covered(.remote) >= 86.9 }

    #expect(bench.covered(.remote) >= 86.9)
    await session.stop()
  }

  // MARK: Recuperação

  /// Grava 97 s e deixa a sessão aberta, com a parte salva cobrindo até os 87 s: os bipes dos 5
  /// aos 86 s estão salvos, o dos 90 s não. O processo "cai" aqui.
  private func crashedRecording() async throws -> (Bench, Session) {
    let bench = try bench(
      live: BeepLiveTranscriber(holdBack: 10), limits: quickLimits(checkpointEvery: 1))
    let beeps: [(at: Double, frequency: Double)] = [
      (5, 300), (20, 500), (40, 700), (60, 900), (70, 1100), (86.2, 1300), (90, 1500),
    ]
    bench.source = ScriptedSource(pieces: beepPieces(beeps))
    bench.remote = ScriptedSource(pieces: beepPieces([(15, 1700), (88, 1900)]))
    let session = bench.makeSession()
    await session.start(sourceApp: firefox)
    bench.clock.tick(97)
    await waitUntil(timeout: patience) {
      bench.covered(.microphone) >= 86.9 && bench.covered(.remote) >= 86.9
    }
    await waitUntil(timeout: patience) {
      TrackFileProbe.duration(of: bench.track("remota.caf")) >= 96.99
    }
    return (bench, session)
  }

  private func recover(
    _ fresh: Bench, file: BeepFileTranscriber = BeepFileTranscriber()
  ) async -> (Session, BeepFileTranscriber) {
    fresh.fileTranscriber = file
    fresh.live = BeepLiveTranscriber()
    fresh.keepAudio = true
    let session = fresh.makeSession()
    session.resumePendingSessions()
    await session.recover(fixedID)
    return (session, file)
  }

  @Test("depois de um kill -9, vale a parte salva mais o resto do arquivo, sem repetir nem perder")
  func recoversWithTheSavedPartAndTheRestOfTheFile() async throws {
    let (bench, crashed) = try await crashedRecording()
    defer { bench.cleanUp() }
    let fresh = try Bench.reopening(bench)
    defer { fresh.cleanUp() }

    let (session, file) = await recover(fresh)

    #expect(session.state.kind == "saved")
    // Só o rabo, a partir de um pouco antes da marca (87 s), e nunca a faixa inteira.
    #expect(file.requests.map(\.name) == ["microfone-restante.caf", "remota-restante.caf"])
    for request in file.requests { #expect(abs(request.duration - 11) < 1.5) }
    let raw = try fresh.rawTranscript()
    expectSame(raw.microphone, try Beeps.segments(in: fresh.track("microfone.caf")))
    expectSame(raw.remote, try Beeps.segments(in: fresh.track("remota.caf")))
    #expect(raw.microphone.count == 7)
    let leftovers = try FileManager.default.contentsOfDirectory(atPath: fresh.sessionFolder.path)
    #expect(!leftovers.contains { $0.contains("restante") })
    #expect(!leftovers.contains("transcricao-parcial.json"))
    await crashed.stop()
  }

  @Test("na recuperação, o resto do microfone perde o eco com a reunião a partir do mesmo instante")
  func recoveryCancelsTheEchoOfTheTail() async throws {
    let (bench, crashed) = try await crashedRecording()
    defer { bench.cleanUp() }
    let fresh = try Bench.reopening(bench)
    defer { fresh.cleanUp() }
    let canceller = CopyingCanceller()
    fresh.preparation = AudioPreparation(echoCanceller: canceller)

    let (session, file) = await recover(fresh)

    #expect(session.state.kind == "saved")
    #expect(
      file.requests.map(\.name)
        == ["microfone-restante-preparada.caf", "remota-restante.caf"])
    let request = try #require(canceller.requests.first)
    #expect(canceller.requests.count == 1)
    #expect(request.microphone == "microfone-restante.caf")
    #expect(request.reference == "remota.caf")
    // O resto começa um pouco antes da marca (87 s), e a referência, no mesmo instante.
    #expect(abs(request.referenceStart - 86) < 1.5)
    let raw = try fresh.rawTranscript()
    #expect(raw.microphone.count == 7)
    await crashed.stop()
  }

  @Test("uma parte salva corrompida cai no caminho de antes, a faixa inteira")
  func corruptPartialFallsBackToTheWholeFile() async throws {
    let (bench, crashed) = try await crashedRecording()
    defer { bench.cleanUp() }
    let fresh = try Bench.reopening(bench)
    defer { fresh.cleanUp() }
    try Data("{lixo".utf8).write(to: fresh.partialURL)

    let (session, file) = await recover(fresh)

    #expect(session.state.kind == "saved")
    #expect(file.requests.map(\.name) == ["microfone.caf", "remota.caf"])
    #expect(try fresh.rawTranscript().microphone.count == 7)
    await crashed.stop()
  }

  @Test(
    "uma parte salva que não bate com a gravação também é ignorada",
    arguments: ["marca além do áudio", "outro idioma", "esquema novo"])
  func inconsistentPartialIsIgnored(problem: String) async throws {
    let (bench, crashed) = try await crashedRecording()
    defer { bench.cleanUp() }
    let fresh = try Bench.reopening(bench)
    defer { fresh.cleanUp() }
    var partial = try #require(fresh.partial())
    switch problem {
    case "marca além do áudio":
      for role in partial.tracks.keys { partial.tracks[role]?.covered = 10_000 }
    case "outro idioma": partial.language = "en-US"
    default: partial.schema = 99
    }
    try JSONEncoder().encode(partial).write(to: fresh.partialURL)

    let (session, file) = await recover(fresh)

    #expect(session.state.kind == "saved")
    #expect(file.requests.map(\.name) == ["microfone.caf", "remota.caf"])
    await crashed.stop()
  }

  @Test("com a transcrição ao vivo desligada na volta, a recuperação transcreve a faixa inteira")
  func switchOffIgnoresTheSavedPart() async throws {
    let (bench, crashed) = try await crashedRecording()
    defer { bench.cleanUp() }
    let fresh = try Bench.reopening(bench)
    defer { fresh.cleanUp() }
    fresh.transcribesLive = false

    let (session, file) = await recover(fresh)

    #expect(session.state.kind == "saved")
    #expect(file.requests.map(\.name) == ["microfone.caf", "remota.caf"])
    await crashed.stop()
  }

  @Test("se o rabo não transcreve, a faixa inteira é transcrita")
  func failingTailFallsBackToTheWholeFile() async throws {
    let (bench, crashed) = try await crashedRecording()
    defer { bench.cleanUp() }
    let fresh = try Bench.reopening(bench)
    defer { fresh.cleanUp() }

    let (session, file) = await recover(fresh, file: BeepFileTranscriber(failing: "restante"))

    #expect(session.state.kind == "saved")
    #expect(
      file.requests.map(\.name) == [
        "microfone-restante.caf", "microfone.caf", "remota-restante.caf", "remota.caf",
      ])
    #expect(try fresh.rawTranscript().microphone.count == 7)
    await crashed.stop()
  }
}
