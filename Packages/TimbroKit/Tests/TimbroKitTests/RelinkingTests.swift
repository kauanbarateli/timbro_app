import Foundation
import Testing

@testable import TimbroKit

/// O texto de outro motor sobre as mesmas vozes (ticket 43).
@Suite("Religação: texto novo sobre as vozes de antes")
struct RelinkingTests {
  private func speech(_ start: Double, _ end: Double, _ text: String) -> Segment {
    Segment(start: start, end: end, text: text)
  }

  /// Um trecho com o tempo de cada palavra.
  private func timed(_ words: [(Double, Double, String)]) -> Segment {
    Segment(
      start: words[0].0, end: words[words.count - 1].1,
      text: words.map(\.2).joined(separator: " "),
      words: words.enumerated().map { index, word in
        Segment.Word(start: word.0, end: word.1, text: index == 0 ? word.2 : " " + word.2)
      })
  }

  private func turn(_ group: String, _ start: Double, _ end: Double) -> VoiceTurn {
    VoiceTurn(group: group, start: start, end: end)
  }

  private func document(
    microphone: [Segment] = [], remote: [Segment]?, turns: [VoiceTurn]? = nil
  ) -> SessionDocument {
    DocumentBuilder.build(
      sessionID: UUID(), title: "Reunião de 01-12-2026 14h03",
      startedAt: Date(timeIntervalSince1970: 1_796_144_602), duration: 60,
      sourceLabel: "Google Meet · Firefox", microphone: microphone, remote: remote, turns: turns,
      microphoneGaps: [], remoteGaps: [TrackGap(kind: .interruption, start: 40, duration: 5)],
      userName: "Kauan")
  }

  private func named(_ document: SessionDocument, _ names: [String: String]) -> SessionDocument {
    names.reduce(document) { Review.rename(SpeakerID($1.key), to: $1.value, in: $0) }
  }

  private func moved(
    _ text: String, to speaker: SpeakerID, in document: SessionDocument
  ) throws -> SessionDocument {
    let utterance = try #require(document.utterances.first { $0.text == text })
    return Review.reassign(utterance.id, to: speaker, in: document)
  }

  /// "quem: o quê", na ordem do documento.
  private func lines(_ document: SessionDocument) -> [String] {
    document.utterances.map {
      "\(document.speaker(for: $0.speakerID)?.displayName ?? "?"): \($0.text)"
    }
  }

  private let twoVoices = [
    VoiceTurn(group: "S1", start: 0, end: 5), VoiceTurn(group: "S2", start: 10, end: 15),
    VoiceTurn(group: "S1", start: 20, end: 25),
  ]

  @Test("o nome segue a voz, mesmo quando o texto novo muda quem fala primeiro")
  func namesFollowTheVoice() {
    let old = named(
      document(
        remote: [speech(0.5, 4.5, "um"), speech(10.5, 14.5, "dois"), speech(20.5, 24.5, "três")],
        turns: twoVoices),
      ["participante-1": "Ana", "participante-2": "Bruno"])

    // O motor novo perde a primeira fala: pelo número, a voz do Bruno viraria a "Participante 1".
    let new = Relinking.retranscribed(
      old, microphone: [], remote: [speech(10.4, 14.6, "DOIS"), speech(20.4, 24.6, "TRÊS")],
      turns: twoVoices)

    #expect(lines(new) == ["Bruno: DOIS", "Ana: TRÊS"])
    #expect(new.speakers.map(\.displayName) == ["Kauan", "Ana", "Bruno"])
  }

  @Test("o documento sobe a versão, volta a não revisado e guarda o resto")
  func keepsTheRestOfTheDocument() {
    var old = document(
      microphone: [speech(1, 3, "antigo")], remote: [speech(6, 8, "remoto")])
    old.version = 3
    old.reviewed = true

    let new = Relinking.retranscribed(
      old, microphone: [speech(1, 3, "novo")], remote: [speech(6, 8, "REMOTO")], turns: nil)

    #expect(new.version == 4)
    #expect(!new.reviewed)
    #expect(new.sessionID == old.sessionID)
    #expect(new.title == old.title)
    #expect(new.duration == old.duration)
    #expect(new.gaps == old.gaps)
    #expect(new.sourceLabel == "Google Meet · Firefox")
    #expect(lines(new) == ["Kauan: novo", "Participante 1: REMOTO"])
  }

  @Test("a fala movida à mão continua com quem a pessoa escolheu, cortada na palavra")
  func movedUtteranceStaysWhereItWasPut() throws {
    var old = named(
      document(
        remote: [speech(1, 4, "um dois"), speech(6, 9, "três quatro"), speech(21, 25, "cinco")],
        turns: [turn("S1", 0, 10), turn("S2", 20, 30)]),
      ["participante-1": "Ana", "participante-2": "Bruno"])
    old = try moved("três quatro", to: "participante-2", in: old)

    // O motor novo junta as duas falas da primeira voz num trecho só.
    let new = Relinking.retranscribed(
      old, microphone: [],
      remote: [
        timed([(1, 2.5, "um"), (2.5, 4, "dois"), (6, 7.5, "três"), (7.5, 9, "quatro")]),
        speech(21, 25, "CINCO"),
      ],
      turns: [turn("S1", 0, 10), turn("S2", 20, 30)])

    #expect(lines(new) == ["Ana: um dois", "Bruno: três quatro", "Bruno: CINCO"])
    let chosen = try #require(new.utterances.first { $0.text == "três quatro" })
    #expect(chosen.flags == [.reassigned])
  }

  @Test("mover um grupo inteiro para outro junta os dois, mesmo com as bordas dos turnos")
  func movingAWholeGroupMergesIt() throws {
    var old = named(
      document(
        remote: [speech(1, 4, "um"), speech(10.3, 14.6, "dois")],
        turns: [turn("S1", 0, 5), turn("S2", 10, 15)]),
      ["participante-1": "Ana"])
    old = try moved("dois", to: "participante-1", in: old)
    old = Review.finalized(old)

    let new = Relinking.retranscribed(
      old, microphone: [], remote: [speech(1, 4, "UM"), speech(10.1, 14.9, "DOIS")],
      turns: [turn("S1", 0, 5), turn("S2", 10, 15)])

    #expect(lines(new) == ["Ana: UM", "Ana: DOIS"])
    #expect(new.speakers.map(\.displayName) == ["Kauan", "Ana"])
  }

  @Test("um grupo que ficou com uma fala própria continua sendo outro falante")
  func partlyMovedGroupKeepsItsOwnSpeech() throws {
    let turns = [
      turn("S1", 0, 5), turn("S2", 10, 14), turn("S2", 20, 24), turn("S2", 30, 34),
    ]
    var old = named(
      document(
        remote: [
          speech(1, 4, "um"), speech(10, 14, "dois"), speech(20, 24, "três"),
          speech(30, 34, "quatro"),
        ], turns: turns),
      ["participante-1": "Ana", "participante-2": "Bruno"])
    old = try moved("dois", to: "participante-1", in: old)
    old = try moved("três", to: "participante-1", in: old)

    let new = Relinking.retranscribed(
      old, microphone: [],
      remote: [
        speech(1, 4, "UM"), speech(10, 14, "DOIS"), speech(20, 24, "TRÊS"),
        speech(30, 34, "QUATRO"),
      ], turns: turns)

    #expect(lines(new) == ["Ana: UM", "Ana: DOIS", "Ana: TRÊS", "Bruno: QUATRO"])
  }

  @Test("uma voz que só o texto novo ouviu ganha o próximo Participante")
  func unheardVoiceGetsTheNextNumber() {
    let turns = [turn("S1", 0, 5), turn("S2", 20, 25)]
    let old = named(
      document(remote: [speech(1, 4, "um")], turns: turns), ["participante-1": "Ana"])

    let new = Relinking.retranscribed(
      old, microphone: [], remote: [speech(1, 4, "UM"), speech(21, 24, "dois")], turns: turns)

    #expect(lines(new) == ["Ana: UM", "Participante 2: dois"])
  }

  @Test("sem turnos, a faixa remota é uma voz só, com o nome que ela já tinha")
  func withoutTurnsTheRemoteTrackStaysOneVoice() {
    let old = named(document(remote: [speech(1, 4, "um")]), ["participante-1": "Carla"])

    let new = Relinking.retranscribed(
      old, microphone: [], remote: [speech(1, 4, "UM"), speech(30, 33, "DOIS")], turns: nil)

    #expect(lines(new) == ["Carla: UM", "Carla: DOIS"])
  }

  @Test("sem turnos, o que o documento anterior já separava continua separado")
  func withoutTurnsTheOldSpeechesSeparate() {
    let old = named(
      document(
        remote: [speech(0.5, 4.5, "um"), speech(10.5, 14.5, "dois")], turns: twoVoices),
      ["participante-1": "Ana", "participante-2": "Bruno"])

    let new = Relinking.retranscribed(
      old, microphone: [], remote: [speech(0.6, 4.4, "UM"), speech(10.6, 14.4, "DOIS")], turns: nil)

    #expect(lines(new) == ["Ana: UM", "Bruno: DOIS"])
  }

  @Test("vozes separadas só agora: o nome vai para o grupo que mais coincide, e a outra é nova")
  func freshSeparationGivesTheNameToOneGroupOnly() {
    let old = named(
      document(remote: [speech(1, 9, "um"), speech(20, 22, "dois")]),
      ["participante-1": "Carla"])

    let new = Relinking.retranscribed(
      old, microphone: [], remote: [speech(1, 9, "UM"), speech(20, 22, "DOIS")],
      turns: [turn("S1", 0, 10), turn("S2", 19, 23)])

    #expect(lines(new) == ["Carla: UM", "Participante 2: DOIS"])
  }

  @Test("a sugestão do Meet fica no falante, para a atribuição recalcular")
  func suggestionStaysWithTheSpeaker() {
    var old = document(remote: [speech(1, 4, "um")])
    old.speakers[1].suggestion = Suggestion(
      name: "Bruno", votes: 3, totalVotes: 3, origins: [.speaking], isApplied: true)

    let new = Relinking.retranscribed(old, microphone: [], remote: [speech(1, 4, "UM")], turns: nil)

    #expect(lines(new) == ["Bruno: UM"])
  }

  @Test("só o microfone: o texto novo é todo Você")
  func microphoneOnly() {
    let old = document(microphone: [speech(1, 3, "antigo")], remote: nil)

    let new = Relinking.retranscribed(
      old, microphone: [speech(1, 3, "novo"), speech(4, 5, "  ")], remote: nil, turns: nil)

    #expect(lines(new) == ["Kauan: novo"])
    #expect(new.speakers.count == 1)
  }
}
