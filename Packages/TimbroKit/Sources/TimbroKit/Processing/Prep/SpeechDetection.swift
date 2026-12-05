import CoreML
import FluidAudio
import Foundation

/// Acha a fala numa faixa (CAF do Timbro), em quadros de 16 kHz.
public protocol SpeechDetecting: Sendable {
  func speech(in track: URL) async throws -> [Range<Int>]
}

public enum SpeechSpans {
  /// As probabilidades de um detector, uma por pedaço de `chunkLength` quadros, viram trechos: a
  /// fala começa em `enter` e vai até cair abaixo de `exit`.
  public static func from(
    probabilities: [Float], chunkLength: Int, length: Int, enter: Float, exit: Float
  ) -> [Range<Int>] {
    var spans: [Range<Int>] = []
    var start: Int?
    for (index, probability) in probabilities.enumerated() {
      let offset = index * chunkLength
      if let begun = start {
        if probability < exit {
          spans.append(begun..<min(offset, length))
          start = nil
        }
      } else if probability >= enter {
        start = offset
      }
    }
    if let start, start < length { spans.append(start..<length) }
    return spans
  }
}

/// O detector de voz Silero (ticket 39), pelo `VadManager` do FluidAudio. Carrega os pesos do disco
/// e nunca vai à rede.
public struct SileroSpeechDetector: SpeechDetecting {
  /// Limiares de probabilidade, baixos de propósito: perder fala custa mais que ler silêncio.
  public static let defaultEnter: Float = 0.3
  public static let defaultExit: Float = 0.15

  /// O `silero-vad-unified-256ms-v6.2.1.mlmodelc`.
  public let model: URL
  public var enter: Float
  public var exit: Float

  public init(model: URL, enter: Float = defaultEnter, exit: Float = defaultExit) {
    self.model = model
    self.enter = enter
    self.exit = exit
  }

  @concurrent public func speech(in track: URL) async throws -> [Range<Int>] {
    let configuration = MLModelConfiguration()
    configuration.computeUnits = .cpuAndNeuralEngine
    let manager = VadManager(
      vadModel: try MLModel(contentsOf: model, configuration: configuration))
    var state = await manager.makeStreamState()
    var probabilities: [Float] = []
    var reader = try TrackReader(url: track)
    let length = reader.length
    while let chunk = try reader.next(VadManager.chunkSize) {
      try Task.checkCancellation()
      let result = try await manager.processStreamingChunk(chunk, state: state)
      state = result.state
      probabilities.append(result.probability)
    }
    return SpeechSpans.from(
      probabilities: probabilities, chunkLength: VadManager.chunkSize, length: length,
      enter: enter, exit: exit)
  }
}
