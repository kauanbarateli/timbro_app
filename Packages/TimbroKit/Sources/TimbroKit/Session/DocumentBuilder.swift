import Foundation

/// Do que o motor devolveu ao Documento da sessão. Com só o microfone, toda fala é de **Você**.
/// A atribuição entre vozes (tickets 09 e 14) vai ocupar o lugar desta função.
enum DocumentBuilder {
  static func microphoneOnly(
    sessionID: UUID, title: String, startedAt: Date, duration: TimeInterval,
    segments: [Segment], userName: String?
  ) -> SessionDocument {
    let you = Speaker.you(name: userName)
    let utterances = segments.compactMap { segment -> Utterance? in
      let text = segment.text.trimmingCharacters(in: .whitespacesAndNewlines)
      guard !text.isEmpty else { return nil }
      return Utterance(start: segment.start, end: segment.end, text: text, speakerID: you.id)
    }.sorted { $0.start < $1.start }

    return SessionDocument(
      sessionID: sessionID, title: title, startedAt: startedAt, duration: duration,
      sourceLabel: "Microfone", speakers: [you], utterances: utterances)
  }
}
