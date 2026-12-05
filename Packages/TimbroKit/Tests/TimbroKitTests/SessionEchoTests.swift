import Foundation
import Synchronization
import Testing

@testable import TimbroKit

/// Cancelador de mentira: copia o microfone sem mudar nada e anota o pedido.
final class CopyingCanceller: EchoCancelling {
  struct Request: Equatable {
    var microphone: String
    var reference: String
    var referenceStart: TimeInterval
  }
  private let entries = Mutex<[Request]>([])
  let fails: Bool
  init(fails: Bool = false) { self.fails = fails }
  var requests: [Request] { entries.withLock { $0 } }

  func cancel(
    microphone: URL, reference: URL, referenceStart: TimeInterval, to destination: URL
  ) async throws {
    entries.withLock {
      $0.append(
        Request(
          microphone: microphone.lastPathComponent, reference: reference.lastPathComponent,
          referenceStart: referenceStart))
    }
    if fails { throw TrackWriterError.invalidFormat }
    try FileManager.default.copyItem(at: microphone, to: destination)
  }
}

extension AudioPreparation {
  /// Com o cancelador e a porta aberta: os tons do bench não são eco um do outro.
  static func cancelling(with canceller: any EchoCancelling) -> AudioPreparation {
    var preparation = AudioPreparation(echoCanceller: canceller)
    preparation.detectsLeak = { _, _, _ in true }
    return preparation
  }
}

/// A reunião diz uma frase longa dos 10 aos 20 s; o microfone a repete um décimo depois (sem fones),
/// ou diz outra coisa.
private func spoken(_ start: Double, _ end: Double, _ text: String) -> Segment {
  let words = text.split(separator: " ")
  let step = (end - start) / Double(words.count)
  return Segment(
    start: start, end: end, text: text,
    words: words.enumerated().map {
      .init(
        start: start + step * Double($0.offset), end: start + step * Double($0.offset + 1),
        text: "\($0.element) ")
    })
}

private let echoMeetingText =
  "precisamos revisar o cronograma da próxima entrega antes de sexta e fechar o orçamento do trimestre"
private let echoOwnText = "eu prefiro conversar sobre a planilha amanhã cedo com calma"

/// Motor ao vivo de mentira: a faixa que ouve o bipe de 1700 Hz é a da reunião.
final class EchoingLive: StreamingTranscriber {
  let microphone: [Segment]
  let meeting: [Segment]
  init(microphone: [Segment], meeting: [Segment]) {
    self.microphone = microphone
    self.meeting = meeting
  }

  func transcribe(
    live audio: LiveAudio, language: Locale, vocabulary: [String],
    finalized: @escaping FinalizedSpeech
  ) async throws {
    var detector = Beeps.Detector()
    var heard: [Segment] = []
    for await samples in audio { heard += detector.feed(samples).map(\.segment) }
    heard += detector.finish().map(\.segment)
    let isMeeting = heard.contains { $0.text == "bip 1700" }
    await finalized(isMeeting ? meeting : microphone, Double(detector.position) / 16_000)
  }
}

/// O motor falso responde pelo nome do arquivo: o microfone pode ser lido pela cópia sem o eco.
private func heard(microphone: [Segment], remote: [Segment]) -> ScriptedTranscriber {
  ScriptedTranscriber(
    [.segments([])],
    perTrack: [
      "microfone.caf": .segments(microphone), "microfone-preparada.caf": .segments(microphone),
      "remota.caf": .segments(remote),
    ])
}

@MainActor
@Suite("Sessão: o eco sai da cópia do microfone")
struct SessionEchoTests {
  @Test("com as duas faixas, o motor lê o microfone sem eco, com a reunião de referência")
  func cancels() async throws {
    let bench = try Bench(
      transcriber: heard(
        microphone: [spoken(10.1, 20.1, echoMeetingText), spoken(25, 30, echoOwnText)],
        remote: [spoken(10, 20, echoMeetingText)]))
    defer { bench.cleanUp() }
    bench.keepAudio = true
    bench.source = ScriptedSource(pieces: [.tone(from: 0, to: .infinity, amplitude: 0.1)])
    bench.remote = ScriptedSource(pieces: [.tone(from: 0, to: .infinity, amplitude: 0.1)])
    let canceller = CopyingCanceller()
    bench.preparation = .cancelling(with: canceller)
    let session = bench.makeSession()

    await session.start(sourceApp: firefox)
    bench.clock.advance(40)
    await session.stop()

    #expect(session.state.kind == "saved")
    #expect(
      canceller.requests == [
        .init(microphone: "microfone.caf", reference: "remota.caf", referenceStart: 0)
      ])
    #expect(
      bench.transcriber.receivedTracks.map(\.lastPathComponent)
        == ["microfone-preparada.caf", "remota.caf"])
    let files = try FileManager.default.contentsOfDirectory(atPath: bench.sessionFolder.path)
    #expect(files.filter { $0.contains("preparada") || $0.contains("-eco") } == [])
    // A regra pelo texto tira do documento o eco que o cancelador de mentira deixou.
    let document = try savedDocument(in: bench)
    #expect(document.utterances.map(\.text) == [echoMeetingText, echoOwnText])
  }

  @Test("transcrever de novo também cancela o eco e aplica a regra")
  func retranscription() async throws {
    let bench = try Bench(
      transcriber: heard(
        microphone: [spoken(10.1, 20.1, echoMeetingText), spoken(25, 30, echoOwnText)],
        remote: [spoken(10, 20, echoMeetingText)]))
    defer { bench.cleanUp() }
    bench.keepAudio = true
    bench.source = ScriptedSource(pieces: [.tone(from: 0, to: .infinity, amplitude: 0.1)])
    bench.remote = ScriptedSource(pieces: [.tone(from: 0, to: .infinity, amplitude: 0.1)])
    let canceller = CopyingCanceller()
    bench.preparation = .cancelling(with: canceller)
    let session = bench.makeSession()
    await session.start(sourceApp: firefox)
    bench.clock.advance(40)
    await session.stop()

    await session.retranscribe(with: .apple)

    #expect(canceller.requests.count == 2)
    #expect(
      bench.transcriber.receivedTracks.map(\.lastPathComponent).suffix(2)
        == ["microfone-preparada.caf", "remota.caf"])
    let document = try savedDocument(in: bench)
    #expect(document.utterances.map(\.text) == [echoMeetingText, echoOwnText])
  }

  @Test("com a reunião muda não há o que cancelar, e o motor lê a faixa gravada")
  func silentMeeting() async throws {
    let bench = try Bench(
      transcriber: ScriptedTranscriber(microphone: [spoken(10, 20, echoOwnText)], remote: []))
    defer { bench.cleanUp() }
    bench.source = ScriptedSource(pieces: [.tone(from: 0, to: .infinity, amplitude: 0.1)])
    bench.remote = ScriptedSource(pieces: [.tone(from: 0, to: .infinity, amplitude: 0)])
    let canceller = CopyingCanceller()
    bench.preparation = .cancelling(with: canceller)
    let session = bench.makeSession()
    await session.start(sourceApp: firefox)
    bench.clock.advance(40)
    await session.stop()

    #expect(session.state.kind == "saved")
    #expect(canceller.requests == [])
    #expect(
      bench.transcriber.receivedTracks.map(\.lastPathComponent) == ["microfone.caf", "remota.caf"])
  }

  @Test("só com o microfone não há referência, e o motor lê a faixa gravada")
  func microphoneOnly() async throws {
    let bench = try Bench(transcriber: ScriptedTranscriber(segments: [spoken(10, 20, echoOwnText)]))
    defer { bench.cleanUp() }
    bench.source = ScriptedSource(pieces: [.tone(from: 0, to: .infinity, amplitude: 0.1)])
    let canceller = CopyingCanceller()
    bench.preparation = .cancelling(with: canceller)
    let session = bench.makeSession()
    await session.start(sourceApp: nil)
    bench.clock.advance(40)
    await session.stop()

    #expect(canceller.requests == [])
    #expect(bench.transcriber.receivedTracks.map(\.lastPathComponent) == ["microfone.caf"])
  }

  @Test("se o cancelamento falha, o motor lê a faixa gravada e a regra pelo texto age")
  func failing() async throws {
    let bench = try Bench(
      transcriber: heard(
        microphone: [spoken(10.1, 20.1, echoMeetingText)], remote: [spoken(10, 20, echoMeetingText)]
      ))
    defer { bench.cleanUp() }
    bench.keepAudio = true
    bench.source = ScriptedSource(pieces: [.tone(from: 0, to: .infinity, amplitude: 0.1)])
    bench.remote = ScriptedSource(pieces: [.tone(from: 0, to: .infinity, amplitude: 0.1)])
    bench.preparation = .cancelling(with: CopyingCanceller(fails: true))
    let session = bench.makeSession()
    await session.start(sourceApp: firefox)
    bench.clock.advance(40)
    await session.stop()

    #expect(session.state.kind == "saved")
    #expect(
      bench.transcriber.receivedTracks.map(\.lastPathComponent) == ["microfone.caf", "remota.caf"])
    #expect(try savedDocument(in: bench).utterances.map(\.text) == [echoMeetingText])
    let files = try FileManager.default.contentsOfDirectory(atPath: bench.sessionFolder.path)
    #expect(files.filter { $0.contains("-eco") } == [])
  }

  private func liveBench(microphone: [Segment]) throws -> Bench {
    let bench = try Bench(transcriber: ScriptedTranscriber(segments: [spoken(25, 30, echoOwnText)]))
    bench.keepAudio = true
    bench.live = EchoingLive(microphone: microphone, meeting: [spoken(10, 20, echoMeetingText)])
    bench.liveLimits = quickLimits()
    bench.source = ScriptedSource(pieces: beepPieces([(5, 300)]))
    bench.remote = ScriptedSource(pieces: beepPieces([(6, 1700)]))
    return bench
  }

  @Test("ao vivo sem fones: o microfone é lido de novo do arquivo, sem o eco")
  func liveWithLeakage() async throws {
    let bench = try liveBench(microphone: [spoken(10.1, 20.1, echoMeetingText)])
    defer { bench.cleanUp() }
    let canceller = CopyingCanceller()
    bench.preparation = .cancelling(with: canceller)
    let session = bench.makeSession()
    await session.start(sourceApp: firefox)
    bench.clock.tick(40)
    await session.stop()

    #expect(session.state.kind == "saved")
    #expect(canceller.requests.map(\.microphone) == ["microfone.caf"])
    #expect(
      bench.transcriber.receivedTracks.map(\.lastPathComponent) == ["microfone-preparada.caf"])
    #expect(try savedDocument(in: bench).utterances.map(\.text) == [echoMeetingText, echoOwnText])
  }

  @Test("ao vivo com fones: nada é lido de novo")
  func liveWithoutLeakage() async throws {
    let bench = try liveBench(microphone: [spoken(25, 30, echoOwnText)])
    defer { bench.cleanUp() }
    let canceller = CopyingCanceller()
    bench.preparation = .cancelling(with: canceller)
    let session = bench.makeSession()
    await session.start(sourceApp: firefox)
    bench.clock.tick(40)
    await session.stop()

    #expect(canceller.requests == [])
    #expect(bench.transcriber.receivedTracks == [])
    #expect(try savedDocument(in: bench).utterances.map(\.text) == [echoMeetingText, echoOwnText])
  }
}
