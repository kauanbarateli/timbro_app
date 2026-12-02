import Accelerate

/// Nível de um trecho de áudio para a amplitude do painel e do ícone.
public enum AudioLevel {
  /// RMS linear, de 0 a 1.
  public static func rms(of samples: [Float]) -> Float {
    guard !samples.isEmpty else { return 0 }
    return min(vDSP.rootMeanSquare(samples), 1)
  }

  static func rms(of buffer: UnsafeBufferPointer<Float>) -> Float {
    guard !buffer.isEmpty else { return 0 }
    return min(vDSP.rootMeanSquare(buffer), 1)
  }
}
