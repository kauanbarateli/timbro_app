import Foundation

/// O trecho da faixa remota que a janela de revisão toca para a pessoa reconhecer a voz de um
/// grupo: a fala mais longa dele, de 5 a 8 s (especificação, seção 10).
public struct ReviewClip: Equatable, Sendable {
  /// Quanto o trecho começa antes da fala, para o começo da primeira palavra não ser cortado.
  public static let leadIn: TimeInterval = 0.2
  /// O trecho nunca passa disto.
  public static let maximumDuration: TimeInterval = 8

  /// Segundos na faixa, que é a linha do tempo da gravação (seção 6).
  public let start: TimeInterval
  public let end: TimeInterval

  public var duration: TimeInterval { end - start }

  /// A fala inteira, até 8 s, com a folga antes. Uma fala curta toca só ela: esticá-la até 5 s
  /// tocaria a voz de outra pessoa, e o trecho existe para ouvir uma voz só. `trackDuration` é o
  /// tamanho do arquivo de áudio, quando se sabe.
  public init(for utterance: Utterance, trackDuration: TimeInterval?) {
    let start = max(0, utterance.start - Self.leadIn)
    var end = min(utterance.end, start + Self.maximumDuration)
    if let trackDuration { end = min(end, trackDuration) }
    self.start = min(start, end)
    self.end = end
  }

  /// A fala mais longa do grupo, e no empate a que veio primeiro.
  public static func utterance(of group: SpeakerID, in document: SessionDocument) -> Utterance? {
    longest(in: document.utterances.filter { $0.speakerID == group })
  }

  static func longest(in utterances: [Utterance]) -> Utterance? {
    utterances.reduce(nil) { best, candidate in
      guard let best else { return candidate }
      let candidateLength = candidate.end - candidate.start
      let bestLength = best.end - best.start
      if candidateLength > bestLength { return candidate }
      if candidateLength == bestLength, candidate.start < best.start { return candidate }
      return best
    }
  }
}
