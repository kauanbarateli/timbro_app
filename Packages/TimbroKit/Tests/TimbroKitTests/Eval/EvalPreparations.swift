import Foundation

@testable import TimbroKit

/// As duas faixas de um clipe, como o app as grava.
struct EvalTracks: Sendable {
  var microphone: URL
  var meeting: URL

  subscript(track: EvalTrack) -> URL { track == .microphone ? microphone : meeting }
}

/// Uma faixa preparada para o motor.
struct EvalPreparedTrack: Sendable {
  /// O arquivo que vai ao motor, ou `nil` quando nada vai (uma faixa sem fala).
  var url: URL?
  /// Devolve os trechos do motor ao tempo da faixa original (o mapa de tempo de quem corta
  /// silêncio). Vale para o trecho e para as palavras dele.
  var restore: @Sendable ([Segment]) -> [Segment] = { $0 }
}

struct EvalPrepared: Sendable {
  var microphone: EvalPreparedTrack
  var meeting: EvalPreparedTrack
  /// Se a separação de vozes também ouve a faixa preparada. Sem isso, ouve a original, como hoje.
  var diarizesPrepared = false

  subscript(track: EvalTrack) -> EvalPreparedTrack {
    track == .microphone ? microphone : meeting
  }
}

/// Um preparo do áudio antes do motor: a coluna **preparo** da avaliação (ticket 36). Para medir um
/// preparo novo (filtro, nivelamento, corte de silêncio, cancelamento de eco), escreva um tipo que
/// o implemente, ponha-o em `EvalPreparations.all` e rode com
/// `TIMBRO_EVAL_VARIANTS=cru,<nome>`. O preparo grava o que precisar em `folder`, que é apagada ao
/// fim do clipe, e nunca mexe nos arquivos do corpus. O tempo dele entra no tempo de cada motor.
protocol EvalPreparation: Sendable {
  var name: String { get }
  func prepare(_ tracks: EvalTracks, into folder: URL) async throws -> EvalPrepared
}

/// O de hoje: as faixas vão cruas ao motor.
struct EvalRawPreparation: EvalPreparation {
  let name = "cru"

  func prepare(_ tracks: EvalTracks, into folder: URL) async throws -> EvalPrepared {
    EvalPrepared(
      microphone: EvalPreparedTrack(url: tracks.microphone),
      meeting: EvalPreparedTrack(url: tracks.meeting))
  }
}

enum EvalPreparations {
  static let all: [any EvalPreparation] = [EvalRawPreparation()]
}
