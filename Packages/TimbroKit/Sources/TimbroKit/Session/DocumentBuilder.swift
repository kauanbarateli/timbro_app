import Foundation

/// Do que os motores devolveram ao Documento da sessão. A faixa do microfone vira as falas de
/// **Você**. A faixa remota vira as falas de **Participante 1, 2, 3…**, um por grupo de voz do
/// diarizador, numerados pela ordem da primeira fala (`VoiceAssembly`). Sem turnos (diarizador
/// ausente, modelo não baixado, faixa sem fala), toda a faixa remota é **Participante 1**,
/// intercalada por tempo com **Você**.
enum DocumentBuilder {
  /// A partir de quanto uma lacuna aparece no Markdown. O manifesto guarda todas, a partir de
  /// 100 ms; no texto, só as que a pessoa notaria (especificação, seção 6).
  static let minimumReportedGap: TimeInterval = 2

  static func build(
    sessionID: UUID, title: String, startedAt: Date, duration: TimeInterval,
    sourceLabel: String, microphone: [Segment], remote: [Segment]?, turns: [VoiceTurn]? = nil,
    microphoneGaps: [TrackGap], remoteGaps: [TrackGap], userName: String?,
    remoteName: String? = nil, rules: VoiceAssembly.Rules = VoiceAssembly.Rules()
  ) -> SessionDocument {
    let assembly = VoiceAssembly(rules: rules)
    let you = Speaker.you(name: userName)
    // Sem fones, a voz remota também entra no microfone: o eco sai pelo texto (ticket 41).
    let own = remote.map { EchoTextRule.cleaned(microphone: microphone, remote: $0) } ?? microphone
    var utterances = utterances(from: own, speaker: you.id)
    var speakers = [you]

    if let remote {
      let participants = Self.participants(from: remote, turns: turns ?? [], assembly: assembly)
      speakers += participants.speakers(namedIfAlone: remoteName)
      utterances += participants.utterances
    }
    // Estável: o que começa junto mantém a ordem da faixa, microfone primeiro.
    utterances = assembly.merged(
      utterances.enumerated().sorted {
        ($0.element.start, $0.offset) < ($1.element.start, $1.offset)
      }.map(\.element))

    let gaps =
      reported(microphoneGaps, reason: .microphoneUnavailable)
      + reported(remoteGaps, reason: .meetingAudioUnavailable)

    return SessionDocument(
      sessionID: sessionID, title: title, startedAt: startedAt, duration: duration,
      sourceLabel: sourceLabel, speakers: speakers, utterances: utterances,
      gaps: gaps.sorted { $0.start < $1.start })
  }

  // MARK: Faixa remota

  private struct Participants {
    var numbers: [Int]
    var utterances: [Utterance]

    /// **Chamada individual** (especificação, seção 9, regra 6): com um único grupo remoto e um
    /// nome informado, o nome vale para todas as falas remotas.
    func speakers(namedIfAlone name: String?) -> [Speaker] {
      let trimmed = name?.trimmingCharacters(in: .whitespacesAndNewlines)
      let confirmed = numbers.count == 1 && !(trimmed?.isEmpty ?? true) ? trimmed : nil
      return numbers.map {
        Speaker(
          id: SpeakerID(DocumentBuilder.speakerID($0)), kind: .voiceGroup($0),
          provisionalLabel: "Participante \($0)", confirmedName: confirmed)
      }
    }
  }

  private static func speakerID(_ number: Int) -> String { "participante-\(number)" }

  private static func participants(
    from remote: [Segment], turns: [VoiceTurn], assembly: VoiceAssembly
  ) -> Participants {
    let pieces: [VoiceAssembly.Piece]
    if turns.isEmpty {
      // Sem turnos, um grupo só e nenhuma marca: é o resultado de antes da diarização.
      pieces = remote.compactMap { segment in
        let text = segment.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        return VoiceAssembly.Piece(
          start: segment.start, end: segment.end, text: text, group: "", flags: [])
      }
    } else {
      pieces = assembly.assign(remote, to: turns)
    }
    let numbers = VoiceAssembly.participantNumbers(for: pieces)
    let utterances = pieces.sorted { $0.start < $1.start }.map { piece in
      Utterance(
        start: piece.start, end: piece.end, text: piece.text,
        speakerID: SpeakerID(speakerID(numbers[piece.group]!)), flags: piece.flags)
    }
    return Participants(numbers: numbers.values.sorted(), utterances: utterances)
  }

  // MARK: Microfone e lacunas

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
