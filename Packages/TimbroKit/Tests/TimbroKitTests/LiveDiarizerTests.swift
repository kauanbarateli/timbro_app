import AVFoundation
import Foundation
import Synchronization
import Testing

@testable import TimbroKit

/// Uma faixa em que o valor das amostras diz o segundo: o segundo 0 vale 0,01, o 1 vale 0,02…
private func stairs(from: Int, to: Int) -> [Float] {
  (from..<to).map { Float($0 / 16_000 + 1) / 100 }
}

/// Anota onde cada pedaço pedido começa e quanto dura, em segundos.
private final class StairsDiarizer: WindowDiarizer {
  struct Request: Equatable {
    var from: Int
    var seconds: Double
  }
  private let log = Mutex<[Request]>([])
  var requests: [Request] { log.withLock { $0 } }

  func diarize(window samples: [Float]) async throws -> WindowVoices {
    let request = Request(
      from: Int(((samples.first ?? 0) * 100).rounded()) - 1,
      seconds: Double(samples.count) / 16_000)
    log.withLock { $0.append(request) }
    return WindowVoices(turns: [VoiceTurn(group: "S1", start: 1, end: 2)])
  }
}

/// Entrega a faixa aos pedaços de 100 ms, como o gravador.
private func feed(_ diarizer: LiveDiarizer, seconds: Double) {
  let total = Int(seconds * 16_000)
  for first in stride(from: 0, to: total, by: 1_600) {
    let samples = stairs(from: first, to: min(total, first + 1_600))
    diarizer.receive(TrackAudio(frame: Int64(first), content: .samples(samples)))
  }
}

private func requests(
  of windows: [DiarizedWindow]
) -> [ClosedRange<Double>] {
  windows.map { $0.start...$0.end }
}

@Suite("Vozes em janelas: o separador durante a gravação")
struct LiveDiarizerTests {
  private let limits = quickDiarizationLimits()

  @Test(
    "a faixa é cortada em janelas que se repetem, e a do fim volta até ter o mínimo",
    arguments: [
      // A do fim começa onde a próxima começaria.
      (48.0, [0.0...20, 15...35, 30...48]),
      // Só 6 s depois da última começar: volta para ouvir 8.
      (51.0, [0.0...20, 15...35, 30...50, 43...51]),
      // Exatamente no fim de uma janela: não há mais o que ouvir.
      (50.0, [0.0...20, 15...35, 30...50]),
      // Curta demais para uma janela: a faixa inteira.
      (6.0, [0.0...6]),
    ])
  func slicesTheTrack(seconds: Double, expected: [ClosedRange<Double>]) async throws {
    let engine = StairsDiarizer()
    let diarizer = await LiveDiarizer(engine: engine, limits: limits)

    feed(diarizer, seconds: seconds)
    guard case .complete(let windows) = await diarizer.finish() else {
      Issue.record("o separador não terminou")
      return
    }

    #expect(requests(of: windows) == expected)
    #expect(engine.requests.map(\.from) == expected.map { Int($0.lowerBound) })
    #expect(engine.requests.map(\.seconds) == expected.map { $0.upperBound - $0.lowerBound })
    // Os turnos saem no tempo da faixa.
    #expect(windows.map { $0.turns[0].start } == expected.map { $0.lowerBound + 1 })
  }

  @Test("um silêncio longo ocupa o lugar dele na faixa")
  func silenceKeepsItsPlace() async throws {
    let engine = StairsDiarizer()
    let diarizer = await LiveDiarizer(engine: engine, limits: limits)

    diarizer.receive(TrackAudio(frame: 0, content: .silence(frames: 17 * 16_000)))
    diarizer.receive(
      TrackAudio(frame: 17 * 16_000, content: .samples(stairs(from: 17 * 16_000, to: 24 * 16_000))))
    guard case .complete(let windows) = await diarizer.finish() else {
      Issue.record("o separador não terminou")
      return
    }

    #expect(requests(of: windows) == [0.0...20, 15...24])
    // O primeiro pedaço começa no silêncio.
    #expect(engine.requests.first?.from == -1)
  }

  @Test("as janelas prontas aparecem durante a gravação")
  @MainActor
  func progressGrowsWhileRecording() async throws {
    let diarizer = await LiveDiarizer(engine: StairsDiarizer(), limits: limits)
    feed(diarizer, seconds: 36)

    var count = 0
    let deadline = ContinuousClock.now + .seconds(10)
    while count < 2, ContinuousClock.now < deadline {
      count = await diarizer.progress()?.count ?? 0
      try await Task.sleep(for: .milliseconds(5))
    }

    #expect(count == 2)
    await diarizer.cancel()
  }

  @Test("se uma janela falha, o resultado não serve")
  func aFailingWindowFails() async {
    let diarizer = await LiveDiarizer(engine: BeepWindowDiarizer(.fails(from: 2)), limits: limits)

    feed(diarizer, seconds: 40)

    #expect(await diarizer.finish() == .failed)
    #expect(await diarizer.progress() == nil)
  }

  @Test("se a fila perde um trecho, o resultado não serve, e quem para não espera o separador")
  func aLossInTheQueueLags() async {
    let diarizer = await LiveDiarizer(
      engine: BeepWindowDiarizer(.hangs(from: 1)), limits: quickDiarizationLimits(queueBlocks: 4))

    feed(diarizer, seconds: 60)

    #expect(await diarizer.finish() == .lagged)
    #expect(await diarizer.progress() == nil)
  }

  @Test("uma janela que não termina ao parar não prende quem espera")
  func aHungWindowTimesOut() async {
    let diarizer = await LiveDiarizer(
      engine: BeepWindowDiarizer(.hangs(from: 1)),
      limits: quickDiarizationLimits(finishTimeout: .milliseconds(100)))
    feed(diarizer, seconds: 6)

    #expect(await diarizer.finish() == .timedOut)
  }

  @Test("do arquivo, só o que falta depois das janelas salvas é lido e separado")
  func completesFromTheFile() async throws {
    let url = FileManager.default.temporaryDirectory.appending(
      path: "timbro-degraus-\(UUID().uuidString).caf")
    defer { try? FileManager.default.removeItem(at: url) }
    do {
      let writer = try TrackWriter(url: url)
      defer { writer.finish() }
      let samples = stairs(from: 0, to: 52 * 16_000)
      let buffer = try #require(
        AVAudioPCMBuffer(
          pcmFormat: TrackFormat.processing, frameCapacity: AVAudioFrameCount(samples.count)))
      samples.withUnsafeBufferPointer {
        buffer.floatChannelData![0].update(from: $0.baseAddress!, count: samples.count)
      }
      buffer.frameLength = AVAudioFrameCount(samples.count)
      try writer.append(buffer)
    }
    let saved = [
      DiarizedWindow(start: 0, end: 20, turns: [], voices: []),
      DiarizedWindow(start: 15, end: 35, turns: [], voices: []),
    ]

    let engine = StairsDiarizer()
    let windows = try await LiveDiarizer.complete(
      saved, track: url, windows: limits.windows, engine: engine)

    #expect(requests(of: windows) == [0.0...20, 15...35, 30...50, 44...52])
    #expect(engine.requests == [.init(from: 30, seconds: 20), .init(from: 44, seconds: 8)])
  }
}
