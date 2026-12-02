import Foundation

/// Qual microfone grava, dado o que a pessoa escolheu e o que está ligado ao Mac. Pura: a
/// `MicrophoneSource` consulta o Core Audio e entrega os dispositivos aqui.
///
/// Se o dispositivo escolhido sumiu (o headset foi desligado), a captura passa ao padrão do
/// sistema e a sessão avisa (especificação, seção 6).
struct MicrophoneSelection: Equatable, Sendable {
  var chosenUID: String?
  var available: [MicrophoneDevice]
  var defaultUID: String?

  /// O UID do dispositivo que vai gravar. `nil` quando não há microfone nenhum.
  var activeUID: String? {
    if let chosenUID, available.contains(where: { $0.uid == chosenUID }) { return chosenUID }
    return defaultUID
  }

  /// O dispositivo que assumiu no lugar do escolhido, quando o escolhido sumiu. `nil` se nada foi
  /// trocado, ou se não sobrou microfone nenhum.
  var fallback: MicrophoneDevice? {
    guard let chosenUID, !available.contains(where: { $0.uid == chosenUID }) else { return nil }
    return available.first { $0.uid == defaultUID }
  }

  /// O evento que a fonte manda quando a captura passou a outro dispositivo. `device` é `nil`
  /// quando o nome não se sabe.
  static func switchEvent(to device: MicrophoneDevice?) -> SourceEvent {
    SourceEvent(
      kind: SourceEvent.microphoneSwitched, detail: device?.name ?? "o microfone padrão")
  }
}
