import Foundation

@testable import TimbroKit

/// Sinais do `sinais.jsonl` para os testes da atribuição. Cada um nasce do mesmo JSON que o app
/// grava, então o teste lê o que o arquivo de verdade diria.
enum Signals {
  nonisolated(unsafe) private static var counter: Int64 = 0

  private static func record(
    _ kind: String, at timelineAt: TimeInterval, fields: [String: Any]
  ) -> SignalRecord {
    counter += 1
    var object: [String: Any] = [
      "v": 1, "linkId": "6f1d2c3a-8b4e-4f5a-9c7d-0e1f2a3b4c5d", "seq": counter,
      "observedAt": 1_796_144_600_000 + Int64(timelineAt * 1000),
      "receivedAt": 1_796_144_600_000 + Int64(timelineAt * 1000),
      "timelineAt": timelineAt, "kind": kind,
    ]
    object.merge(fields) { $1 }
    let data = try! JSONSerialization.data(withJSONObject: object)
    return try! JSONDecoder().decode(SignalRecord.self, from: data)
  }

  /// O início de uma fala, `at` segundos na linha do tempo.
  static func start(_ name: String, at time: TimeInterval) -> SignalRecord {
    record("speaking", at: time, fields: ["name": name, "state": "start"])
  }

  static func end(_ name: String, at time: TimeInterval) -> SignalRecord {
    record("speaking", at: time, fields: ["name": name, "state": "end"])
  }

  static func caption(_ name: String, _ text: String, at time: TimeInterval) -> SignalRecord {
    record("caption", at: time, fields: ["name": name, "text": text])
  }

  static func participants(_ names: [String], at time: TimeInterval) -> SignalRecord {
    record("participants", at: time, fields: ["names": names])
  }

  /// Um indicador de fala cujo intervalo, depois do atraso padrão de 0,3 s, cobre `from...to`.
  static func speaking(
    _ name: String, from: TimeInterval, to: TimeInterval, delay: TimeInterval = 0.3
  ) -> [SignalRecord] {
    [start(name, at: from + delay), end(name, at: to + delay)]
  }
}

// MARK: Reuniões para os testes

/// Uma fala remota do grupo `group` (1, 2, 3…), de `from` a `to` segundos.
struct Line {
  var group: Int
  var from: TimeInterval
  var to: TimeInterval
  var text = ""
}

func speakerID(_ group: Int) -> SpeakerID { SpeakerID("participante-\(group)") }

/// Um documento com **Você** e um grupo de voz para cada número usado nas falas.
func meeting(
  _ lines: [Line], confirmed: [Int: String] = [:], duration: TimeInterval = 300
) -> SessionDocument {
  let groups = Set(lines.map(\.group)).sorted()
  return SessionDocument(
    sessionID: UUID(uuidString: "7F9C2E1A-3B4D-4C5E-9F60-1A2B3C4D5E6F")!,
    title: "Reunião", startedAt: Date(timeIntervalSince1970: 1_796_144_600), duration: duration,
    sourceLabel: "Google Meet · Firefox",
    speakers: [.you()]
      + groups.map {
        Speaker(
          id: speakerID($0), kind: .voiceGroup($0), provisionalLabel: "Participante \($0)",
          confirmedName: confirmed[$0])
      },
    utterances: lines.enumerated().map { offset, line in
      Utterance(
        start: line.from, end: line.to,
        text: line.text.isEmpty ? "Trecho de fala número \(offset)" : line.text,
        speakerID: speakerID(line.group))
    })
}

/// `count` falas de 4 s do grupo, uma a cada `step` segundos a partir de `first`.
func lines(
  _ group: Int, count: Int, first: TimeInterval = 10, length: TimeInterval = 4,
  step: TimeInterval = 10
) -> [Line] {
  (0..<count).map {
    let from = first + TimeInterval($0) * step
    return Line(group: group, from: from, to: from + length)
  }
}

/// Os indicadores de fala de `name` cobrindo cada uma das falas.
func spoken(by name: String, _ lines: [Line]) -> [SignalRecord] {
  lines.flatMap { Signals.speaking(name, from: $0.from, to: $0.to) }
}
