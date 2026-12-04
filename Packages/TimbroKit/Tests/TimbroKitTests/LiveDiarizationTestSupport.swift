import AVFoundation
import Foundation
import Synchronization

@testable import TimbroKit

/// Um separador falso que "ouve" bipes: cada bipe vira um turno, e cada frequência é uma pessoa,
/// com a impressão no eixo dela. Anota quanto durou cada pedaço que recebeu.
final class BeepWindowDiarizer: WindowDiarizer {
  enum Behaviour: Sendable {
    case follows
    /// Falha a partir do pedido de número `from` (o primeiro é 1).
    case fails(from: Int)
    /// A partir do pedido `from`, não responde.
    case hangs(from: Int)
  }

  private let behaviour: Behaviour
  private let log = Mutex<[Double]>([])

  init(_ behaviour: Behaviour = .follows) { self.behaviour = behaviour }

  /// Os segundos de cada pedaço pedido, em ordem.
  var requests: [Double] { log.withLock { $0 } }

  func diarize(window samples: [Float]) async throws -> WindowVoices {
    let number = log.withLock { log -> Int in
      log.append(Double(samples.count) / 16_000)
      return log.count
    }
    switch behaviour {
    case .fails(let from) where number >= from:
      throw DiarizationError.failed("roteiro")
    case .hangs(let from) where number >= from:
      try await Task.sleep(for: .seconds(3_600))
    default:
      break
    }
    var detector = Beeps.Detector()
    var bursts = detector.feed(samples)
    bursts += detector.finish()
    let segments = bursts.map(\.segment)
    let voices = Set(segments.map(\.text)).sorted().map { name in
      // "bip 900" no eixo 9, "bip 1300" no eixo 13.
      var embedding = [Float](repeating: 0, count: 64)
      embedding[(Int(name.dropFirst(4)) ?? 0) / 100 % 64] = 1
      return LocalVoice(group: name, embedding: embedding)
    }
    return WindowVoices(
      turns: segments.map { VoiceTurn(group: $0.text, start: $0.start, end: $0.end) },
      voices: voices)
  }
}

/// Janelas de 20 s, repetindo 5, e a do fim com pelo menos 8.
func quickDiarizationLimits(queueBlocks: Int = 10_000, finishTimeout: Duration = .seconds(5))
  -> LiveDiarizationLimits
{
  var limits = LiveDiarizationLimits()
  limits.windows = DiarizationWindows(length: 20, overlap: 5, minimumLast: 8)
  limits.queueBlocks = queueBlocks
  limits.finishTimeout = finishTimeout
  return limits
}
