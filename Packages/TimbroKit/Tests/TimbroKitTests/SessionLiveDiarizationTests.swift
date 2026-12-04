import Foundation
import Testing

@testable import TimbroKit

/// Os testes rodam juntos com a suíte inteira, em build de depuração: a espera por uma fila de
/// fundo precisa de folga.
private let patience = Duration.seconds(30)

/// Duas pessoas na reunião, uma em 900 Hz e a outra em 1300 Hz. Há falas dos dois lados de cada
/// divisa entre janelas (10,5 s, 19,5 s e 28 s).
private let meetingBeeps: [(at: Double, frequency: Double)] = [
  (2, 900), (6, 1300), (11.5, 900), (15, 1300), (21.5, 900), (25, 1300), (29, 900),
]

/// A gravação das reuniões daqui, em segundos: três janelas inteiras e o resto.
private let meetingSeconds = 31

/// Janelas de 12 s, repetindo 3, e a do fim com pelo menos 5. Curtas, porque cada teste grava a
/// reunião na `Session`, no ator principal, junto com a suíte inteira.
private func shortLimits(queueBlocks: Int = 10_000, finishTimeout: Duration = .seconds(5))
  -> LiveDiarizationLimits
{
  var limits = quickDiarizationLimits(queueBlocks: queueBlocks, finishTimeout: finishTimeout)
  limits.windows = DiarizationWindows(length: 12, overlap: 3, minimumLast: 5)
  return limits
}

/// O que o `turnos-de-voz.json` tem de dizer: a primeira voz a falar é S1.
private let expectedVoices: [(group: String, at: Double)] = meetingBeeps.map {
  ($0.frequency == 900 ? "S1" : "S2", $0.at)
}

private func expectVoices(
  _ turns: [VoiceTurn], _ expected: [(group: String, at: Double)] = expectedVoices,
  sourceLocation: SourceLocation = #_sourceLocation
) {
  #expect(turns.map(\.group) == expected.map(\.group), sourceLocation: sourceLocation)
  guard turns.count == expected.count else { return }
  for (turn, beep) in zip(turns, expected) {
    #expect(abs(turn.start - beep.at) < 0.05, sourceLocation: sourceLocation)
    #expect(abs(turn.end - beep.at - 0.4) < 0.05, sourceLocation: sourceLocation)
  }
}

extension Bench {
  fileprivate var voicesURL: URL { sessionFolder.appending(path: "vozes-parciais.json") }

  fileprivate func savedVoices() -> PartialVoices? {
    guard let data = try? Data(contentsOf: voicesURL) else { return nil }
    return try? JSONDecoder().decode(PartialVoices.self, from: data)
  }

  fileprivate func voiceTurns() throws -> [VoiceTurn] {
    try JSONDecoder().decode(
      [VoiceTurn].self,
      from: Data(contentsOf: sessionFolder.appending(path: "turnos-de-voz.json")))
  }
}

/// O separador da faixa inteira, que aqui só marca que foi usado.
private let wholeTrack = [VoiceTurn(group: "inteira", start: 0, end: 31)]

@MainActor
@Suite("Sessão: vozes separadas durante a gravação", .serialized)
struct SessionLiveDiarizationTests {
  private func bench(
    windows: BeepWindowDiarizer = BeepWindowDiarizer(),
    limits: LiveDiarizationLimits = shortLimits()
  ) throws -> Bench {
    let bench = try Bench()
    bench.fileTranscriber = BeepFileTranscriber()
    bench.liveLimits = quickLimits()
    bench.keepAudio = true
    bench.source = ScriptedSource(pieces: beepPieces([(5, 300), (24, 500)]))
    bench.remote = ScriptedSource(pieces: beepPieces(meetingBeeps))
    bench.diarizer = ScriptedDiarizer(wholeTrack)
    bench.windowDiarizer = windows
    bench.diarizationLimits = limits
    return bench
  }

  private func record(_ bench: Bench, seconds: Int = meetingSeconds) async -> Session {
    let session = bench.makeSession()
    await session.start(sourceApp: firefox)
    bench.clock.tick(seconds)
    await session.stop()
    return session
  }

  // MARK: Ao parar

  @Test("ao parar, as vozes saem das janelas ouvidas na gravação, sem reler a faixa inteira")
  func usesTheWindowsHeardWhileRecording() async throws {
    let windows = BeepWindowDiarizer()
    let bench = try bench(windows: windows)
    defer { bench.cleanUp() }

    let session = await record(bench)

    #expect(session.state.kind == "saved")
    #expect(session.voiceSeparationNote == nil)
    #expect(bench.diarizer?.receivedTracks.isEmpty == true)
    #expect(windows.requests.map { $0.rounded() } == [12, 12, 12, 5])
    expectVoices(try bench.voiceTurns())
    // Com o documento pronto, as impressões das vozes saem da pasta.
    #expect(!FileManager.default.fileExists(atPath: bench.voicesURL.path))
  }

  @Test("durante a gravação, cada janela pronta vai para o vozes-parciais.json")
  func savesEachWindowWhileRecording() async throws {
    let bench = try bench()
    defer { bench.cleanUp() }
    let session = bench.makeSession()

    await session.start(sourceApp: firefox)
    bench.clock.tick(22)
    await waitUntil(timeout: patience) { bench.savedVoices()?.windows.count == 2 }

    let saved = try #require(bench.savedVoices())
    #expect(!saved.isComplete)
    #expect(saved.shape == bench.diarizationLimits.windows)
    #expect(saved.windows.map(\.start) == [0, 9])
    await session.stop()
  }

  @Test("sem origem, não há vozes a ouvir")
  func microphoneOnlyHearsNoVoices() async throws {
    let windows = BeepWindowDiarizer()
    let bench = try bench(windows: windows)
    defer { bench.cleanUp() }
    let session = bench.makeSession()

    await session.start()
    bench.clock.tick(15)
    await session.stop()

    #expect(session.state.kind == "saved")
    #expect(windows.requests.isEmpty)
  }

  @Test("com a transcrição ao vivo desligada, as vozes são separadas só ao parar")
  func switchOffSeparatesOnlyAtTheEnd() async throws {
    let windows = BeepWindowDiarizer()
    let bench = try bench(windows: windows)
    defer { bench.cleanUp() }
    bench.transcribesLive = false

    let session = await record(bench)

    #expect(session.state.kind == "saved")
    #expect(windows.requests.isEmpty)
    #expect(bench.diarizer?.receivedTracks.map(\.lastPathComponent) == ["remota.caf"])
  }

  // MARK: Recuos

  @Test(
    "quando o ao vivo não serve, a faixa inteira é separada, como antes",
    arguments: ["uma janela falha", "a fila perde um trecho", "a última não termina"])
  func fallsBackToTheWholeTrack(problem: String) async throws {
    let windows: BeepWindowDiarizer
    var limits = shortLimits()
    switch problem {
    case "uma janela falha": windows = BeepWindowDiarizer(.fails(from: 2))
    case "a fila perde um trecho":
      windows = BeepWindowDiarizer(.hangs(from: 1))
      limits = shortLimits(queueBlocks: 4)
    default:
      windows = BeepWindowDiarizer(.hangs(from: 4))
      limits = shortLimits(finishTimeout: .milliseconds(200))
    }
    let bench = try bench(windows: windows, limits: limits)
    defer { bench.cleanUp() }

    let session = await record(bench)

    #expect(session.state.kind == "saved")
    #expect(session.voiceSeparationNote == nil)
    #expect(bench.diarizer?.receivedTracks.map(\.lastPathComponent) == ["remota.caf"])
    #expect(try bench.voiceTurns() == wholeTrack)
    #expect(!FileManager.default.fileExists(atPath: bench.voicesURL.path))
  }

  @Test("se a transcrição falha, Tentar novamente aproveita as janelas já ouvidas")
  func retryKeepsTheWindows() async throws {
    let bench = try bench()
    defer { bench.cleanUp() }
    bench.fileTranscriber = nil
    bench.transcriber = ScriptedTranscriber([
      .failure(.failed("roteiro")), .segments([Segment(start: 3, end: 3.4, text: "Oi.")]),
    ])
    let session = await record(bench)
    #expect(session.state.kind == "failed")

    await session.retry()

    #expect(session.state.kind == "saved")
    #expect(bench.diarizer?.receivedTracks.isEmpty == true)
    expectVoices(try bench.voiceTurns())
  }

  // MARK: Recuperação

  /// Grava `seconds` e deixa a sessão aberta, esperando as janelas prontas e o áudio no disco. O
  /// processo "cai" aqui.
  private func crashedRecording(seconds: Int = meetingSeconds, windows: Int = 3) async throws -> (
    Bench, Session
  ) {
    let bench = try bench()
    let session = bench.makeSession()
    await session.start(sourceApp: firefox)
    bench.clock.tick(seconds)
    if windows > 0 {
      await waitUntil(timeout: patience) { bench.savedVoices()?.windows.count == windows }
    }
    for name in ["microfone.caf", "remota.caf"] {
      let url = bench.sessionFolder.appending(path: name)
      await waitUntil(timeout: patience) {
        TrackFileProbe.duration(of: url) >= Double(seconds) - 0.01
      }
    }
    return (bench, session)
  }

  private func recover(_ fresh: Bench, windows: BeepWindowDiarizer = BeepWindowDiarizer())
    async -> Session
  {
    fresh.fileTranscriber = BeepFileTranscriber()
    fresh.windowDiarizer = windows
    fresh.diarizer = ScriptedDiarizer(wholeTrack)
    fresh.diarizationLimits = shortLimits()
    fresh.keepAudio = true
    let session = fresh.makeSession()
    session.resumePendingSessions()
    await session.recover(fixedID)
    return session
  }

  @Test("depois de um kill -9, valem as janelas salvas, e só o resto da faixa é separado")
  func recoversWithTheSavedWindows() async throws {
    let (bench, crashed) = try await crashedRecording()
    defer { bench.cleanUp() }
    let fresh = try Bench.reopening(bench)
    defer { fresh.cleanUp() }
    let windows = BeepWindowDiarizer()

    let session = await recover(fresh, windows: windows)

    #expect(session.state.kind == "saved")
    // Três janelas salvas (até os 30 s): sobra a do fim, com o mínimo de 5 s.
    #expect(windows.requests.map { $0.rounded() } == [5])
    #expect(fresh.diarizer?.receivedTracks.isEmpty == true)
    expectVoices(try fresh.voiceTurns())
    #expect(!FileManager.default.fileExists(atPath: fresh.voicesURL.path))
    await crashed.stop()
  }

  @Test("depois de um kill -9 antes da primeira janela, a faixa inteira é separada")
  func recoversWithoutWindows() async throws {
    let (bench, crashed) = try await crashedRecording(seconds: 8, windows: 0)
    defer { bench.cleanUp() }
    let fresh = try Bench.reopening(bench)
    defer { fresh.cleanUp() }
    let windows = BeepWindowDiarizer()

    let session = await recover(fresh, windows: windows)

    #expect(session.state.kind == "saved")
    #expect(windows.requests.isEmpty)
    #expect(fresh.diarizer?.receivedTracks.map(\.lastPathComponent) == ["remota.caf"])
    await crashed.stop()
  }

  @Test("janelas salvas que não abrem são ignoradas, e a faixa inteira é separada")
  func unreadableWindowsAreIgnored() async throws {
    let (bench, crashed) = try await crashedRecording()
    defer { bench.cleanUp() }
    let fresh = try Bench.reopening(bench)
    defer { fresh.cleanUp() }
    try Data("{lixo".utf8).write(to: fresh.voicesURL)
    let windows = BeepWindowDiarizer()

    let session = await recover(fresh, windows: windows)

    #expect(session.state.kind == "saved")
    #expect(windows.requests.isEmpty)
    #expect(fresh.diarizer?.receivedTracks.map(\.lastPathComponent) == ["remota.caf"])
    #expect(!FileManager.default.fileExists(atPath: fresh.voicesURL.path))
    await crashed.stop()
  }

  @Test("com a transcrição ao vivo desligada na volta, a faixa inteira é separada")
  func switchOffIgnoresTheSavedWindows() async throws {
    let (bench, crashed) = try await crashedRecording()
    defer { bench.cleanUp() }
    let fresh = try Bench.reopening(bench)
    defer { fresh.cleanUp() }
    fresh.transcribesLive = false

    let session = await recover(fresh)

    #expect(session.state.kind == "saved")
    #expect(fresh.diarizer?.receivedTracks.map(\.lastPathComponent) == ["remota.caf"])
    #expect(!FileManager.default.fileExists(atPath: fresh.voicesURL.path))
    await crashed.stop()
  }

  @Test("se o resto não sai, a faixa inteira é separada")
  func failingRemainderFallsBackToTheWholeTrack() async throws {
    let (bench, crashed) = try await crashedRecording()
    defer { bench.cleanUp() }
    let fresh = try Bench.reopening(bench)
    defer { fresh.cleanUp() }

    let session = await recover(fresh, windows: BeepWindowDiarizer(.fails(from: 1)))

    #expect(session.state.kind == "saved")
    #expect(fresh.diarizer?.receivedTracks.map(\.lastPathComponent) == ["remota.caf"])
    #expect(try fresh.voiceTurns() == wholeTrack)
    await crashed.stop()
  }

  @Test("uma queda depois de parar, com todas as janelas prontas, não separa nada de novo")
  func recoversAFinishedSeparation() async throws {
    let bench = try bench()
    defer { bench.cleanUp() }
    bench.fileTranscriber = nil
    bench.transcriber = ScriptedTranscriber([.failure(.failed("roteiro"))])
    let session = await record(bench)
    #expect(session.state.kind == "failed")
    await waitUntil(timeout: patience) { bench.savedVoices()?.isComplete == true }
    let fresh = try Bench.reopening(bench)
    defer { fresh.cleanUp() }
    let windows = BeepWindowDiarizer()

    let reopened = await recover(fresh, windows: windows)

    #expect(reopened.state.kind == "saved")
    #expect(windows.requests.isEmpty)
    #expect(fresh.diarizer?.receivedTracks.isEmpty == true)
    expectVoices(try fresh.voiceTurns())
  }
}

@Suite("Vozes salvas: o que a recuperação aceita")
struct PartialVoicesTests {
  private let shape = shortLimits().windows

  /// As três janelas de uma gravação de 31 s, como o separador ao vivo as salva.
  private var saved: PartialVoices {
    PartialVoices(
      shape: shape, isComplete: false,
      windows: [0.0, 9, 18].map { start in
        DiarizedWindow(
          start: start, end: start + 12,
          turns: [VoiceTurn(group: "S1", start: start + 1, end: start + 2)],
          voices: [LocalVoice(group: "S1", embedding: [1, 0])])
      })
  }

  private func reading(_ data: Data?, duration: TimeInterval = 31) throws -> PartialVoices? {
    let folder = FileManager.default.temporaryDirectory.appending(
      path: "timbro-vozes-\(UUID().uuidString)", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    try data?.write(to: folder.appending(path: PartialVoices.fileName))
    return PartialVoices.read(in: folder, shape: shape, duration: duration)
  }

  private func reading(_ voices: PartialVoices, duration: TimeInterval = 31) throws
    -> PartialVoices?
  {
    try reading(JSONEncoder().encode(voices), duration: duration)
  }

  @Test("valem as janelas na grade e dentro do áudio, e a faixa completa que chega ao fim")
  func acceptsSoundWindows() throws {
    #expect(try reading(saved) == saved)
    var complete = saved
    complete.isComplete = true
    complete.windows.append(DiarizedWindow(start: 26, end: 31, turns: [], voices: []))
    #expect(try reading(complete) == complete)
  }

  @Test(
    "o resto é ignorado",
    arguments: [
      "sem arquivo", "corrompido", "outro formato", "esquema novo", "sem janelas",
      "janela além do áudio", "janela fora do passo", "turno fora da janela",
      "completa sem chegar ao fim",
    ])
  func rejectsTheRest(problem: String) throws {
    var voices = saved
    var duration = 31.0
    switch problem {
    case "sem arquivo": return #expect(try reading(nil as Data?) == nil)
    case "corrompido": return #expect(try reading(Data("{lixo".utf8)) == nil)
    case "outro formato": voices.shape.length = 120
    case "esquema novo": voices.schema = 99
    case "sem janelas": voices.windows = []
    case "janela além do áudio": duration = 25
    case "janela fora do passo": voices.windows.remove(at: 1)
    case "turno fora da janela": voices.windows[0].turns[0].end = 20
    default:
      voices.isComplete = true
      duration = 45
    }
    #expect(try reading(voices, duration: duration) == nil)
  }
}
