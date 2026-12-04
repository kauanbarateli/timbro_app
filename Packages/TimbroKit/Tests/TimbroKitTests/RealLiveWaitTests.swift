import AVFoundation
import Foundation
import Synchronization
import Testing

@testable import TimbroKit

/// Teste **opcional**, com os motores de verdade: a espera depois de parar uma gravação longa, com a
/// transcrição ao vivo, separando as vozes só ao parar (antes) ou durante a gravação (ticket 33). O
/// `make test` não o roda. Rode em Release:
///
///     TIMBRO_WAIT_MIC=<faixa.caf> TIMBRO_WAIT_REMOTE=<faixa.caf com .verdade.json ao lado> \
///     TIMBRO_WAIT_MODELS=<pasta que contém speaker-diarization/> \
///     swift test -c release -Xswiftc -enable-testing --package-path Packages/TimbroKit \
///       --filter RealLiveWait
///
/// A reunião é entregue 40 vezes mais rápido que o tempo real, pela `Session` de verdade
/// (`TIMBRO_WAIT_SPEED` troca), em duas faixas. `TIMBRO_WAIT_ROUNDS` repete o par (padrão 2). Nunca
/// usa rede, microfone nem toca som.
private enum LiveWait {
  static let environment = ProcessInfo.processInfo.environment
  static func url(_ key: String) -> URL? { environment[key].map { URL(filePath: $0) } }
  static var microphone: URL? { url("TIMBRO_WAIT_MIC") }
  static var remote: URL? { url("TIMBRO_WAIT_REMOTE") }
  static var models: URL? { url("TIMBRO_WAIT_MODELS") }
  static var speed: Double { Double(environment["TIMBRO_WAIT_SPEED"] ?? "") ?? 40 }
  static var rounds: Int { Int(environment["TIMBRO_WAIT_ROUNDS"] ?? "") ?? 2 }
  static var isConfigured: Bool { microphone != nil && remote != nil && models != nil }

  static func samples(of url: URL) throws -> [Float] {
    let file = try AVAudioFile(forReading: url, commonFormat: .pcmFormatFloat32, interleaved: false)
    let buffer = AVAudioPCMBuffer(
      pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length))!
    try file.read(into: buffer)
    return Array(
      UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength)))
  }
}

/// Entrega o áudio sintético conforme o relógio manual anda, em pedaços de 100 ms.
private final class PacedSource: AudioSource {
  private let samples: [Float]
  private let running = Mutex(false)

  init(_ samples: [Float]) { self.samples = samples }

  func start(sink: any AudioSink, clock: any SessionClock) async throws {
    running.withLock { $0 = true }
    let origin = clock.hostTime()
    (clock as? ManualClock)?.onAdvance { [self] from, to in
      guard running.withLock({ $0 }) else { return }
      var index = Int(((from - origin) * 16_000).rounded())
      let end = min(samples.count, Int(((to - origin) * 16_000).rounded()))
      while index < end {
        let count = min(1_600, end - index)
        sink.deliver(
          AudioChunk(
            hostTime: origin + Double(index) / 16_000, sampleRate: 16_000,
            samples: Array(samples[index..<index + count])))
        index += count
      }
    }
  }

  func stop() async { running.withLock { $0 = false } }
}

private struct Wait {
  var total: Double
  var steps: [String: Double]
  var voices: VoiceScore

  var description: String {
    let parts = steps.filter { $0.key != "saved" && $0.value >= 0.05 }.sorted {
      $0.value > $1.value
    }
    .map { String(format: "%@ %.2f s", $0.key, $0.value) }
    return String(
      format: "%.2f s do parar ao documento (%@); vozes: %d grupos, %.2f%% no grupo certo", total,
      parts.joined(separator: ", "), voices.groups, voices.correct * 100)
  }
}

private func seconds(_ duration: Duration) -> Double {
  Double(duration.components.seconds) + Double(duration.components.attoseconds) / 1e18
}

@Suite(
  "Espera depois de parar, com vozes durante a gravação (opcional)",
  .enabled(if: LiveWait.isConfigured, "defina TIMBRO_WAIT_MIC, _REMOTE e _MODELS"), .serialized)
struct RealLiveWaitTests {
  @MainActor
  private func record(
    microphone: [Float], remote: [Float], truth: [TruthTurn], voicesLive: Bool
  ) async throws -> Wait {
    let root = FileManager.default.temporaryDirectory.appending(
      path: "timbro-espera-\(UUID().uuidString)", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(
      at: root.appending(path: "Documentos"), withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let mine = PacedSource(microphone)
    let meeting = PacedSource(remote)
    let clock = ManualClock()
    let diarizer = FluidAudioDiarizer(
      models: DiarizationModels(directory: try #require(LiveWait.models)))
    // A entrega é muito mais rápida que o tempo real: as filas precisam caber um engasgo.
    var limits = LiveTranscriptionLimits()
    limits.queueBlocks = 1_000_000
    var voiceLimits = LiveDiarizationLimits()
    voiceLimits.queueBlocks = 1_000_000
    let session = Session(
      configuration: SessionConfiguration(
        clock: clock, permissions: FakePermissions(status: .granted),
        makeMicrophone: { _ in mine }, makeMeetingAudio: { _, _ in meeting },
        stallCheck: StallCheck(pollInterval: .seconds(3_600)),
        diskCheck: DiskCheck(freeBytes: { 50_000_000_000 }),
        transcriber: AppleSpeechTranscriber(), liveTranscriber: AppleSpeechTranscriber(),
        transcribesLive: { true }, liveLimits: limits, diarizer: diarizer,
        windowDiarizer: voicesLive ? diarizer : nil, diarizationLimits: voiceLimits,
        storageRoot: root.appending(path: "Sessoes"),
        destination: { root.appending(path: "Documentos/Reuniões") }, timeZone: sessionTimeZone,
        keepAudio: true, makeID: { fixedID }))
    await session.start(sourceApp: firefox)
    let length = Int(Double(max(microphone.count, remote.count)) / 16_000)
    let pause = Duration.milliseconds(Int(1_000 / LiveWait.speed))
    for _ in 0..<length {
      clock.advance(1)
      try await Task.sleep(for: pause)
    }
    // Deixa os motores alcançarem o que já receberam, como numa reunião em tempo real.
    try await Task.sleep(for: .seconds(5))
    var steps: [(name: String, at: ContinuousClock.Instant)] = []
    session.onStateChange = { state in
      let name = if case .processing(let step, _) = state { "\(step)" } else { state.kind }
      if steps.last?.name != name { steps.append((name, ContinuousClock.now)) }
    }
    let began = ContinuousClock.now
    await session.stop()
    let ended = ContinuousClock.now
    #expect(session.state.kind == "saved")
    var spent: [String: Double] = [:]
    for (index, step) in steps.enumerated() {
      let next = index + 1 < steps.count ? steps[index + 1].at : ended
      spent[step.name, default: 0] += seconds(step.at.duration(to: next))
    }
    let folder = root.appending(path: "Sessoes/\(fixedID.uuidString.lowercased())")
    let turns = try JSONDecoder().decode(
      [VoiceTurn].self, from: Data(contentsOf: folder.appending(path: "turnos-de-voz.json")))
    return Wait(
      total: seconds(began.duration(to: ended)), steps: spent,
      voices: VoiceScore(truth: truth, turns: turns))
  }

  @Test("com as vozes separadas na gravação, parar leva poucos segundos", .timeLimit(.minutes(30)))
  func waitAfterStopping() async throws {
    let microphone = try LiveWait.samples(of: try #require(LiveWait.microphone))
    let remoteURL = try #require(LiveWait.remote)
    let remote = try LiveWait.samples(of: remoteURL)
    let truth = try JSONDecoder().decode(
      [TruthTurn].self,
      from: Data(
        contentsOf: remoteURL.deletingPathExtension().appendingPathExtension("verdade.json")))
    // O microfone fica do tamanho da reunião.
    let mine = Array(microphone.prefix(remote.count))
    print(
      "ESPERA \(remoteURL.lastPathComponent): \(remote.count / 16_000) s em duas faixas, \(LiveWait.speed)x o tempo real"
    )
    for round in 1...LiveWait.rounds {
      let before = try await record(
        microphone: mine, remote: remote, truth: truth, voicesLive: false)
      print("ESPERA rodada \(round) | vozes só ao parar: \(before.description)")
      let after = try await record(microphone: mine, remote: remote, truth: truth, voicesLive: true)
      print("ESPERA rodada \(round) | vozes na gravação: \(after.description)")
      #expect(after.total < before.total)
      #expect(after.voices.groups == before.voices.groups)
      #expect(after.voices.correct >= before.voices.correct - 0.02)
    }
  }
}
