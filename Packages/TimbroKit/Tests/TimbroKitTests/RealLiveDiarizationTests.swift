import Foundation
import Testing

@testable import TimbroKit

/// Teste **opcional**, com o modelo real: a separação em janelas contra a da faixa inteira (ticket
/// 33), pela régua do ticket 09. O `make test` não o roda. Rode em Release:
///
///     TIMBRO_LIVEDIAR_MODELS=<pasta que contém speaker-diarization/> \
///     TIMBRO_LIVEDIAR_AUDIO=<faixa.caf>[:<outra.caf>] \
///     swift test -c release -Xswiftc -enable-testing --package-path Packages/TimbroKit \
///       --filter RealLiveDiarization
///
/// A verdade de cada faixa é `<faixa>.verdade.json` ao lado dela (`3vozes-ruido` usa a de
/// `3vozes`). `TIMBRO_LIVEDIAR_WINDOWS` troca as janelas medidas, como
/// `180/30/90,120/20/60` (tamanho/repetição/última); sem ela, só as do app.
/// `TIMBRO_LIVEDIAR_SWEEP=1` varre também as regras de ligação, e `TIMBRO_LIVEDIAR_CACHE=<pasta>`
/// guarda o que o modelo achou, para varrer de novo sem rodá-lo. Nunca usa rede.
private enum Calibration {
  static let environment = ProcessInfo.processInfo.environment
  static var models: URL? {
    environment["TIMBRO_LIVEDIAR_MODELS"].map { URL(filePath: $0, directoryHint: .isDirectory) }
  }
  static var audios: [URL] {
    (environment["TIMBRO_LIVEDIAR_AUDIO"] ?? "").split(separator: ":").map {
      URL(filePath: String($0))
    }
  }
  static var cache: URL? {
    environment["TIMBRO_LIVEDIAR_CACHE"].map { URL(filePath: $0, directoryHint: .isDirectory) }
  }
  static var windows: [DiarizationWindows] {
    guard let list = environment["TIMBRO_LIVEDIAR_WINDOWS"] else { return [DiarizationWindows()] }
    return list.split(separator: ",").compactMap { item in
      let values = item.split(separator: "/").compactMap { Double($0) }
      guard values.count == 3 else { return nil }
      return DiarizationWindows(length: values[0], overlap: values[1], minimumLast: values[2])
    }
  }
  static var isConfigured: Bool { models != nil && !audios.isEmpty }

  static func truth(of audio: URL) throws -> [TruthTurn] {
    let name = audio.deletingPathExtension().lastPathComponent
      .replacingOccurrences(of: "-ruido", with: "")
    let url = audio.deletingLastPathComponent().appending(path: "\(name).verdade.json")
    return try JSONDecoder().decode([TruthTurn].self, from: Data(contentsOf: url))
  }

  /// O que está guardado com este nome, ou o que `make` produz (e fica guardado).
  static func cached<Value: Codable>(_ name: String, _ make: () async throws -> Value) async throws
    -> Value
  {
    guard let cache else { return try await make() }
    let url = cache.appending(path: "\(name).json")
    if let data = try? Data(contentsOf: url) {
      return try JSONDecoder().decode(Value.self, from: data)
    }
    let value = try await make()
    try FileManager.default.createDirectory(at: cache, withIntermediateDirectories: true)
    try JSONEncoder().encode(value).write(to: url)
    return value
  }
}

private struct Timed<Value: Codable>: Codable {
  var seconds: Double
  var value: Value
}

private func timed<Value: Codable>(_ work: () async throws -> Value) async rethrows -> Timed<Value>
{
  let clock = ContinuousClock()
  let start = clock.now
  let value = try await work()
  let elapsed = clock.now - start
  return Timed(
    seconds: Double(elapsed.components.seconds) + Double(elapsed.components.attoseconds) / 1e18,
    value: value)
}

private func line(_ score: VoiceScore) -> String {
  String(
    format: "%d grupos (%d com 1 s) para %d pessoas, %.2f%% no grupo certo", score.groups,
    score.groupsOverOneSecond, score.people, score.correct * 100)
}

@Suite(
  "Separação em janelas contra a faixa inteira (opcional)",
  .enabled(
    if: Calibration.isConfigured, "defina TIMBRO_LIVEDIAR_MODELS e TIMBRO_LIVEDIAR_AUDIO"),
  .serialized)
struct RealLiveDiarizationTests {
  @Test("em janelas, o mesmo número de grupos e no máximo 2 pontos a menos")
  func windowsAgainstTheWholeTrack() async throws {
    let directory = try #require(Calibration.models)
    let models = DiarizationModels(directory: directory)
    try #require(models.isInstalled)
    let engine = FluidAudioDiarizer(models: models)
    let sweep = Calibration.environment["TIMBRO_LIVEDIAR_SWEEP"] == "1"

    for audio in Calibration.audios {
      let name = audio.deletingPathExtension().lastPathComponent
      let truth = try Calibration.truth(of: audio)
      let whole = try await Calibration.cached("\(name)-inteira") {
        try await timed { try await engine.diarize(track: audio) }
      }
      let reference = VoiceScore(truth: truth, turns: whole.value)
      print("JANELAS \(name) | faixa inteira: \(line(reference)) em \(whole.seconds) s")

      for windows in Calibration.windows {
        let shape = "\(Int(windows.length))/\(Int(windows.overlap))/\(Int(windows.minimumLast))"
        let key = "\(name)-\(shape.replacingOccurrences(of: "/", with: "-"))"
        let found = try await Calibration.cached(key) {
          try await timed {
            try await LiveDiarizer.complete([], track: audio, windows: windows, engine: engine)
          }
        }
        let score = VoiceScore(truth: truth, turns: VoiceLinker.turns(from: found.value))
        print(
          "JANELAS \(name) | \(shape): \(found.value.count) janelas em \(found.seconds) s | "
            + line(score))
        if sweep {
          for threshold in [0.5, 0.6, 0.65, 0.7, 0.75, 0.8, 0.85, 0.9, 1.0] {
            for minimum in [0.0, 4, 8, 15] {
              for same in [0.0, 0.5, threshold] {
                var rules = VoiceLinker.Rules()
                rules.threshold = threshold
                rules.minimumSpeech = minimum
                rules.sameWindowThreshold = same
                let swept = VoiceScore(
                  truth: truth, turns: VoiceLinker.turns(from: found.value, rules: rules))
                print(
                  "VARRE \(name) \(shape) limiar=\(threshold) minimo=\(minimum) mesma=\(same) "
                    + "grupos=\(swept.groups) pessoas=\(swept.people) "
                    + String(format: "certo=%.2f", swept.correct * 100))
              }
            }
          }
        } else {
          #expect(score.groups == reference.groups)
          #expect(score.correct >= reference.correct - 0.02)
        }
      }
    }
  }
}
