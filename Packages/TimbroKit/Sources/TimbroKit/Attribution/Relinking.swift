import Foundation

/// O texto de outro motor sobre as mesmas vozes (ticket 43). A separação de vozes não depende do
/// texto, então quem fala vem do documento anterior, pelo tempo. Função pura: os trechos novos, os
/// turnos e o documento anterior entram, e sai o documento da próxima versão.
///
/// 1. Cada grupo de voz herda o falante antigo com que mais coincide no tempo, um para um. Só valem
///    as falas antigas que a pessoa não moveu.
/// 2. As falas movidas ou decididas à mão (`reassigned`) valem como turnos: o intervalo delas é de
///    quem a pessoa escolheu, e o texto novo é cortado na palavra.
/// 3. Um grupo sem par é um falante novo, o próximo **Participante N**. Um grupo cujas falas a
///    pessoa moveu todas segue para quem ela escolheu.
/// 4. Sem turnos (a separação não aconteceu), valem as falas do documento anterior; com uma voz só,
///    a faixa remota inteira é ela.
enum Relinking {
  static func retranscribed(
    _ old: SessionDocument, microphone: [Segment], remote: [Segment]?, turns: [VoiceTurn]?,
    assembly: VoiceAssembly = VoiceAssembly()
  ) -> SessionDocument {
    let you = old.speakers.first { $0.kind == .you } ?? .you()
    var speakers = old.speakers.filter { $0.kind != .you }
    // O eco da reunião sai pelo texto, como na montagem (ticket 41).
    let own = remote.map { EchoTextRule.cleaned(microphone: microphone, remote: $0) } ?? microphone
    var utterances = own.compactMap { segment -> Utterance? in
      let text = segment.text.trimmingCharacters(in: .whitespacesAndNewlines)
      guard !text.isEmpty else { return nil }
      return Utterance(start: segment.start, end: segment.end, text: text, speakerID: you.id)
    }

    if let remote, !remote.isEmpty {
      let moved = movedUtterances(in: old)
      let voices = turns.flatMap { $0.isEmpty ? nil : $0 } ?? heardBefore(in: old)
      let names = match(voices, to: old, moved: moved, speakers: &speakers)
      let overlaid = overlay(voices, names: names, moved: moved)
      let pieces = assembly.assign(remote, to: overlaid)
      utterances += pieces.map { piece in utterance(from: piece, moved: moved) }
    }

    // Estável: o que começa junto mantém a ordem da faixa, microfone primeiro.
    utterances = assembly.merged(
      utterances.enumerated().sorted {
        ($0.element.start, $0.offset) < ($1.element.start, $1.offset)
      }.map(\.element))

    let speaking = Set(utterances.map(\.speakerID))
    var result = old
    result.speakers = [you] + speakers.filter { speaking.contains($0.id) }
    result.utterances = utterances
    result.version = old.version + 1
    result.reviewed = false
    return result
  }

  // MARK: O que a pessoa decidiu

  /// As falas que a pessoa moveu ou decidiu na revisão, em ordem. Só as da faixa remota chegam à
  /// janela de revisão.
  private static func movedUtterances(in old: SessionDocument) -> [Utterance] {
    old.utterances.filter { $0.flags.contains(.reassigned) }.sorted { $0.start < $1.start }
  }

  /// Os turnos de quem não tem turnos: o que o documento anterior já separava, fala por fala. Com
  /// uma voz só, a faixa remota inteira.
  private static func heardBefore(in old: SessionDocument) -> [VoiceTurn] {
    let voices = Set(old.speakers.filter { $0.kind != .you }.map(\.id))
    let turns = old.utterances
      .filter { voices.contains($0.speakerID) && !$0.flags.contains(.reassigned) }
      .map { VoiceTurn(group: $0.speakerID.rawValue, start: $0.start, end: $0.end) }
    guard Set(turns.map(\.group)).count > 1 else {
      return [VoiceTurn(group: "", start: 0, end: .greatestFiniteMagnitude)]
    }
    return turns
  }

  // MARK: Grupo de voz → falante

  /// Um grupo cujas falas a pessoa quase todas moveu segue a escolha dela: o que sobra dele fora
  /// delas (bordas dos turnos) não passa desta fração do que ela moveu.
  private static let leftoverShare = 0.25

  /// O falante de cada grupo de voz. Os grupos novos entram em `speakers`.
  private static func match(
    _ turns: [VoiceTurn], to old: SessionDocument, moved: [Utterance],
    speakers: inout [Speaker]
  ) -> [String: SpeakerID] {
    let voiceIDs = Set(speakers.map(\.id))
    let kept = old.utterances.filter {
      voiceIDs.contains($0.speakerID) && !$0.flags.contains(.reassigned)
    }
    let groups = Dictionary(grouping: turns, by: \.group)
    var result: [String: SpeakerID] = [:]
    var pairs: [(group: String, speaker: SpeakerID, overlap: TimeInterval)] = []
    for (group, own) in groups {
      // O que sobra do grupo fora do que a pessoa decidiu: é sobre isso que ele procura par.
      let totals = shared(own.flatMap { cut($0, around: moved) }, with: kept)
      let decided = shared(own, with: moved)
      let decidedTotal = decided.values.reduce(0, +)
      if totals.values.reduce(0, +) < decidedTotal * leftoverShare,
        let chosen = longest(in: decided)
      {
        result[group] = chosen
        continue
      }
      for (speaker, overlap) in totals { pairs.append((group, speaker, overlap)) }
    }
    // Do par que mais coincide para o que menos, um para um. O desempate é fixo.
    pairs.sort {
      ($1.overlap, $0.group, $0.speaker.rawValue) < ($0.overlap, $1.group, $1.speaker.rawValue)
    }
    var taken: Set<SpeakerID> = []
    for pair in pairs where result[pair.group] == nil && !taken.contains(pair.speaker) {
      result[pair.group] = pair.speaker
      taken.insert(pair.speaker)
    }

    // Quem ficou sem par é um falante novo, na ordem da primeira fala.
    let firstTurn = groups.mapValues { $0.map(\.start).min() ?? 0 }
    let unmatched = groups.keys.filter { result[$0] == nil }
      .sorted { (firstTurn[$0] ?? 0, $0) < (firstTurn[$1] ?? 0, $1) }
    for group in unmatched {
      let number =
        speakers.compactMap { speaker -> Int? in
          guard case .voiceGroup(let number) = speaker.kind else { return nil }
          return number
        }.max().map { $0 + 1 } ?? 1
      let speaker = Speaker(
        id: SpeakerID("participante-\(number)"), kind: .voiceGroup(number),
        provisionalLabel: "Participante \(number)")
      speakers.append(speaker)
      result[group] = speaker.id
    }
    return result
  }

  /// Quantos segundos os turnos coincidem com as falas de cada falante.
  private static func shared(
    _ turns: [VoiceTurn], with utterances: [Utterance]
  ) -> [SpeakerID: TimeInterval] {
    var totals: [SpeakerID: TimeInterval] = [:]
    for turn in turns {
      for utterance in utterances {
        let overlap = min(turn.end, utterance.end) - max(turn.start, utterance.start)
        if overlap > 0 { totals[utterance.speakerID, default: 0] += overlap }
      }
    }
    return totals
  }

  private static func longest(in totals: [SpeakerID: TimeInterval]) -> SpeakerID? {
    totals.max { ($0.value, $1.key.rawValue) < ($1.value, $0.key.rawValue) }?.key
  }

  // MARK: Turnos com as decisões por cima

  /// O grupo de um turno que veio de uma fala decidida: a marca e a posição dela. Assim ele não se
  /// mistura, na montagem, com o turno do mesmo falante.
  private static let decidedMark: Character = "!"

  /// Os turnos já com os falantes: fora das falas decididas, o falante do grupo; dentro delas, o que
  /// a pessoa escolheu.
  private static func overlay(
    _ turns: [VoiceTurn], names: [String: SpeakerID], moved: [Utterance]
  ) -> [VoiceTurn] {
    var result: [VoiceTurn] = []
    for turn in turns {
      guard let speaker = names[turn.group] else { continue }
      result += cut(turn, around: moved).map {
        VoiceTurn(group: speaker.rawValue, start: $0.start, end: $0.end)
      }
    }
    for (index, utterance) in moved.enumerated() where utterance.end > utterance.start {
      result.append(
        VoiceTurn(group: "\(decidedMark)\(index)", start: utterance.start, end: utterance.end))
    }
    return result.sorted { ($0.start, $0.group) < ($1.start, $1.group) }
  }

  /// O que sobra de um turno fora das falas decididas.
  private static func cut(_ turn: VoiceTurn, around moved: [Utterance]) -> [VoiceTurn] {
    var pieces = [turn]
    for utterance in moved where utterance.end > utterance.start {
      pieces = pieces.flatMap { piece -> [VoiceTurn] in
        guard min(piece.end, utterance.end) > max(piece.start, utterance.start) else {
          return [piece]
        }
        var parts: [VoiceTurn] = []
        if utterance.start > piece.start {
          parts.append(VoiceTurn(group: piece.group, start: piece.start, end: utterance.start))
        }
        if utterance.end < piece.end {
          parts.append(VoiceTurn(group: piece.group, start: utterance.end, end: piece.end))
        }
        return parts
      }
    }
    return pieces
  }

  private static func utterance(
    from piece: VoiceAssembly.Piece, moved: [Utterance]
  ) -> Utterance {
    guard piece.group.first == decidedMark, let index = Int(piece.group.dropFirst()),
      moved.indices.contains(index)
    else {
      return Utterance(
        start: piece.start, end: piece.end, text: piece.text,
        speakerID: SpeakerID(piece.group), flags: piece.flags)
    }
    let decided = moved[index]
    var flags = piece.flags
    // Uma palavra que só caiu perto da fala decidida, sem tocar nela, continua em dúvida.
    if min(piece.end, decided.end) > max(piece.start, decided.start) {
      flags.remove(.uncertainVoice)
      flags.insert(.reassigned)
      flags.formUnion(decided.flags.intersection([.overlap]))
    }
    return Utterance(
      start: piece.start, end: piece.end, text: piece.text, speakerID: decided.speakerID,
      flags: flags)
  }
}
