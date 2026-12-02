import Foundation

@testable import TimbroKit

/// Gerador de números pseudoaleatórios com semente: a mesma reunião sai igual em toda execução.
struct SeededRandom: RandomNumberGenerator {
  private var state: UInt64

  init(seed: UInt64) { state = seed &+ 0x9E37_79B9_7F4A_7C15 }

  mutating func next() -> UInt64 {
    state &+= 0x9E37_79B9_7F4A_7C15
    var value = state
    value = (value ^ (value >> 30)) &* 0xBF58_476D_1CE4_E5B9
    value = (value ^ (value >> 27)) &* 0x94D0_49BB_1331_11EB
    return value ^ (value >> 31)
  }

  mutating func chance(_ probability: Double) -> Bool {
    Double.random(in: 0..<1, using: &self) < probability
  }
}

/// Reuniões inventadas para o teste de replay, no formato do roteiro da Prova B: três pessoas
/// remotas, turnos de 8 a 15 s, respostas curtas e um trecho de 3 s com duas pessoas juntas.
///
/// Os números que saem daqui **não são resultado da Prova B**: o ruído (atraso do indicador, queda
/// de eventos, piscadas falsas, legenda cortada, erros da diarização) é inventado. Servem para
/// travar regressão do algoritmo e para exercitar o replay enquanto não há gravação real. O replay
/// real lê a mesma pasta de cenário (`AttributionReplay.load`).
enum SyntheticMeetings {
  struct Condition {
    var name: String
    var speaking = true
    var captions = false
    /// Duas das três pessoas têm o mesmo nome de exibição (B6).
    var homonyms = false
    /// A extensão não enxerga uma das pessoas: nenhum sinal com o nome dela.
    var lostPerson: Int?
    /// Parte das falas que a diarização põe no grupo errado.
    var diarizationErrors = 0.04
    /// Chance, por turno, de o indicador acender por um instante em outra pessoa.
    var blips = 0.12
  }

  static let conditions: [Condition] = [
    Condition(name: "B3 · indicador de fala"),
    Condition(name: "B4 · indicador e legenda", captions: true),
    Condition(name: "B4 · só legenda", speaking: false, captions: true),
    Condition(name: "B6 · nomes iguais", homonyms: true),
    Condition(name: "sinal perdido de uma pessoa", lostPerson: 2),
    Condition(
      name: "diarização ruim", captions: true, diarizationErrors: 0.15, blips: 0.25),
  ]

  /// Quem grava. Os sinais com o nome dele não valem para a faixa remota.
  static let ownName = "Teste Dono"
  private static let people = [
    "Ana Souza", "Bruno Lima", "Carla Dias", "Diego Rocha", "Elisa Prado", "Fábio Alves",
  ]
  private static let words = [
    "orçamento", "prazo", "revisão", "entrega", "versão", "protótipo", "ajuste", "cliente",
    "reunião", "semana", "plano", "etapa", "risco", "meta", "contrato", "proposta", "equipe",
    "relatório", "custo", "agenda", "projeto", "decisão", "teste", "módulo", "fluxo", "tela",
    "dados", "marco", "pauta", "retorno",
  ]
  private static let fillers = ["então", "bom", "certo", "sobre", "para", "com", "que", "da"]

  /// Todas as condições, cada uma com `seeds` reuniões.
  static func all(seeds: Int = 4) -> [ReplayScenario] {
    conditions.enumerated().flatMap { index, condition in
      (0..<seeds).map { scenario(condition, seed: UInt64(index * 100 + $0 + 1)) }
    }
  }

  private struct Turn {
    var person: Int
    var start: TimeInterval
    var end: TimeInterval
    var text: String
    var group: Int
    var isShort = false
    /// A segunda pessoa que fala junto, no trecho de 3 s.
    var overlappedBy: Int?
  }

  static func scenario(_ condition: Condition, seed: UInt64) -> ReplayScenario {
    var rng = SeededRandom(seed: seed)
    var names = Array(people.shuffled(using: &rng).prefix(3))
    if condition.homonyms { names[2] = names[1] }

    let turns = plan(condition, names: names, rng: &rng)
    let duration = (turns.map(\.end).max() ?? 0) + 6

    var signals: [SignalRecord] = [Signals.participants([ownName] + names, at: 2)]
    for turn in turns where condition.lostPerson != turn.person {
      signals += evidence(for: turn, name: names[turn.person], condition, rng: &rng)
    }
    for turn in turns {
      signals += noise(around: turn, names: names, condition, rng: &rng)
    }
    signals.sort { $0.timelineAt < $1.timelineAt }

    let speakers =
      [Speaker.you()]
      + (1...3).map {
        Speaker(
          id: SpeakerID("participante-\($0)"), kind: .voiceGroup($0),
          provisionalLabel: "Participante \($0)")
      }
    let utterances = turns.map { turn in
      var flags: Set<Utterance.Flag> = []
      if turn.isShort, rng.chance(0.5) { flags.insert(.uncertainVoice) }
      if turn.overlappedBy != nil { flags.insert(.overlap) }
      return Utterance(
        start: turn.start, end: turn.end, text: turn.text,
        speakerID: SpeakerID("participante-\(turn.group + 1)"), flags: flags)
    }
    return ReplayScenario(
      name: "\(condition.name) #\(seed)",
      document: SessionDocument(
        sessionID: UUID(uuidString: "7F9C2E1A-3B4D-4C5E-9F60-1A2B3C4D5E6F")!,
        title: "Reunião sintética", startedAt: Date(timeIntervalSince1970: 1_796_144_600),
        duration: duration, sourceLabel: "Google Meet · Firefox", speakers: speakers,
        utterances: utterances),
      signals: signals, ownNames: [ownName],
      truth: Dictionary(
        uniqueKeysWithValues: names.enumerated().map {
          (SpeakerID("participante-\($0.offset + 1)"), $0.element)
        }))
  }

  // MARK: Roteiro

  private static func plan(
    _ condition: Condition, names: [String], rng: inout SeededRandom
  ) -> [Turn] {
    var order = (0..<3).flatMap { person in
      Array(repeating: person, count: Int.random(in: 5...6, using: &rng))
    }
    order.shuffle(using: &rng)

    var turns: [Turn] = []
    var cursor: TimeInterval = 6
    for person in order {
      cursor += TimeInterval.random(in: 0.5...2.5, using: &rng)
      let length = TimeInterval.random(in: 8...15, using: &rng)
      turns.append(
        Turn(
          person: person, start: cursor, end: cursor + length,
          text: sentence(seconds: length, rng: &rng), group: person))
      cursor += length
    }
    // Duas respostas curtas, abaixo de 2 s, depois de turnos de outra pessoa.
    for _ in 0..<2 {
      let after = Int.random(in: 0..<(turns.count - 1), using: &rng)
      let person = (turns[after].person + Int.random(in: 1...2, using: &rng)) % 3
      let start = turns[after].end + 0.1
      let length = TimeInterval.random(in: 0.8...1.8, using: &rng)
      // A resposta cabe na folga que sobra antes do turno seguinte, se houver.
      guard turns[after + 1].start - start > length + 0.2 else { continue }
      turns.append(
        Turn(
          person: person, start: start, end: start + length, text: "Sim, certo.", group: person,
          isShort: true))
    }
    // Um turno em que outra pessoa fala junto por 3 s.
    let overlapped = Int.random(in: 0..<turns.count, using: &rng)
    if !turns[overlapped].isShort {
      turns[overlapped].overlappedBy = (turns[overlapped].person + 1) % 3
    }
    // A diarização erra uma parte das falas: põe no grupo de outra pessoa.
    for index in turns.indices
    where !turns[index].isShort && rng.chance(condition.diarizationErrors) {
      turns[index].group = (turns[index].person + Int.random(in: 1...2, using: &rng)) % 3
    }
    return turns.sorted { $0.start < $1.start }
  }

  private static func sentence(seconds: TimeInterval, rng: inout SeededRandom) -> String {
    var parts: [String] = []
    while parts.joined(separator: " ").count < Int(seconds * 14) {
      parts.append(
        rng.chance(0.3) ? fillers.randomElement(using: &rng)! : words.randomElement(using: &rng)!)
    }
    return parts.joined(separator: " ").capitalized + "."
  }

  // MARK: Sinais

  /// O indicador de fala e a legenda de quem fala no turno, com o ruído do Meet.
  private static func evidence(
    for turn: Turn, name: String, _ condition: Condition, rng: inout SeededRandom
  ) -> [SignalRecord] {
    var signals: [SignalRecord] = []
    if condition.speaking, !rng.chance(0.08) {
      let delay = TimeInterval.random(in: 0.15...0.55, using: &rng)
      if turn.end - turn.start > 6, rng.chance(0.15) {
        // O indicador pisca: apaga por 0,6 s no meio da fala.
        let middle = (turn.start + turn.end) / 2
        signals += Signals.speaking(name, from: turn.start, to: middle, delay: delay)
        signals += Signals.speaking(name, from: middle + 0.6, to: turn.end, delay: delay)
      } else {
        signals += Signals.speaking(name, from: turn.start, to: turn.end, delay: delay)
      }
    }
    if condition.captions, !turn.isShort {
      let words = turn.text.split(separator: " ").map(String.init)
      let chunks = rng.chance(0.5) ? 1 : 2
      let size = max(words.count / chunks, 1)
      for chunk in 0..<chunks {
        let slice = words[(chunk * size)..<(chunk == chunks - 1 ? words.count : (chunk + 1) * size)]
        var text = slice.joined(separator: " ")
        if rng.chance(0.1), let index = text.indices.dropFirst(3).first {
          text.replaceSubrange(index...index, with: "x")
        }
        let spoken = (turn.end - turn.start) * Double(chunk + 1) / Double(chunks)
        let delay = TimeInterval.random(in: 1.2...2.0, using: &rng)
        signals.append(Signals.caption(name, text, at: turn.start + spoken + delay))
      }
    }
    return signals
  }

  /// O que atrapalha: piscadas do indicador em outra pessoa, quem fala junto no trecho de 3 s e o
  /// indicador de quem grava, que a faixa remota ignora.
  private static func noise(
    around turn: Turn, names: [String], _ condition: Condition, rng: inout SeededRandom
  ) -> [SignalRecord] {
    guard condition.speaking else { return [] }
    var signals: [SignalRecord] = []
    if rng.chance(condition.blips), !turn.isShort {
      let other = (turn.person + Int.random(in: 1...2, using: &rng)) % 3
      if other != condition.lostPerson {
        let at = turn.start + TimeInterval.random(in: 1...(turn.end - turn.start - 1), using: &rng)
        signals += Signals.speaking(
          names[other], from: at, to: at + TimeInterval.random(in: 0.4...0.9, using: &rng))
      }
    }
    if let second = turn.overlappedBy, second != condition.lostPerson {
      let middle = (turn.start + turn.end) / 2
      signals += Signals.speaking(names[second], from: middle - 1.5, to: middle + 1.5)
    }
    if rng.chance(0.2) {
      let at = turn.end + 0.2
      signals += Signals.speaking(ownName, from: at, to: at + 0.4)
    }
    return signals
  }
}
