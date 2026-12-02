import Foundation

/// Quem fala em cada trecho da faixa remota (especificação, seção 7, "Montagem"). Função pura: os
/// trechos do motor de transcrição e os turnos do diarizador entram, e saem trechos já com o seu
/// grupo de voz.
///
/// Regras, na ordem em que valem:
/// 1. Cada trecho vai para o grupo do turno com **maior sobreposição**. Com tempo por palavra, o
///    trecho é dividido onde o grupo muda.
/// 2. Dois grupos falando ao mesmo tempo: o trecho fica com o de maior sobreposição e leva
///    `.overlap`, que também aparece no Markdown como `[falas sobrepostas]`.
/// 3. Trecho sem nenhum turno por baixo (o diarizador descarta turnos de menos de 1,2 s, como
///    "Sim."): herda o grupo do turno **mais próximo** e leva `.uncertainVoice`. O texto nunca se
///    perde e nenhum grupo é inventado.
/// 4. Sem tempo por palavra, um trecho que cobre duas vozes em sequência fica com a maior e leva
///    `.uncertainVoice` quando a menor cobre `minorityOverlap` ou mais.
struct VoiceAssembly {
  struct Rules: Equatable, Sendable {
    /// Falas seguidas do mesmo falante com menos que isto de intervalo viram uma só.
    var mergeGap: TimeInterval = 2
    /// Dois grupos só contam como "ao mesmo tempo" depois de tanto tempo de fala simultânea. Abaixo
    /// disso é a imprecisão da fronteira entre dois turnos seguidos.
    var simultaneousSpeech: TimeInterval = 0.25
    /// Quanto uma segunda voz precisa cobrir de um trecho que não se divide para o trecho ficar em
    /// dúvida.
    var minorityOverlap: TimeInterval = 0.5
  }

  /// Um trecho remoto com o seu grupo.
  struct Piece: Equatable {
    var start: TimeInterval
    var end: TimeInterval
    var text: String
    var group: String
    var flags: Set<Utterance.Flag>
  }

  let rules: Rules

  init(rules: Rules = Rules()) { self.rules = rules }

  // MARK: Atribuição

  func assign(_ segments: [Segment], to turns: [VoiceTurn]) -> [Piece] {
    segments.flatMap { pieces(of: $0, turns: turns) }
  }

  private struct Choice {
    var group: String
    var flags: Set<Utterance.Flag>
  }

  private func pieces(of segment: Segment, turns: [VoiceTurn]) -> [Piece] {
    let text = segment.text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !text.isEmpty, !turns.isEmpty else { return [] }

    let words = usableWords(of: segment)
    guard words.count > 1 else {
      let choice = choice(from: segment.start, to: segment.end, turns: turns)
      return [
        Piece(
          start: segment.start, end: segment.end, text: text, group: choice.group,
          flags: choice.flags)
      ]
    }

    // Uma palavra de cada vez; palavras seguidas do mesmo grupo formam um pedaço.
    var pieces: [Piece] = []
    for word in words {
      let choice = choice(from: word.start, to: word.end, turns: turns)
      if var last = pieces.last, last.group == choice.group {
        last.end = word.end
        last.text += word.text
        last.flags.formUnion(choice.flags)
        pieces[pieces.count - 1] = last
      } else {
        pieces.append(
          Piece(
            start: word.start, end: word.end, text: word.text, group: choice.group,
            flags: choice.flags))
      }
    }
    // O primeiro pedaço começa onde o trecho começa e o último termina onde ele termina.
    pieces[0].start = min(pieces[0].start, segment.start)
    pieces[pieces.count - 1].end = max(pieces[pieces.count - 1].end, segment.end)
    return pieces.compactMap { piece in
      var piece = piece
      piece.text = piece.text.trimmingCharacters(in: .whitespacesAndNewlines)
      return piece.text.isEmpty ? nil : piece
    }
  }

  /// As palavras do trecho, em ordem, se elas dão o mesmo texto que o trecho. Se não dão, o motor
  /// e a montagem discordam sobre o que foi dito, e quem manda é o texto do trecho.
  private func usableWords(of segment: Segment) -> [Segment.Word] {
    guard !segment.words.isEmpty else { return [] }
    let words = segment.words.sorted { $0.start < $1.start }
    let joined = words.map(\.text).joined()
    guard Self.squeezed(joined) == Self.squeezed(segment.text) else { return [] }
    return words
  }

  private static func squeezed(_ text: String) -> String {
    text.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
  }

  /// O grupo de um intervalo da faixa, com as marcas que a escolha merece.
  private func choice(from start: TimeInterval, to end: TimeInterval, turns: [VoiceTurn]) -> Choice
  {
    var overlapByGroup: [String: TimeInterval] = [:]
    var firstStart: [String: TimeInterval] = [:]
    var touching: [VoiceTurn] = []
    for turn in turns {
      let overlap = min(end, turn.end) - max(start, turn.start)
      guard overlap > 0 else { continue }
      overlapByGroup[turn.group, default: 0] += overlap
      firstStart[turn.group] = min(firstStart[turn.group] ?? .infinity, turn.start)
      touching.append(turn)
    }

    guard !overlapByGroup.isEmpty else {
      // Nenhum turno por baixo: o mais próximo no tempo, e o primeiro se houver empate.
      let nearest = turns.min {
        (Self.distance($0, start, end), $0.start) < (Self.distance($1, start, end), $1.start)
      }!
      let inside = Self.distance(nearest, start, end) == 0
      return Choice(group: nearest.group, flags: inside ? [] : [.uncertainVoice])
    }

    let ranked = overlapByGroup.sorted {
      ($1.value, firstStart[$0.key]!, $0.key) < ($0.value, firstStart[$1.key]!, $1.key)
    }
    var flags: Set<Utterance.Flag> = []
    if isSimultaneous(touching, from: start, to: end) {
      flags.insert(.overlap)
    } else if ranked.count > 1, ranked[1].value >= rules.minorityOverlap {
      flags.insert(.uncertainVoice)
    }
    return Choice(group: ranked[0].key, flags: flags)
  }

  /// Dois turnos de grupos diferentes ativos juntos, dentro do intervalo, por tempo suficiente.
  private func isSimultaneous(_ turns: [VoiceTurn], from start: TimeInterval, to end: TimeInterval)
    -> Bool
  {
    for (index, first) in turns.enumerated() {
      for second in turns[(index + 1)...] where second.group != first.group {
        let together = min(end, first.end, second.end) - max(start, first.start, second.start)
        if together > rules.simultaneousSpeech { return true }
      }
    }
    return false
  }

  /// Distância no tempo entre um turno e um intervalo; zero se se tocam.
  private static func distance(_ turn: VoiceTurn, _ start: TimeInterval, _ end: TimeInterval)
    -> TimeInterval
  {
    max(0, turn.start - end, start - turn.end)
  }

  // MARK: Numeração

  /// "Participante N" por grupo, na ordem da primeira fala, e não na ordem em que o diarizador
  /// numerou as vozes. Estável: o mesmo grupo é sempre o mesmo participante.
  static func participantNumbers(for pieces: [Piece]) -> [String: Int] {
    var firstSpeech: [String: TimeInterval] = [:]
    for piece in pieces {
      firstSpeech[piece.group] = min(firstSpeech[piece.group] ?? .infinity, piece.start)
    }
    let ordered = firstSpeech.sorted { ($0.value, $0.key) < ($1.value, $1.key) }
    return Dictionary(uniqueKeysWithValues: ordered.enumerated().map { ($1.key, $0 + 1) })
  }

  // MARK: União

  /// Falas seguidas do mesmo falante, com as mesmas marcas e menos de `mergeGap` de intervalo,
  /// viram uma. O que está em dúvida não se mistura com o que não está: a revisão precisa ver
  /// exatamente o pedaço duvidoso.
  func merged(_ utterances: [Utterance]) -> [Utterance] {
    var result: [Utterance] = []
    for utterance in utterances {
      if var last = result.last, last.speakerID == utterance.speakerID,
        last.flags == utterance.flags, utterance.start - last.end < rules.mergeGap
      {
        last.end = max(last.end, utterance.end)
        last.text = last.text.isEmpty ? utterance.text : "\(last.text) \(utterance.text)"
        result[result.count - 1] = last
      } else {
        result.append(utterance)
      }
    }
    return result
  }
}
