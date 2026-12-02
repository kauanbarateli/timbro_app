import Foundation

/// A sugestão de nomes para os grupos de voz (especificação, seção 9, passos 2 a 7).
///
/// Entra o documento já com os grupos de voz, o `sinais.jsonl` da sessão e as regras. Sai o mesmo
/// documento, com `Speaker.suggestion` preenchido nos grupos em que a evidência passa o limiar.
/// Falas, falantes e rótulos provisórios não mudam: quem decide o que aparece no `.md` é
/// `Speaker.displayName`, a partir de `Suggestion.isApplied`.
public enum NameAttribution {
  /// Sugere o nome de cada grupo de voz remoto.
  ///
  /// - Parameters:
  ///   - signals: os sinais da sessão, na ordem do `sinais.jsonl`.
  ///   - pauseStarts: onde começa cada pausa, em segundos da linha do tempo. Um indicador de fala
  ///     aberto nesse instante fecha nele.
  ///   - ownNames: o nome de exibição de quem grava, ignorado na faixa remota (regra 5). O nome
  ///     confirmado do falante **Você** do documento vale também.
  /// - Returns: o documento com a sugestão de cada grupo refeita do zero. Um grupo que já tem nome
  ///   confirmado (chamada individual, regra 6) fica como está.
  public static func apply(
    to document: SessionDocument, signals: [SignalRecord], pauseStarts: [TimeInterval] = [],
    ownNames: Set<String> = [], rules: AttributionRules = AttributionRules()
  ) -> SessionDocument {
    var ignored = ownNames
    for speaker in document.speakers where speaker.kind == .you {
      if let name = speaker.confirmedName { ignored.insert(name) }
    }
    let evidence = NameEvidence(
      signals: signals, pauseStarts: pauseStarts, duration: document.duration, ownNames: ignored,
      rules: rules)
    let spelling = Self.spelling(of: evidence)

    var result = document
    var candidates: [Candidate] = []
    for (index, speaker) in document.speakers.enumerated() {
      guard case .voiceGroup = speaker.kind, speaker.confirmedName == nil else { continue }
      result.speakers[index].suggestion = nil
      let utterances = document.utterances.filter {
        $0.speakerID == speaker.id && !$0.flags.contains(.uncertainVoice)
      }
      if let candidate = Self.candidate(
        forSpeakerAt: index, utterances: utterances, evidence: evidence, spelling: spelling,
        rules: rules)
      {
        candidates.append(candidate)
      }
    }

    let owners = Self.owners(of: candidates)
    for candidate in candidates {
      let blocked =
        evidence.homonyms.contains(candidate.key) || owners[candidate.key] != candidate.speakerIndex
      result.speakers[candidate.speakerIndex].suggestion = Suggestion(
        name: candidate.name, votes: candidate.utterances,
        totalVotes: candidate.votedUtterances, origins: candidate.origins,
        isApplied: !blocked && rules.appliesToDocument,
        isAlternative: blocked)
    }
    return result
  }

  // MARK: Voto por fala (passo 2)

  /// O que um nome recebeu numa fala.
  private struct Vote {
    var votes: Int
    var origins: Set<SignalKind>
    /// A legenda do nome bateu com o texto da fala, não só com o tempo.
    var captionMatched = false
  }

  /// Um intervalo de evidência recortado pela fala.
  private struct Clip {
    let interval: NameEvidence.Interval
    let start: TimeInterval
    let end: TimeInterval
  }

  /// Folga para as comparações de tempo: os intervalos andam por somas e subtrações de atraso.
  private static let epsilon = 1e-9

  private static func votes(
    in utterance: Utterance, evidence: NameEvidence, rules: AttributionRules
  ) -> [String: Vote] {
    var clips: [String: [Clip]] = [:]
    for interval in evidence.intervals {
      if interval.start >= utterance.end { break }
      let start = max(interval.start, utterance.start)
      let end = min(interval.end, utterance.end)
      if end - start > epsilon {
        clips[interval.key, default: []].append(Clip(interval: interval, start: start, end: end))
      }
    }

    // Pelo tempo: o nome que cobre a maior parte da sobreposição com evidências. Indicador e
    // legenda do mesmo nome contam uma vez, na união dos seus intervalos.
    let overlaps = clips.mapValues { union(of: $0) }
    let total = overlaps.values.reduce(0, +)
    var result: [String: Vote] = [:]
    if total > epsilon {
      for (key, overlap) in overlaps where overlap >= rules.coverageShare * total - epsilon {
        result[key] = Vote(
          votes: rules.timingVotes, origins: Set(clips[key, default: []].map(\.interval.kind)))
      }
    }

    // Pela legenda: o texto que parece com a fala, perto dela no tempo, vale mais. O nome fica com
    // o maior dos dois votos, não com a soma.
    for (key, group) in clips {
      let similar = group.contains {
        guard $0.interval.kind == .caption, let text = $0.interval.text else { return false }
        return TextSimilarity.score(text, utterance.text) >= rules.captionSimilarity
      }
      guard similar else { continue }
      if var existing = result[key] {
        existing.origins.insert(.caption)
        existing.votes = max(existing.votes, rules.captionVotes)
        existing.captionMatched = true
        result[key] = existing
      } else {
        result[key] = Vote(votes: rules.captionVotes, origins: [.caption], captionMatched: true)
      }
    }
    return result
  }

  /// O tempo coberto pela união dos recortes, sem contar duas vezes o que se sobrepõe.
  private static func union(of clips: [Clip]) -> TimeInterval {
    var covered: TimeInterval = 0
    var current: (start: TimeInterval, end: TimeInterval)?
    for clip in clips.sorted(by: { $0.start < $1.start }) {
      if let open = current, clip.start <= open.end {
        current = (open.start, max(open.end, clip.end))
      } else {
        if let open = current { covered += open.end - open.start }
        current = (clip.start, clip.end)
      }
    }
    if let open = current { covered += open.end - open.start }
    return covered
  }

  // MARK: Sugestão por grupo (passo 3)

  /// O melhor nome de um grupo que passou no limiar, antes de resolver conflitos entre grupos.
  private struct Candidate {
    let speakerIndex: Int
    let key: String
    let name: String
    /// Votos já com os pesos: o que decide o limiar e o desempate entre grupos.
    let weightedVotes: Int
    /// Falas do grupo com voto para o nome, e falas com voto para qualquer nome: o que a revisão
    /// mostra.
    let utterances: Int
    let votedUtterances: Int
    let origins: Set<SignalKind>
  }

  private struct Tally {
    var votes = 0
    var utterances = 0
    /// Falas em que a legenda do nome bateu com o texto.
    var captionUtterances = 0
    var origins: Set<SignalKind> = []
  }

  private static func candidate(
    forSpeakerAt speakerIndex: Int, utterances: [Utterance], evidence: NameEvidence,
    spelling: [String: String], rules: AttributionRules
  ) -> Candidate? {
    var tallies: [String: Tally] = [:]
    var totalVotes = 0
    var votedUtterances = 0
    for utterance in utterances
    where utterance.end - utterance.start >= rules.minimumUtteranceDuration - epsilon {
      let cast = votes(in: utterance, evidence: evidence, rules: rules)
      if !cast.isEmpty { votedUtterances += 1 }
      for (key, vote) in cast {
        var tally = tallies[key, default: Tally()]
        tally.votes += vote.votes
        tally.utterances += 1
        if vote.captionMatched { tally.captionUtterances += 1 }
        tally.origins.formUnion(vote.origins)
        tallies[key] = tally
        totalVotes += vote.votes
      }
    }
    // Mais votos primeiro, depois mais falas; o nome desempata, para o resultado não depender da
    // ordem do dicionário.
    let best = tallies.min {
      ($1.value.votes, $1.value.utterances, $0.key) < ($0.value.votes, $0.value.utterances, $1.key)
    }
    guard let (key, tally) = best.map({ ($0.key, $0.value) }), totalVotes > 0,
      tally.utterances >= rules.minimumUtterances
        || tally.captionUtterances >= rules.minimumCaptionUtterances,
      Double(tally.votes) >= rules.voteShare * Double(totalVotes) - epsilon
    else { return nil }
    return Candidate(
      speakerIndex: speakerIndex, key: key, name: spelling[key] ?? key, weightedVotes: tally.votes,
      utterances: tally.utterances, votedUtterances: votedUtterances, origins: tally.origins)
  }

  // MARK: Um nome por grupo (passo 4)

  /// Para cada nome, o grupo que fica com ele: o de mais votos. Com empate no topo, nenhum.
  private static func owners(of candidates: [Candidate]) -> [String: Int] {
    var result: [String: Int] = [:]
    for (key, group) in Dictionary(grouping: candidates, by: \.key) {
      let top = group.map(\.weightedVotes).max() ?? 0
      let leaders = group.filter { $0.weightedVotes == top }
      if leaders.count == 1 { result[key] = leaders[0].speakerIndex }
    }
    return result
  }

  /// A grafia do primeiro sinal de cada nome, que é a que a sugestão mostra.
  private static func spelling(of evidence: NameEvidence) -> [String: String] {
    var result: [String: String] = [:]
    for interval in evidence.intervals where result[interval.key] == nil {
      result[interval.key] = interval.name
    }
    return result
  }
}
