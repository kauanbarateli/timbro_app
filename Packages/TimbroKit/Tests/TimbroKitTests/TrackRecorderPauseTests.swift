import AVFoundation
import Foundation
import Testing

@testable import TimbroKit

private let origin = 5_000.0

private func tone(seconds: Double, amplitude: Float = 0.5) -> [Float] {
  (0..<Int(16_000 * seconds)).map { frame in
    amplitude * Float(sin(2 * .pi * 440 * Double(frame) / 16_000))
  }
}

private func temporaryFile(_ name: String) -> URL {
  FileManager.default.temporaryDirectory.appending(path: "timbro-\(UUID().uuidString)-\(name)")
}

private func readTrack(_ url: URL) throws -> [Float] {
  let file = try AVAudioFile(forReading: url, commonFormat: .pcmFormatFloat32, interleaved: false)
  let buffer = try #require(
    AVAudioPCMBuffer(
      pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)))
  try file.read(into: buffer)
  return Array(
    UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength)))
}

private func energy(of samples: [Float], from start: Double, to end: Double) -> Float {
  let lo = Int(start * 16_000)
  let hi = min(samples.count, Int(end * 16_000))
  return AudioLevel.rms(of: Array(samples[lo..<hi]))
}

/// Entrega `samples` em pedaços de 10 ms, a partir de `start` segundos desde a origem (tempo de
/// host, sem descontar pausas).
private func deliver(
  _ samples: [Float], to recorder: TrackRecorder, at start: Double, rate: Double = 16_000
) {
  let step = Int(rate / 100)
  var index = 0
  while index < samples.count {
    let slice = Array(samples[index..<min(index + step, samples.count)])
    recorder.deliver(
      AudioChunk(
        hostTime: origin + start + Double(index) / rate, sampleRate: rate, samples: slice))
    index += step
  }
}

@Suite("Gravador de faixa: pausa")
struct TrackRecorderPauseTests {
  @Test("a pausa não grava nada, e a faixa segue na mesma posição, sem lacuna")
  func pauseSkipsTimeAndLeavesNoGap() throws {
    let url = temporaryFile("microfone.caf")
    defer { try? FileManager.default.removeItem(at: url) }
    let recorder = try TrackRecorder(url: url, origin: origin)

    // Tom de 2 s, pausa de 3 s a 10 s da origem... em escala menor: grava 0 a 1 s, pausa de 1 a
    // 4 s, grava de 4 a 5 s. A fonte teimosa segue entregando durante a pausa.
    deliver(tone(seconds: 1), to: recorder, at: 0)
    recorder.pause(atHost: origin + 1)
    deliver(tone(seconds: 3, amplitude: 0.9), to: recorder, at: 1)  // descartado
    recorder.resume(atHost: origin + 4)
    deliver(tone(seconds: 1, amplitude: 0.2), to: recorder, at: 4)
    recorder.close(atHost: origin + 5)
    let report = recorder.finish()

    // 5 s de relógio menos 3 s de pausa: 2 s de arquivo.
    #expect(report.frames == 32_000)
    #expect(report.gaps.isEmpty)
    let samples = try readTrack(url)
    #expect(abs(energy(of: samples, from: 0, to: 1) - 0.354) < 0.02)
    // Logo depois da pausa vem o que se gravou depois dela, e não o que passou durante.
    #expect(abs(energy(of: samples, from: 1.05, to: 2) - 0.141) < 0.02)
  }

  @Test("um pedaço que atravessa o começo e o fim da pausa fica só com as partes de fora")
  func chunksAcrossThePauseBoundariesAreClipped() throws {
    let url = temporaryFile("microfone.caf")
    defer { try? FileManager.default.removeItem(at: url) }
    let recorder = try TrackRecorder(url: url, origin: origin)

    // Pedaços de 1 s: o primeiro atravessa o início da pausa (0,5 s), o terceiro o fim (2,5 s).
    recorder.pause(atHost: origin + 0.5)
    recorder.resume(atHost: origin + 2.5)
    recorder.deliver(
      AudioChunk(hostTime: origin, sampleRate: 16_000, samples: tone(seconds: 1)))
    recorder.deliver(
      AudioChunk(hostTime: origin + 1, sampleRate: 16_000, samples: tone(seconds: 1)))
    recorder.deliver(
      AudioChunk(hostTime: origin + 2, sampleRate: 16_000, samples: tone(seconds: 1)))
    recorder.close(atHost: origin + 3)
    let report = recorder.finish()

    // 3 s de relógio menos 2 s de pausa: 1 s de arquivo (0,5 s antes e 0,5 s depois).
    #expect(report.frames == 16_000)
    #expect(report.gaps.isEmpty)
  }

  @Test("encerrar durante a pausa completa a faixa até o ponto em que a pausa começou")
  func closingWhilePausedEndsWhereThePauseStarted() throws {
    let url = temporaryFile("microfone.caf")
    defer { try? FileManager.default.removeItem(at: url) }
    let recorder = try TrackRecorder(url: url, origin: origin)

    deliver(tone(seconds: 2), to: recorder, at: 0)
    recorder.pause(atHost: origin + 2)
    recorder.close(atHost: origin + 60)
    let report = recorder.finish()

    #expect(report.frames == 32_000)
    #expect(report.gaps.isEmpty)
  }

  @Test("duas pausas seguidas de gravação continuam somando só o que foi gravado")
  func severalPausesAccumulate() throws {
    let url = temporaryFile("microfone.caf")
    defer { try? FileManager.default.removeItem(at: url) }
    let recorder = try TrackRecorder(url: url, origin: origin)

    deliver(tone(seconds: 1), to: recorder, at: 0)
    recorder.pause(atHost: origin + 1)
    recorder.resume(atHost: origin + 11)
    deliver(tone(seconds: 1), to: recorder, at: 11)
    recorder.pause(atHost: origin + 12)
    recorder.resume(atHost: origin + 42)
    deliver(tone(seconds: 1), to: recorder, at: 42)
    recorder.close(atHost: origin + 43)
    let report = recorder.finish()

    #expect(report.frames == 3 * 16_000)
    #expect(report.gaps.isEmpty)
  }

  @Test("a queda no meio de uma gravação com pausa continua sendo lacuna, na posição certa")
  func gapAfterAPauseIsPositionedOnTheRecordingTimeline() throws {
    let url = temporaryFile("microfone.caf")
    defer { try? FileManager.default.removeItem(at: url) }
    let recorder = try TrackRecorder(url: url, origin: origin)

    deliver(tone(seconds: 1), to: recorder, at: 0)
    recorder.pause(atHost: origin + 1)
    recorder.resume(atHost: origin + 21)
    // 1 s de áudio, uma queda de 2 s e mais 1 s.
    deliver(tone(seconds: 1), to: recorder, at: 21)
    deliver(tone(seconds: 1), to: recorder, at: 24)
    recorder.close(atHost: origin + 25)
    let report = recorder.finish()

    // 1 s, mais 1 s depois da pausa, mais 2 s de silêncio da queda, mais 1 s.
    #expect(report.frames == 5 * 16_000)
    // A queda cai aos 2 s do arquivo: 1 s antes da pausa mais 1 s depois dela.
    #expect(report.gaps == [TrackGap(kind: .interruption, start: 2, duration: 2)])
  }

  @Test("o fim do último pedaço entregue fica disponível, para a vigília de quedas")
  func lastDeliveryEnd() throws {
    let url = temporaryFile("microfone.caf")
    defer { try? FileManager.default.removeItem(at: url) }
    let recorder = try TrackRecorder(url: url, origin: origin)

    #expect(recorder.lastDeliveryEnd == nil)
    deliver(tone(seconds: 0.5), to: recorder, at: 0)
    #expect(abs((recorder.lastDeliveryEnd ?? 0) - (origin + 0.5)) < 0.001)
    recorder.close(atHost: origin + 1)
    _ = recorder.finish()
  }
}

@Suite("Limitador de amplitude")
struct LevelThrottleTests {
  @Test("publica no máximo 30 vezes por segundo, ainda que cheguem 100 pedaços por segundo")
  func capsThePublishRate() {
    var throttle = LevelThrottle(maxRate: 30)
    var published = 0
    for index in 0..<200 {  // 2 s de pedaços de 10 ms
      if throttle.add(level: 0.4, at: Double(index) * 0.01) != nil { published += 1 }
    }
    #expect(published <= 60)
    #expect(published >= 45)  // não publica de menos
  }

  @Test("o primeiro pedaço sai na hora")
  func firstChunkIsImmediate() {
    var throttle = LevelThrottle()
    #expect(throttle.add(level: 0.25, at: 100) == 0.25)
  }

  @Test("o que chegou dentro do intervalo entra na média do próximo valor")
  func coalescesWhatWasSkipped() throws {
    var throttle = LevelThrottle(maxRate: 10)  // um valor a cada 100 ms
    #expect(throttle.add(level: 0, at: 0) == 0)
    #expect(throttle.add(level: 0.6, at: 0.03) == nil)
    #expect(throttle.add(level: 0.8, at: 0.06) == nil)
    let published = throttle.add(level: 1, at: 0.1)
    let value = try #require(published)
    // RMS dos três pedaços: sqrt((0,36 + 0,64 + 1) / 3).
    #expect(abs(value - 0.8165) < 0.001)
  }

  @Test("pedaços de um nível constante publicam esse mesmo nível")
  func constantLevelStaysConstant() {
    var throttle = LevelThrottle()
    var seen: [Float] = []
    for index in 0..<100 {
      if let value = throttle.add(level: 0.354, at: Double(index) * 0.01) { seen.append(value) }
    }
    #expect(seen.allSatisfy { abs($0 - 0.354) < 0.001 })
  }
}

@Suite("Escolha do microfone")
struct MicrophoneSelectionTests {
  private let builtIn = MicrophoneDevice(uid: "built-in", name: "MacBook Pro Microphone")
  private let headset = MicrophoneDevice(uid: "headset", name: "Headset")

  @Test("sem escolha, segue o padrão do sistema e não há o que avisar")
  func followingTheDefault() {
    let selection = MicrophoneSelection(
      chosenUID: nil, available: [builtIn, headset], defaultUID: "headset")
    #expect(selection.activeUID == "headset")
    #expect(selection.fallback == nil)
  }

  @Test("o microfone escolhido, se existe, é o que grava")
  func chosenDevicePresent() {
    let selection = MicrophoneSelection(
      chosenUID: "headset", available: [builtIn, headset], defaultUID: "built-in")
    #expect(selection.activeUID == "headset")
    #expect(selection.fallback == nil)
  }

  @Test("o escolhido sumiu: a captura passa ao padrão, e o aviso diz qual")
  func chosenDeviceMissing() {
    let selection = MicrophoneSelection(
      chosenUID: "headset", available: [builtIn], defaultUID: "built-in")
    #expect(selection.activeUID == "built-in")
    #expect(selection.fallback == builtIn)
  }

  @Test("o escolhido sumiu e nem padrão há: sem microfone")
  func nothingAvailable() {
    let selection = MicrophoneSelection(chosenUID: "headset", available: [], defaultUID: nil)
    #expect(selection.activeUID == nil)
    #expect(selection.fallback == nil)
  }

  @Test("o evento de troca leva o nome do novo microfone, ou o texto genérico")
  func switchEvent() {
    let named = MicrophoneSelection.switchEvent(to: builtIn)
    #expect(named.kind == SourceEvent.microphoneSwitched)
    #expect(named.detail == "MacBook Pro Microphone")
    #expect(MicrophoneSelection.switchEvent(to: nil).detail == "o microfone padrão")
  }
}
