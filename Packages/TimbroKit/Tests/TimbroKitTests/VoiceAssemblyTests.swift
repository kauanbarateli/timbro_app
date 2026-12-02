import Foundation
import Testing

@testable import TimbroKit

/// A montagem por voz, vista de fora: trechos do motor e turnos do diarizador entram, e o
/// Documento sai com Participante 1, 2 e 3 (especificação, seção 7).
@Suite("Montagem: grupos de voz na faixa remota")
struct VoiceAssemblyTests {
  private func build(
    microphone: [Segment] = [], remote: [Segment], turns: [VoiceTurn]?, remoteName: String? = nil
  ) -> SessionDocument {
    DocumentBuilder.build(
      sessionID: fixedID, title: "Reunião", startedAt: Date(timeIntervalSince1970: 0),
      duration: 120,
      sourceLabel: "Google Meet · Firefox", microphone: microphone, remote: remote, turns: turns,
      microphoneGaps: [], remoteGaps: [], userName: nil, remoteName: remoteName)
  }

  private func turn(_ group: String, _ start: Double, _ end: Double) -> VoiceTurn {
    VoiceTurn(group: group, start: start, end: end)
  }

  private func words(_ pieces: [(String, Double, Double)]) -> [Segment.Word] {
    pieces.map { Segment.Word(start: $0.1, end: $0.2, text: $0.0) }
  }

  // MARK: Atribuição

  @Test("cada trecho vai para o turno com maior sobreposição")
  func maximumOverlapWins() {
    let document = build(
      remote: [
        Segment(start: 1, end: 9, text: "Primeira voz."),
        Segment(start: 11, end: 18, text: "Segunda voz."),
        // Cobre 4 s da primeira voz e 2 s da segunda: fica com a primeira.
        Segment(start: 26, end: 32, text: "Entre as duas."),
      ],
      turns: [turn("A", 0, 10), turn("B", 10, 20), turn("A", 20, 30), turn("B", 30, 40)])
    #expect(
      document.utterances.map(\.speakerID.rawValue) == [
        "participante-1", "participante-2", "participante-1",
      ])
  }

  @Test("os participantes são numerados pela ordem da primeira fala, não pela do diarizador")
  func numberedByFirstSpeech() {
    // O diarizador chamou de "S1" a voz que fala por último.
    let document = build(
      remote: [
        Segment(start: 5, end: 8, text: "Abri a reunião."),
        Segment(start: 20, end: 24, text: "Cheguei agora."),
        Segment(start: 40, end: 44, text: "Voltei."),
      ],
      turns: [turn("S3", 4, 9), turn("S2", 19, 25), turn("S1", 39, 45)])
    #expect(
      document.speakers.map(\.provisionalLabel) == [
        "Você", "Participante 1", "Participante 2", "Participante 3",
      ])
    #expect(
      document.utterances.map(\.speakerID.rawValue) == [
        "participante-1", "participante-2", "participante-3",
      ])
  }

  @Test("a mesma voz é sempre o mesmo participante")
  func sameVoiceSameParticipant() {
    let document = build(
      remote: [
        Segment(start: 2, end: 4, text: "a"), Segment(start: 12, end: 14, text: "b"),
        Segment(start: 22, end: 24, text: "c"), Segment(start: 32, end: 34, text: "d"),
      ],
      turns: [turn("X", 1, 5), turn("Y", 11, 15), turn("X", 21, 25), turn("Y", 31, 35)])
    #expect(
      document.utterances.map(\.speakerID.rawValue) == [
        "participante-1", "participante-2", "participante-1", "participante-2",
      ])
    #expect(document.speakers.count == 3)
  }

  @Test("um grupo sem nenhuma fala transcrita não vira participante")
  func groupWithoutSpeechIsNotAParticipant() {
    let document = build(
      remote: [Segment(start: 2, end: 4, text: "Só eu falei.")],
      turns: [turn("A", 1, 5), turn("B", 50, 60)])
    #expect(document.speakers.map(\.provisionalLabel) == ["Você", "Participante 1"])
  }

  // MARK: União

  @Test("falas seguidas do mesmo falante com menos de 2 s de intervalo se juntam")
  func closeUtterancesMerge() {
    let document = build(
      remote: [
        Segment(start: 1, end: 4, text: "Bom dia."), Segment(start: 5.5, end: 8, text: "Tudo bem?"),
      ],
      turns: [turn("A", 0, 10)])
    #expect(document.utterances.count == 1)
    #expect(document.utterances[0].text == "Bom dia. Tudo bem?")
    #expect(document.utterances[0].start == 1)
    #expect(document.utterances[0].end == 8)
  }

  @Test("com 2 s de intervalo ou mais, não se juntam")
  func distantUtterancesStayApart() {
    let document = build(
      remote: [
        Segment(start: 1, end: 4, text: "Bom dia."), Segment(start: 6, end: 8, text: "Tudo bem?"),
      ],
      turns: [turn("A", 0, 10)])
    #expect(document.utterances.map(\.text) == ["Bom dia.", "Tudo bem?"])
  }

  @Test("outro falante no meio impede a união")
  func anotherSpeakerInBetweenBlocksTheMerge() {
    let document = build(
      microphone: [Segment(start: 4.2, end: 4.8, text: "Uhum.")],
      remote: [
        Segment(start: 1, end: 4, text: "Bom dia."), Segment(start: 5, end: 8, text: "Tudo bem?"),
      ],
      turns: [turn("A", 0, 10)])
    #expect(document.utterances.map(\.text) == ["Bom dia.", "Uhum.", "Tudo bem?"])
  }

  @Test("o que está em dúvida não se mistura com o que não está")
  func uncertainUtterancesDoNotMergeWithCertainOnes() {
    let document = build(
      remote: [
        Segment(start: 1, end: 4, text: "Pode ser."), Segment(start: 4.2, end: 4.8, text: "Sim."),
      ],
      turns: [turn("A", 0, 4), turn("B", 7, 12)])
    #expect(document.utterances.map(\.text) == ["Pode ser.", "Sim."])
    #expect(document.utterances[1].flags == [.uncertainVoice])
  }

  // MARK: Tempo por palavra

  @Test("com tempo por palavra, o trecho é dividido na fronteira entre os turnos")
  func splitAtTheBoundaryWithWordTimes() {
    let segment = Segment(
      start: 8, end: 14, text: "Combinado, eu fecho isso. Pode deixar comigo.",
      words: words([
        ("Combinado,", 8, 9), (" eu", 9, 9.4), (" fecho", 9.4, 10), (" isso.", 10, 10.8),
        (" Pode", 11.2, 12), (" deixar", 12, 13), (" comigo.", 13, 14),
      ]))
    let document = build(remote: [segment], turns: [turn("A", 0, 11), turn("B", 11, 20)])
    #expect(
      document.utterances.map(\.text) == ["Combinado, eu fecho isso.", "Pode deixar comigo."])
    #expect(
      document.utterances.map(\.speakerID.rawValue) == ["participante-1", "participante-2"])
    #expect(document.utterances[0].start == 8)
    #expect(document.utterances[1].end == 14)
    #expect(document.utterances.allSatisfy { $0.flags.isEmpty })
  }

  @Test("palavras que não dão o texto do trecho são ignoradas")
  func mismatchedWordsAreIgnored() {
    let segment = Segment(
      start: 8, end: 14, text: "Combinado, eu fecho isso.",
      words: words([("Outra", 8, 9), (" coisa", 12, 13)]))
    let document = build(remote: [segment], turns: [turn("A", 0, 11), turn("B", 11, 20)])
    #expect(document.utterances.map(\.text) == ["Combinado, eu fecho isso."])
    #expect(document.utterances[0].speakerID == "participante-1")
  }

  // MARK: Casos da prova

  @Test("trecho sem grupo herda o do turno vizinho a até 1 s e vai para a revisão")
  func shortTurnInheritsTheNeighbourGroup() {
    // "Sim." tem 0,6 s, e o diarizador descarta turnos de menos de 1,2 s.
    let document = build(
      remote: [
        Segment(start: 1, end: 5, text: "Posso enviar hoje?"),
        Segment(start: 5.5, end: 6.1, text: "Sim."),
        Segment(start: 10, end: 14, text: "Obrigado."),
      ],
      turns: [turn("A", 0, 5), turn("B", 9, 15)])
    #expect(document.utterances.map(\.text) == ["Posso enviar hoje?", "Sim.", "Obrigado."])
    #expect(
      document.utterances.map(\.speakerID.rawValue) == [
        "participante-1", "participante-1", "participante-2",
      ])
    #expect(document.utterances.map(\.flags) == [[], [.uncertainVoice], []])
  }

  @Test("trecho sem grupo longe de qualquer turno fica com o mais próximo, marcado")
  func farTurnStillGetsTheNearestGroup() {
    let document = build(
      remote: [Segment(start: 20, end: 21, text: "Isso mesmo.")],
      turns: [turn("A", 0, 5), turn("B", 14, 17)])
    #expect(document.utterances.map(\.speakerID.rawValue) == ["participante-1"])
    #expect(document.utterances[0].flags == [.uncertainVoice])
    #expect(document.speakers.count == 2)
  }

  @Test("dois grupos ao mesmo tempo: fica com o de maior sobreposição e marca a sobreposição")
  func simultaneousGroupsAreFlagged() {
    let document = build(
      remote: [Segment(start: 10, end: 20, text: "Todo mundo falando junto.")],
      turns: [turn("A", 8, 19), turn("B", 14, 22)])
    #expect(document.utterances.count == 1)
    #expect(document.utterances[0].speakerID == "participante-1")
    #expect(document.utterances[0].flags == [.overlap])
  }

  @Test("a imprecisão da fronteira entre dois turnos seguidos não conta como sobreposição")
  func touchingTurnsAreNotOverlap() {
    let document = build(
      remote: [Segment(start: 4, end: 10.05, text: "Obrigado, então fechamos.")],
      turns: [turn("A", 0, 10.1), turn("B", 10, 20)])
    #expect(document.utterances[0].speakerID == "participante-1")
    #expect(document.utterances[0].flags.isEmpty)
  }

  @Test("sem tempo por palavra, um trecho que cobre duas vozes seguidas fica em dúvida")
  func straddlingSegmentIsUncertain() {
    let document = build(
      remote: [Segment(start: 6, end: 14, text: "Fechado. Então segue o combinado.")],
      turns: [turn("A", 0, 10), turn("B", 10, 20)])
    #expect(document.utterances[0].speakerID == "participante-1")
    #expect(document.utterances[0].flags == [.uncertainVoice])
  }

  // MARK: Sem diarização

  @Test("sem turnos, toda a faixa remota é Participante 1, sem marcas")
  func noTurnsMeansOneParticipant() {
    for turns: [VoiceTurn]? in [nil, []] {
      let document = build(
        remote: [Segment(start: 1, end: 3, text: "a"), Segment(start: 30, end: 33, text: "b")],
        turns: turns)
      #expect(
        document.utterances.map(\.speakerID.rawValue) == ["participante-1", "participante-1"])
      #expect(document.utterances.allSatisfy { $0.flags.isEmpty })
    }
  }

  // MARK: Chamada individual

  @Test("chamada individual: com um grupo remoto e um nome, o nome vale para todas as falas")
  func individualCallName() {
    let document = build(
      remote: [Segment(start: 1, end: 3, text: "a"), Segment(start: 30, end: 33, text: "b")],
      turns: [turn("A", 0, 5), turn("A", 29, 34)], remoteName: "  Bernardo ")
    #expect(document.speakers.map(\.displayName) == ["Você", "Bernardo"])
    #expect(document.speakers[1].provisionalLabel == "Participante 1")
  }

  @Test("o nome informado não vale quando a diarização achou mais de um grupo remoto")
  func nameIsIgnoredWithSeveralGroups() {
    let document = build(
      remote: [Segment(start: 1, end: 3, text: "a"), Segment(start: 30, end: 33, text: "b")],
      turns: [turn("A", 0, 5), turn("B", 29, 34)], remoteName: "Bernardo")
    #expect(document.speakers.map(\.displayName) == ["Você", "Participante 1", "Participante 2"])
  }

  @Test("sem diarização, o nome informado vale para o Participante 1")
  func nameWithoutDiarization() {
    let document = build(
      remote: [Segment(start: 1, end: 3, text: "a")], turns: nil, remoteName: "Bernardo")
    #expect(document.speakers.map(\.displayName) == ["Você", "Bernardo"])
  }

  @Test("nome em branco é como nenhum nome")
  func blankNameIsNoName() {
    let document = build(
      remote: [Segment(start: 1, end: 3, text: "a")], turns: nil, remoteName: "   ")
    #expect(document.speakers.map(\.displayName) == ["Você", "Participante 1"])
  }

  // MARK: Transcrição bruta

  @Test("a transcrição bruta de antes do tempo por palavra continua legível")
  func rawTranscriptWithoutWordsDecodes() throws {
    let json = Data(#"{"start":1,"end":2,"text":"oi"}"#.utf8)
    let segment = try JSONDecoder().decode(Segment.self, from: json)
    #expect(segment == Segment(start: 1, end: 2, text: "oi"))
    #expect(!String(decoding: try JSONEncoder().encode(segment), as: UTF8.self).contains("words"))
  }

  @Test("o tempo por palavra vai e volta pelo JSON")
  func wordsRoundTrip() throws {
    let segment = Segment(
      start: 1, end: 2, text: "oi você", words: words([("oi", 1, 1.4), (" você", 1.4, 2)]))
    let decoded = try JSONDecoder().decode(
      Segment.self, from: try JSONEncoder().encode(segment))
    #expect(decoded == segment)
  }
}
