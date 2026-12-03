import Foundation

/// A reunião barulhenta de mentira do ticket 27: um ruído constante em −20 dBFS (a sala) com fala por
/// cima, que chega a −10 dBFS nas sílabas mais fortes, nas mesmas frases e pausas de
/// `SimulatedAmplitude`. Serve ao teste do medidor e à folha de quadros de evidência: nenhum áudio de
/// verdade. Função só do tempo.
public enum SyntheticNoisyRoom {
  public static let noiseDecibels: Float = -20
  public static let speechDecibels: Float = -10

  /// O RMS linear que a captura daria no instante `time`, em segundos.
  public static func rms(at time: Double) -> Float {
    let noise = linear(noiseDecibels)
    let loudest = linear(speechDecibels)
    // A fala se soma ao ruído em energia: no pico da sílaba mais forte, o total é o da fala.
    let speech = SimulatedAmplitude.level(at: time)
    return (noise * noise + (loudest * loudest - noise * noise) * speech * speech).squareRoot()
  }

  private static func linear(_ decibels: Float) -> Float { pow(10, decibels / 20) }
}
