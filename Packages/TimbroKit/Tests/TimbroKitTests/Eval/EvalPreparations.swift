import Foundation
import Testing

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
  /// O que se faz com os trechos das duas faixas juntas, antes da pontuação (a regra do eco pelo
  /// texto, que compara o microfone com a reunião).
  var finish: @Sendable ([EvalTrack: [Segment]]) -> [EvalTrack: [Segment]] = { $0 }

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

/// A regra do eco pelo texto aplicada ao microfone: a da especificação (a fala inteira com texto
/// parecido) ou a do app, por palavra (ticket 41).
enum EvalEchoRule: Sendable {
  case none, similarSpeech, words

  @Sendable func apply(_ segments: [EvalTrack: [Segment]]) -> [EvalTrack: [Segment]] {
    var result = segments
    let microphone = segments[.microphone] ?? []
    let meeting = segments[.meeting] ?? []
    switch self {
    case .none: break
    case .similarSpeech:
      result[.microphone] = SimilarSpeechRule.kept(microphone: microphone, remote: meeting)
    case .words:
      result[.microphone] = EchoTextRule.cleaned(microphone: microphone, remote: meeting)
    }
    return result
  }
}

/// A cópia como o app a prepara (tickets 40, 39 e 41), pelo mesmo `AudioPreparation`: o microfone
/// ganha a reunião de referência quando o eco é cancelado. Os pesos do detector de voz e do
/// cancelador vêm da pasta de `TIMBRO_EVAL_MODELS` (`silero-vad/`, `localvqe/`); a avaliação não
/// baixa nada, e a rodada falha se faltarem.
struct EvalAppPreparation: EvalPreparation {
  let name: String
  var filter = false
  var cut = false
  var echo = false
  var rule = EvalEchoRule.none

  func prepare(_ tracks: EvalTracks, into folder: URL) async throws -> EvalPrepared {
    var preparation = AudioPreparation(filter: filter)
    if cut || echo {
      let path = try #require(
        ProcessInfo.processInfo.environment["TIMBRO_EVAL_MODELS"], "falta TIMBRO_EVAL_MODELS")
      let models = PreparationModels(directory: URL(filePath: path, directoryHint: .isDirectory))
      if cut {
        try #require(models.hasVoiceDetector, "falta o detector de voz em \(path)/silero-vad")
        preparation.speechDetector = SileroSpeechDetector(model: models.voiceDetector)
      }
      if echo {
        try #require(models.hasEchoCanceller, "falta o cancelador de eco em \(path)/localvqe")
        preparation.echoCanceller = LocalVQECanceller(folder: models.echoCanceller)
      }
    }
    let microphone = try await preparation.prepare(
      track: tracks.microphone, reference: echo ? tracks.meeting : nil, in: folder)
    // Um passo que falha é pulado no app; aqui, a medida não pode sair sem ele.
    if echo {
      try #require(
        microphone.report.echo || microphone.report.leak == false, "o cancelamento de eco falhou")
    }
    let meeting = try await preparation.prepare(track: tracks.meeting, in: folder)
    let rule = rule
    return EvalPrepared(
      microphone: EvalPreparedTrack(url: microphone.url, restore: { microphone.restore($0) }),
      meeting: EvalPreparedTrack(url: meeting.url, restore: { meeting.restore($0) }),
      finish: { rule.apply($0) })
  }
}

enum EvalPreparations {
  static let all: [any EvalPreparation] = [
    EvalRawPreparation(),
    EvalAppPreparation(name: "filtro", filter: true),
    EvalAppPreparation(name: "corte", cut: true),
    EvalAppPreparation(name: "regra-especificacao", rule: .similarSpeech),
    EvalAppPreparation(name: "regra", rule: .words),
    EvalAppPreparation(name: "eco", echo: true),
    // O que o app faz por padrão, com o modelo do cancelador no disco.
    EvalAppPreparation(name: "eco+regra", echo: true, rule: .words),
  ]
}
