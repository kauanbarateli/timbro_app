import Foundation
import Synchronization

extension Preferences {
  /// O preparo da cópia que vai ao motor, como as preferências o pedem agora. As chaves não têm
  /// controle em Configurações (veja o `AGENTS.md`). Um passo cujo modelo falta no disco fica de
  /// fora: o processamento nunca baixa nada.
  public func audioPreparation(models: PreparationModels = PreparationModels())
    -> AudioPreparation
  {
    var detector: (any SpeechDetecting)?
    if audioPrepSilenceCut {
      if models.hasVoiceDetector {
        detector = SileroSpeechDetector(model: models.voiceDetector)
      } else {
        Log.session.notice("preparo: corte pedido, mas o detector de voz não está no disco")
      }
    }
    var canceller: (any EchoCancelling)?
    if audioPrepEchoCancel {
      if models.hasEchoCanceller {
        canceller = LocalVQECanceller(folder: models.echoCanceller)
      } else {
        Log.session.notice("preparo: cancelamento de eco sem o modelo no disco")
      }
    }
    return AudioPreparation(
      filter: audioPrepFilter, speechDetector: detector, echoCanceller: canceller)
  }
}
