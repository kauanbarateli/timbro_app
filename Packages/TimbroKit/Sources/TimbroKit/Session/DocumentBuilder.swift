import Foundation

/// Do que o motor devolveu ao Documento da sessão. A faixa do microfone vira as falas de
/// **Você**. A faixa remota ainda não tem diarização (ticket 09): todas as falas dela são de
/// **Participante 1**, intercaladas por tempo com as suas. A atribuição entre vozes (tickets 09
/// e 14) vai ocupar o lugar desta função.
enum DocumentBuilder {
  /// A partir de quanto uma lacuna aparece no Markdown. O manifesto guarda todas, a partir de
  /// 100 ms; no texto, só as que a pessoa notaria (especificação, seção 6).
  static let minimumReportedGap: TimeInterval = 2

  static func build(
    sessionID: UUID, title: String, startedAt: Date, duration: TimeInterval,
    sourceLabel: String, microphone: [Segment], remote: [Segment]?,
    microphoneGaps: [TrackGap], remoteGaps: [TrackGap], userName: String?
  ) -> SessionDocument {
    let you = Speaker.you(name: userName)
    var utterances = utterances(from: microphone, speaker: you.id)
    var speakers = [you]

    if let remote {
      let participant = Speaker(
        id: "participante-1", kind: .voiceGroup(1), provisionalLabel: "Participante 1")
      let spoken = Self.utterances(from: remote, speaker: participant.id)
      // Um participante sem falas não entra na lista de falantes.
      if !spoken.isEmpty {
        speakers.append(participant)
        utterances += spoken
      }
    }
    // Estável: o que começa junto mantém a ordem da faixa, microfone primeiro.
    utterances = utterances.enumerated().sorted {
      ($0.element.start, $0.offset) < ($1.element.start, $1.offset)
    }.map(\.element)

    let gaps =
      reported(microphoneGaps, reason: .microphoneUnavailable)
      + reported(remoteGaps, reason: .meetingAudioUnavailable)

    return SessionDocument(
      sessionID: sessionID, title: title, startedAt: startedAt, duration: duration,
      sourceLabel: sourceLabel, speakers: speakers, utterances: utterances,
      gaps: gaps.sorted { $0.start < $1.start })
  }

  private static func utterances(from segments: [Segment], speaker: SpeakerID) -> [Utterance] {
    segments.compactMap { segment -> Utterance? in
      let text = segment.text.trimmingCharacters(in: .whitespacesAndNewlines)
      guard !text.isEmpty else { return nil }
      return Utterance(start: segment.start, end: segment.end, text: text, speakerID: speaker)
    }.sorted { $0.start < $1.start }
  }

  private static func reported(_ gaps: [TrackGap], reason: Gap.Reason) -> [Gap] {
    gaps.filter { $0.duration >= minimumReportedGap }.map {
      Gap(start: $0.start, end: $0.end, reason: reason)
    }
  }
}
