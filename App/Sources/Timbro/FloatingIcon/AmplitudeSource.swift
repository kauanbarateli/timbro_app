import Foundation
import TimbroKit

/// A amplitude que um ícone mostra. Quem desenha pergunta a cada quadro; ninguém observa. O app
/// empurra o nível da captura (`setTarget`) a até 30 Hz, e o medidor o suaviza no ritmo dos quadros.
/// Como o nível mora aqui e não num `@Observable`, mudar de nível não refaz nenhuma vista: só o
/// quadro seguinte do `Canvas` do ícone sai diferente.
@MainActor
final class AmplitudeSource {
  private var meter = IconAmplitudeMeter()
  private var target: Float = 0
  /// Na prévia da aba Aparência, o nível sai da fala simulada em vez da captura.
  var isSimulated = false
  private var epoch = Date()
  #if DEBUG
    /// Um quadro fixo, para os PNGs de evidência da aba Aparência saírem iguais a cada execução.
    var debugFrozen: Frame?
    /// O alvo e o nível suavizado de agora, para o `dump-state`.
    var debugLevels: (target: Float, level: Float) { (target, meter.level) }
  #endif

  /// O nível da captura, de 0 a 1 (`IconAmplitude.level(of:)`).
  func setTarget(_ level: Float) { target = level }

  /// Fim da gravação: o ícone volta ao repouso sem esperar a queda.
  func reset() {
    target = 0
    meter.reset()
  }

  /// Recomeça a contagem do tempo: a prévia da aba Aparência começa a frase simulada do zero.
  func restartClock() {
    epoch = Date()
    meter.reset()
  }

  /// O quadro de `date`. Com `advancing`, o medidor anda até lá; sem ele, devolve o repouso.
  func frame(at date: Date, advancing: Bool) -> Frame {
    #if DEBUG
      if let debugFrozen { return debugFrozen }
    #endif
    let time = date.timeIntervalSince(epoch)
    guard advancing else { return Frame(time: time, level: 0, trail: []) }
    meter.advance(to: time, target: isSimulated ? SimulatedAmplitude.level(at: time) : target)
    return Frame(time: time, level: meter.level, trail: meter.trail)
  }

  struct Frame: Equatable {
    var time: Double
    var level: Float
    var trail: [Float]
  }
}

#if DEBUG
  /// Quantos quadros cada tipo de ícone desenhou, para conferir que a prévia para fora de vista e
  /// que o ícone não desenha parado. Só desenvolvimento.
  @MainActor
  enum IconFrameCounter {
    static var floating = 0
    static var previews = 0
  }
#endif
