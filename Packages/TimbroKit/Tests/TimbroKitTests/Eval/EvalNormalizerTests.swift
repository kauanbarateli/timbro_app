import Foundation
import Testing

@testable import TimbroKit

/// A régua da avaliação (ticket 36): duas escritas da mesma fala têm de virar as mesmas palavras.
/// Roda no `make test`, sem modelo nenhum.
@Suite("Avaliação: normalização em pt-BR")
struct EvalNormalizerTests {
  private func words(_ text: String) -> [String] { EvalNormalizer.words(text) }

  @Test("maiúsculas e pontuação não contam, os acentos contam")
  func caseAndPunctuation() {
    #expect(words("Bom dia, PESSOAL! Até terça.") == ["bom", "dia", "pessoal", "até", "terça"])
    #expect(words("segunda-feira") == ["segunda", "feira"])
    #expect(words("e") != words("é a"))
  }

  @Test(
    "número por extenso e em dígitos dão o mesmo",
    arguments: [
      ("duzentos e cinquenta mil reais", "R$ 250.000"),
      ("duzentos e cinquenta mil reais", "250 mil reais"),
      ("oitenta e sete mil e quinhentos reais", "R$ 87.500,00"),
      ("trinta e cinco por cento", "35%"),
      ("vinte e três de março de dois mil e vinte e sete", "23 de março de 2027"),
      ("às catorze horas", "às 14h"),
      ("às catorze horas", "às 14h00"),
      ("catorze e trinta", "14h30"),
      ("doze mil trezentos e quarenta", "12.340"),
      ("nove mil e oitocentos", "9.800"),
      ("um milhão e duzentos mil reais", "R$ 1.200.000"),
      ("um milhão e duzentos mil reais", "1 milhão e 200 mil reais"),
      ("dois vírgula cinco por cento", "2,5%"),
      ("três ponto dois", "3.2"),
      ("quatro mil quinhentos e setenta e oito reais", "R$4.578"),
      ("primeiro de julho", "1º de julho"),
      ("quatrocentos milissegundos", "400 ms"),
      ("cento e cinquenta", "150"),
      ("quarenta e duas licenças", "42 licenças"),
      ("quatorze", "catorze"),
    ])
  func numbers(spoken: String, written: String) {
    #expect(words(spoken) == words(written), "\(words(spoken)) contra \(words(written))")
  }

  @Test("números diferentes continuam diferentes")
  func differentNumbers() {
    #expect(words("dois e três") == ["2", "e", "3"])
    #expect(words("vinte e três") == ["23"])
    #expect(words("cinco mil") != words("cinco"))
    #expect(words("catorze e trinta") == ["14", "e", "30"])
  }

  @Test("um e uma como artigo ficam como palavra")
  func articleOne() {
    #expect(words("mando um aviso") == ["mando", "um", "aviso"])
    #expect(words("uma lista") == ["uma", "lista"])
    #expect(words("1 aviso") == ["um", "aviso"])
    #expect(words("vinte e um") == ["21"])
    #expect(words("mil") == ["1000"])
  }

  @Test("palavras de preenchimento saem, dos dois lados")
  func fillers() {
    #expect(words("Hum, é, tipo, ah, né? Pode ser.") == ["pode", "ser"])
    #expect(words("isso é importante") == ["isso", "importante"])
  }

  @Test("as palavras dos termos não passam pela régua dos números")
  func plainWords() {
    #expect(EvalNormalizer.plainWords("O Zéfiro, é um!") == ["o", "zéfiro", "é", "um"])
  }
}

@Suite("Avaliação: pontuação")
struct EvalScoringTests {
  @Test("WER conta troca, falta e sobra")
  func wordErrorRate() {
    let score = EvalWER.score(reference: "um dois três quatro", hypothesis: "um dois quatro cinco")
    #expect(score.referenceWords == 4)
    #expect(score.errors == 2)
    #expect(EvalWER.score(reference: "", hypothesis: "").rate == 0)
    #expect(EvalWER.score(reference: "", hypothesis: "olá").insertions == 1)
  }

  @Test("os termos contam por palavra, e o que sobra é falso positivo")
  func terms() {
    var tally = EvalTermTally()
    tally.add(
      reference: "O Rennan Queiroga abriu o Auralink. Auralink de novo.",
      hypothesis: "O Renan Queiroga abriu o Auralink e o Solstra.",
      terms: ["Auralink", "Rennan Queiroga"], list: ["Auralink", "Rennan Queiroga", "Solstra"])
    #expect(tally.spoken == 4)
    #expect(tally.hits == 2)
    #expect(tally.excess == 1)
  }

  @Test("sem contar acento, o termo sem acento vale")
  func accentsAreStrictByDefault() {
    var tally = EvalTermTally()
    tally.add(
      reference: "A Thaís chegou", hypothesis: "A Thais chegou", terms: ["Thaís"], list: ["Thaís"])
    #expect(tally.hits == 0)
    #expect(tally.hitsIgnoringAccents == 1)
    #expect(tally.excess == 0)
  }

  private func turn(_ who: String, _ track: EvalTrack, _ start: Double, _ end: Double) -> EvalTurn {
    EvalTurn(quem: who, faixa: track, inicio: start, fim: end, texto: "")
  }

  private func document(_ utterances: [(String, Double, Double)]) -> SessionDocument {
    SessionDocument(
      sessionID: UUID(), title: "t", startedAt: .distantPast, duration: 100, sourceLabel: "x",
      speakers: [],
      utterances: utterances.map {
        Utterance(start: $0.1, end: $0.2, text: "x", speakerID: SpeakerID($0.0))
      })
  }

  @Test("cada fala vale a faixa e a voz, com os participantes casados um a um")
  func speakers() {
    let truth = [
      turn("voce", .microphone, 0, 4), turn("ana", .meeting, 5, 9), turn("bia", .meeting, 10, 14),
      turn("ana", .meeting, 15, 19),
    ]
    let result = EvalSpeakerScore(
      truth: truth,
      document: document([
        ("voce", 0, 4), ("participante-2", 5, 9), ("participante-1", 10, 14),
        ("participante-1", 15, 19),
      ]))
    #expect(result.turns == 4)
    #expect(result.rightTrack == 4)
    #expect(result.rightVoice == 3)
  }

  @Test("na fala dupla, quem fala junto não conta contra")
  func doubleTalk() {
    let truth = [turn("ana", .meeting, 0, 6), turn("voce", .microphone, 4, 10)]
    let result = EvalSpeakerScore(
      truth: truth, document: document([("participante-1", 0, 6), ("voce", 4, 10)]))
    #expect(result.rightVoice == 2)
  }

  @Test("fala sem nada no documento é erro")
  func missingSpeech() {
    let result = EvalSpeakerScore(
      truth: [turn("voce", .microphone, 0, 4)], document: document([]))
    #expect(result.rightTrack == 0 && result.rightVoice == 0)
  }
}
