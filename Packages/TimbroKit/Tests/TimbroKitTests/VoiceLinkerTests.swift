import Foundation
import Testing

@testable import TimbroKit

/// Uma impressão de voz inventada: o eixo da pessoa, com `mix` de um eixo que não é de ninguém.
private func voicePrint(_ person: Int, mix: Float = 0) -> [Float] {
  var vector = [Float](repeating: 0, count: 8)
  vector[person] = 1
  vector[7] = mix
  return vector
}

/// Uma janela da faixa: cada voz com o nome local, a impressão e os turnos, no tempo da faixa.
private func window(
  _ start: Double, _ end: Double, _ voices: [(String, [Float], [(Double, Double)])]
) -> DiarizedWindow {
  DiarizedWindow(
    start: start, end: end,
    turns: voices.flatMap { name, _, turns in
      turns.map { VoiceTurn(group: name, start: $0.0, end: $0.1) }
    }.sorted { $0.start < $1.start },
    voices: voices.map { LocalVoice(group: $0.0, embedding: $0.1) })
}

private func turn(_ group: String, _ start: Double, _ end: Double) -> VoiceTurn {
  VoiceTurn(group: group, start: start, end: end)
}

@Suite("Vozes em janelas: a ligação ao parar")
struct VoiceLinkerTests {
  @Test("as vozes são ligadas pela impressão, e a divisa fica no meio da repetição")
  func linksVoicesAcrossWindows() {
    let turns = VoiceLinker.turns(from: [
      window(
        0, 60,
        [("S1", voicePrint(1), [(2, 10)]), ("S2", voicePrint(0), [(12, 30), (45, 58)])]),
      // Os nomes locais trocam: quem decide é a impressão.
      window(
        40, 100,
        [("S1", voicePrint(0, mix: 0.2), [(45, 58), (70, 80)]), ("S2", voicePrint(1), [(62, 68)])]),
    ])

    #expect(
      turns == [
        turn("S1", 2, 10), turn("S2", 12, 30), turn("S2", 45, 58), turn("S1", 62, 68),
        turn("S2", 70, 80),
      ])
  }

  @Test("o que cada janela ouviu fora da sua metade da repetição não conta")
  func eachWindowOwnsItsSide() {
    let turns = VoiceLinker.turns(from: [
      window(0, 60, [("S1", voicePrint(0), [(10, 20), (42, 46), (52, 60)])]),
      window(40, 100, [("S1", voicePrint(0), [(42, 44), (52, 56)])]),
    ])

    // A divisa é aos 50 s: de antes vale a primeira janela, de depois a segunda.
    #expect(turns == [turn("S1", 10, 20), turn("S1", 42, 46), turn("S1", 52, 56)])
  }

  @Test("quem só aparece depois ganha um grupo novo")
  func aLaterVoiceGetsItsOwnGroup() {
    let turns = VoiceLinker.turns(from: [
      window(0, 60, [("S1", voicePrint(0), [(0, 30)])]),
      window(40, 100, [("S1", voicePrint(0), [(55, 70)]), ("S2", voicePrint(2), [(75, 95)])]),
    ])

    #expect(Set(turns.map(\.group)) == ["S1", "S2"])
    #expect(turns.last == turn("S2", 75, 95))
  }

  @Test(
    "uma voz duvidosa que falou pouco entra na mais parecida; se falou muito, é outra pessoa",
    arguments: [(3.0, 2), (20.0, 3)])
  func shortStrayVoicesDoNotFoundAPerson(seconds: Double, groups: Int) {
    let turns = VoiceLinker.turns(from: [
      window(0, 60, [("S1", voicePrint(0), [(0, 20)]), ("S2", voicePrint(1), [(22, 40)])]),
      // Longe demais da pessoa 0 para o limiar, perto o bastante para uma voz incerta.
      window(40, 100, [("S1", voicePrint(0, mix: 1), [(60, 60 + seconds)])]),
    ])

    #expect(Set(turns.map(\.group)).count == groups)
  }

  @Test("duas vozes que uma janela separou só se juntam se forem muito parecidas")
  func voicesFromTheSameWindowStayApart() {
    // Distância entre as duas impressões: 0,65, abaixo do limiar entre janelas e acima do de uma
    // janela só.
    let close: [Float] = [0.789, 0.614, 0, 0, 0, 0, 0, 0]
    let together = VoiceLinker.turns(from: [
      window(0, 60, [("S1", voicePrint(0), [(0, 20)]), ("S2", close, [(22, 40)])])
    ])
    let apart = VoiceLinker.turns(from: [
      window(0, 60, [("S1", voicePrint(0), [(0, 20)])]),
      window(40, 100, [("S1", close, [(60, 90)])]),
    ])

    #expect(Set(together.map(\.group)).count == 2)
    #expect(Set(apart.map(\.group)).count == 1)
  }

  @Test("uma voz sem impressão não se junta a ninguém")
  func aVoiceWithoutAPrintStaysAlone() {
    let turns = VoiceLinker.turns(from: [
      window(0, 60, [("S1", voicePrint(0), [(0, 20)]), ("S2", [], [(22, 40)])])
    ])

    #expect(turns == [turn("S1", 0, 20), turn("S2", 22, 40)])
  }

  @Test("sem janelas, ou sem fala, não há turnos")
  func nothingHeardGivesNoTurns() {
    #expect(VoiceLinker.turns(from: []).isEmpty)
    #expect(VoiceLinker.turns(from: [window(0, 60, [])]).isEmpty)
  }
}
