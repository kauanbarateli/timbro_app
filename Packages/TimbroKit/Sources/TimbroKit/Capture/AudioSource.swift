import Foundation

/// De onde vem o áudio de uma faixa (especificação, seção 4.1). Hoje só o microfone existe. O tap
/// de processo e o ScreenCaptureKit entram no ticket 06, e uma fonte falsa que lê um arquivo
/// serve aos testes.
public protocol AudioSource: Sendable {
  /// Começa a entregar áudio ao `writer`. Volta quando a captura já está rodando, ou lança se o
  /// dispositivo não abriu. `onLevel` recebe o nível (RMS, 0 a 1), em qualquer thread.
  func start(
    writer: TrackWriter, clock: any SessionClock, onLevel: @escaping @Sendable (Float) -> Void
  ) async throws

  /// Para a captura. Depois disso a fonte não escreve mais no `writer`.
  func stop() async
}
