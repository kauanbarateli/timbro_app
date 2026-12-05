import CoreML
import FluidAudio
import Foundation

/// Tira do microfone o eco do que o alto-falante tocou (ticket 41).
public protocol EchoCancelling: Sendable {
  /// Escreve em `destination` o microfone sem o eco da faixa da reunião, que divide a linha do tempo
  /// com ele: o quadro 0 do microfone é o instante `referenceStart` da referência (o resto de uma
  /// faixa recuperada começa no meio dela). O resultado tem o mesmo número de quadros e fica
  /// alinhado à amostra.
  func cancel(microphone: URL, reference: URL, referenceStart: TimeInterval, to destination: URL)
    async throws
}

/// O LocalVQE (Apache-2.0) pelo FluidAudio, em blocos de 256 ms na CPU. Carrega os pesos do disco e
/// nunca vai à rede.
public struct LocalVQECanceller: EchoCancelling {
  /// A pasta `localvqe`, com o `.mlmodelc` da versão.
  public let folder: URL
  public var variant: LocalVqeVariant

  public init(folder: URL, variant: LocalVqeVariant = .v13) {
    self.folder = folder
    self.variant = variant
  }

  @concurrent public func cancel(
    microphone: URL, reference: URL, referenceStart: TimeInterval, to destination: URL
  ) async throws {
    let manager = try LocalVqeManager(
      config: LocalVqeConfig(variant: variant, chunk: .batch256ms, computeUnits: .cpuOnly),
      modelDirectory: folder)
    let stream = try await manager.makeStream()
    var near = try TrackReader(url: microphone)
    var far = try TrackReader(url: reference)
    far.seek(to: Int((max(0, referenceStart) * TrackFormat.sampleRate).rounded()))
    let writer = try IntermediateWriter(url: destination)
    while let block = try near.next() {
      try Task.checkCancellation()
      var played = try far.next(block.count) ?? []
      // Uma referência mais curta (a fonte caiu antes) é silêncio dali em diante.
      if played.count < block.count {
        played += [Float](repeating: 0, count: block.count - played.count)
      }
      try writer.write(try await stream.enhance(mic: block, reference: played))
    }
    try writer.write(try await stream.flush())
  }
}
