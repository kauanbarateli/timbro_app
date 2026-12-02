import Foundation

/// Os intervalos de evidência por nome (especificação, seção 9, passo 1) e os nomes repetidos nas
/// listas de participantes, lidos do `sinais.jsonl`.
///
/// - Cada par `speaking` início e fim vira um intervalo, deslocado pelo atraso do indicador.
/// - Um início que a pausa deixou aberto não ganha fim: fecha no começo da pausa (seção 8.6). Um
///   início ainda aberto no fim da gravação fecha na duração.
/// - Cada `caption` vira o intervalo que termina no seu horário menos o atraso da legenda e dura o
///   tempo estimado de leitura do texto.
/// - Nomes de `ownNames` e as etiquetas de `Você` ficam de fora: a faixa remota não os tem.
struct NameEvidence: Equatable {
  struct Interval: Equatable {
    /// O nome sem caixa nem acento, para comparar.
    let key: String
    /// Como o Meet escreveu o nome.
    let name: String
    let kind: SignalKind
    let start: TimeInterval
    let end: TimeInterval
    /// O texto da legenda, só em `caption`.
    let text: String?

    var duration: TimeInterval { end - start }
  }

  let intervals: [Interval]
  /// Nomes que apareceram mais de uma vez numa mesma lista de participantes: pessoas distintas
  /// com o mesmo nome, que os sinais não separam.
  let homonyms: Set<String>

  static func key(of name: String) -> String { ReviewNames.fold(name) }

  init(
    signals: [SignalRecord], pauseStarts: [TimeInterval], duration: TimeInterval,
    ownNames: Set<String>, rules: AttributionRules
  ) {
    let ignored = Set((ownNames.union(rules.ownLabels)).map(Self.key(of:)))
    var intervals = Self.speakingIntervals(
      signals, pauseStarts: pauseStarts, duration: duration, ignored: ignored, rules: rules)
    intervals += Self.captionIntervals(signals, ignored: ignored, rules: rules)
    self.intervals = intervals.sorted { ($0.start, $0.end) < ($1.start, $1.end) }
    homonyms = Self.homonyms(in: signals)
  }

  // MARK: speaking

  private enum Event {
    case signal(SignalRecord)
    case pause

    var rank: Int {
      switch self {
      case .signal: 0
      case .pause: 1
      }
    }
  }

  private static func speakingIntervals(
    _ signals: [SignalRecord], pauseStarts: [TimeInterval], duration: TimeInterval,
    ignored: Set<String>, rules: AttributionRules
  ) -> [Interval] {
    var events: [(time: TimeInterval, event: Event)] = signals.compactMap {
      $0.kind == SignalKind.speaking.rawValue ? ($0.timelineAt, .signal($0)) : nil
    }
    events += pauseStarts.map { ($0, .pause) }
    // Estável: o que chegou antes fica antes, e a pausa vem depois dos sinais do mesmo instante.
    let ordered = events.enumerated().sorted {
      ($0.element.time, $0.element.event.rank, $0.offset)
        < ($1.element.time, $1.element.event.rank, $1.offset)
    }.map(\.element)

    var open: [String: (name: String, start: TimeInterval)] = [:]
    var result: [Interval] = []
    func close(_ key: String, at end: TimeInterval) {
      guard let turn = open.removeValue(forKey: key) else { return }
      result.append(speaking(key, turn.name, turn.start, end, rules))
    }

    for (time, event) in ordered {
      switch event {
      case .pause:
        for key in open.keys.sorted() { close(key, at: time) }
      case .signal(let record):
        guard let name = record.name, !name.isEmpty else { continue }
        let key = Self.key(of: name)
        guard !ignored.contains(key) else { continue }
        switch record.state {
        case "start": if open[key] == nil { open[key] = (name, time) }
        case "end": close(key, at: time)
        default: break
        }
      }
    }
    for key in open.keys.sorted() { close(key, at: max(duration, open[key]?.start ?? 0)) }
    return result
  }

  private static func speaking(
    _ key: String, _ name: String, _ start: TimeInterval, _ end: TimeInterval,
    _ rules: AttributionRules
  ) -> Interval {
    let from = max(0, start - rules.speakingDelay)
    return Interval(
      key: key, name: name, kind: .speaking, start: from,
      end: max(from, end - rules.speakingDelay), text: nil)
  }

  // MARK: caption

  private static func captionIntervals(
    _ signals: [SignalRecord], ignored: Set<String>, rules: AttributionRules
  ) -> [Interval] {
    signals.compactMap { record in
      guard record.kind == SignalKind.caption.rawValue, let name = record.name,
        let text = record.text, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
      else { return nil }
      let key = Self.key(of: name)
      guard !ignored.contains(key) else { return nil }
      let end = record.timelineAt - rules.captionDelay
      guard end > 0 else { return nil }
      let reading = Double(text.count) / max(rules.captionCharactersPerSecond, 1)
      return Interval(
        key: key, name: name, kind: .caption, start: max(0, end - reading), end: end, text: text)
    }
  }

  // MARK: participants

  private static func homonyms(in signals: [SignalRecord]) -> Set<String> {
    var result: Set<String> = []
    for record in signals where record.kind == SignalKind.participants.rawValue {
      var counts: [String: Int] = [:]
      for name in record.names ?? [] { counts[key(of: name), default: 0] += 1 }
      for (key, count) in counts where count > 1 { result.insert(key) }
    }
    return result
  }
}
