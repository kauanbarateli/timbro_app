import Foundation

/// Algo que a fonte quer registrar: o tap refeito, o app que fechou, o microfone que sumiu. O
/// `kind` é um nome fixo e o `detail` pode conter nomes e caminhos, por isso só vai ao log como
/// dado privado.
public struct SourceEvent: Equatable, Sendable {
  public var kind: String
  public var detail: String

  public init(kind: String, detail: String) {
    self.kind = kind
    self.detail = detail
  }

  /// O microfone em uso mudou de dispositivo sem a pessoa pedir: o escolhido sumiu e a captura
  /// passou ao padrão do sistema. O `detail` é o nome do dispositivo novo (a `Session` o mostra
  /// no aviso).
  public static let microphoneSwitched = "microphone-switched"
}

/// Para onde uma fonte manda o que captura. Quem implementa posiciona o áudio na faixa.
public protocol AudioSink: Sendable {
  /// Pode ser chamada de qualquer thread, inclusive a de áudio.
  func deliver(_ chunk: AudioChunk)
  func report(_ event: SourceEvent)
}

/// De onde vem o áudio de uma faixa (especificação, seção 4.1): o microfone, o tap de processo
/// ou o ScreenCaptureKit. Os testes usam uma fonte falsa.
public protocol AudioSource: Sendable {
  /// Começa a entregar áudio ao `sink`. Volta quando a captura já está rodando, ou lança se o
  /// dispositivo não abriu.
  func start(sink: any AudioSink, clock: any SessionClock) async throws

  /// Pausa a captura. A fonte pode parar de entregar (o microfone solta o dispositivo) ou seguir
  /// entregando: o gravador descarta o que cai na pausa, pelo horário de host. Por isso o padrão
  /// é não fazer nada.
  func pause() async

  /// Volta a entregar depois de `pause`. A pausa pode ter durado horas.
  func resume() async

  /// Para a captura. Depois disso a fonte não entrega mais nada ao `sink`.
  func stop() async
}

extension AudioSource {
  public func pause() async {}
  public func resume() async {}
}
