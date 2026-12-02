import Foundation

/// O papel de uma faixa na sessão. O valor é a chave do manifesto.
enum TrackRole: String, Hashable, Sendable {
  /// A sua voz.
  case microphone
  /// O som do app da chamada.
  case remote

  var fileName: String {
    switch self {
    case .microphone: "microfone.caf"
    case .remote: "remota.caf"
    }
  }
}

/// Uma faixa em gravação: a fonte que entrega o áudio e o gravador que o posiciona no arquivo.
struct RecordingTrack: Sendable {
  var role: TrackRole
  var source: any AudioSource
  var recorder: TrackRecorder
}

/// O destino que a sessão dá a cada fonte: leva o áudio ao gravador da faixa, e os avisos da fonte
/// ao log e, para os que a sessão entende (o microfone que trocou), a quem os trata.
struct TrackSink: AudioSink {
  let recorder: TrackRecorder
  var onEvent: @Sendable (SourceEvent) -> Void = { _ in }

  func deliver(_ chunk: AudioChunk) { recorder.deliver(chunk) }

  func report(_ event: SourceEvent) {
    Log.session.notice(
      "Fonte: \(event.kind, privacy: .public), \(event.detail, privacy: .private)")
    onEvent(event)
  }
}

/// `transcricao-bruta.json`: os trechos originais de cada faixa, para reprocessar ou comparar
/// (especificação, seção 7).
struct RawTranscript: Codable {
  var microphone: [Segment]
  var remote: [Segment]?
}
