import Foundation
import Testing

@testable import TimbroKit

@Suite("Atribuição: intervalos de evidência por nome")
struct NameEvidenceTests {
  private let rules = AttributionRules()

  private func evidence(
    _ signals: [SignalRecord], pauses: [TimeInterval] = [], duration: TimeInterval = 120,
    ignoring own: Set<String> = []
  ) -> NameEvidence {
    NameEvidence(
      signals: signals, pauseStarts: pauses, duration: duration, ownNames: own, rules: rules)
  }

  // MARK: speaking

  @Test("um par início e fim vira um intervalo deslocado pelo atraso do indicador (0,3 s)")
  func speakingPairBecomesAnInterval() {
    let result = evidence([Signals.start("Ana", at: 10), Signals.end("Ana", at: 14)])

    #expect(result.intervals.count == 1)
    #expect(result.intervals[0].name == "Ana")
    #expect(result.intervals[0].kind == .speaking)
    #expect(abs(result.intervals[0].start - 9.7) < 1e-9)
    #expect(abs(result.intervals[0].end - 13.7) < 1e-9)
  }

  @Test("o atraso vem das regras, não do código")
  func delayComesFromTheRules() {
    var custom = AttributionRules()
    custom.speakingDelay = 1
    let result = NameEvidence(
      signals: [Signals.start("Ana", at: 10), Signals.end("Ana", at: 14)], pauseStarts: [],
      duration: 120, ownNames: [], rules: custom)

    #expect(abs(result.intervals[0].start - 9) < 1e-9)
    #expect(abs(result.intervals[0].end - 13) < 1e-9)
  }

  @Test("o início não passa do começo da gravação")
  func intervalNeverStartsBeforeZero() {
    let result = evidence([Signals.start("Ana", at: 0.1), Signals.end("Ana", at: 2)])

    #expect(result.intervals[0].start == 0)
  }

  @Test("um segundo início do mesmo nome, ainda aberto, não reinicia o intervalo")
  func repeatedStartKeepsTheFirst() {
    let result = evidence([
      Signals.start("Ana", at: 10), Signals.start("Ana", at: 12), Signals.end("Ana", at: 14),
    ])

    #expect(result.intervals.count == 1)
    #expect(abs(result.intervals[0].start - 9.7) < 1e-9)
  }

  @Test("um fim sem início é ignorado")
  func endWithoutStartIsIgnored() {
    #expect(evidence([Signals.end("Ana", at: 14)]).intervals.isEmpty)
  }

  @Test("dois nomes falando juntos têm intervalos próprios")
  func twoNamesAtTheSameTime() {
    let result = evidence([
      Signals.start("Ana", at: 10), Signals.start("Bruno", at: 11), Signals.end("Ana", at: 13),
      Signals.end("Bruno", at: 15),
    ])

    #expect(Set(result.intervals.map(\.name)) == ["Ana", "Bruno"])
  }

  @Test("maiúsculas e acentos não separam o mesmo nome")
  func namesCompareWithoutCaseOrAccents() {
    let result = evidence([
      Signals.start("JOSÉ", at: 10), Signals.end("JOSÉ", at: 12),
      Signals.caption("José", "Bom dia a todos, vamos começar.", at: 30),
    ])

    #expect(Set(result.intervals.map(\.key)).count == 1)
  }

  // MARK: Pausas

  @Test("um início aberto na pausa não ganha fim: fecha no começo da pausa")
  func openTurnClosesAtPauseStart() {
    let result = evidence([Signals.start("Ana", at: 30)], pauses: [34])

    #expect(result.intervals.count == 1)
    #expect(abs(result.intervals[0].end - 33.7) < 1e-9)
  }

  @Test("depois da pausa, um novo início abre outro intervalo")
  func newStartAfterPauseOpensAnotherInterval() throws {
    // Sem as pausas, o primeiro sinal depois dela tem o horário do começo da pausa, mais o que
    // passou desde que a gravação voltou.
    let result = evidence(
      [Signals.start("Ana", at: 30), Signals.start("Ana", at: 34.5), Signals.end("Ana", at: 40)],
      pauses: [34])

    try #require(result.intervals.count == 2)
    #expect(abs(result.intervals[0].end - 33.7) < 1e-9)
    #expect(abs(result.intervals[1].start - 34.2) < 1e-9)
    #expect(abs(result.intervals[1].end - 39.7) < 1e-9)
  }

  @Test("um início aberto no fim da gravação fecha na duração")
  func openTurnClosesAtTheEnd() {
    let result = evidence([Signals.start("Ana", at: 100)], duration: 110)

    #expect(abs(result.intervals[0].end - 109.7) < 1e-9)
  }

  // MARK: Legenda

  @Test("a legenda termina no seu horário menos 1,5 s e dura o tempo estimado de leitura")
  func captionIntervalEndsAtTheDelayedTime() {
    // 28 caracteres a 14 por segundo: 2 s.
    let text = String(repeating: "a", count: 28)
    let result = evidence([Signals.caption("Ana", text, at: 20)])

    #expect(result.intervals.count == 1)
    #expect(result.intervals[0].kind == .caption)
    #expect(result.intervals[0].text == text)
    #expect(abs(result.intervals[0].end - 18.5) < 1e-9)
    #expect(abs(result.intervals[0].start - 16.5) < 1e-9)
  }

  @Test("legenda sem texto (captionText desligado) não vira evidência")
  func captionWithoutTextIsIgnored() {
    var json = Signals.caption("Ana", "x", at: 20)
    json.text = nil

    #expect(evidence([json]).intervals.isEmpty)
  }

  // MARK: Você

  @Test("sinais com o seu nome de exibição ficam de fora, com ou sem acento e caixa")
  func ownNameIsIgnored() {
    let result = evidence(
      [
        Signals.start("Kauan", at: 10), Signals.end("Kauan", at: 12),
        Signals.start("Ana", at: 20), Signals.end("Ana", at: 22),
        Signals.caption("kauan", "Bom dia, pessoal. Vamos começar.", at: 40),
      ], ignoring: ["Kauan"])

    #expect(result.intervals.map(\.name) == ["Ana"])
  }

  @Test("o nome completo do Meet que começa pelo nome configurado também é você")
  func fullMeetNameStartingWithTheOwnNameIsIgnored() {
    let result = evidence(
      [
        Signals.start("Kauan Barateli", at: 10), Signals.end("Kauan Barateli", at: 12),
        Signals.start("Kauana Souza", at: 20), Signals.end("Kauana Souza", at: 22),
      ], ignoring: ["Kauan"])

    // "Kauana" não é "Kauan": só a palavra inteira conta.
    #expect(result.intervals.map(\.name) == ["Kauana Souza"])
  }

  // MARK: Indicador que não é fala (reunião real de 02/12)

  @Test("três nomes ou mais que acendem e apagam no mesmo instante não são fala")
  func synchronizedIndicatorsAreDropped() {
    let names = ["Ana", "Bruno", "Carla", "Davi"]
    let result = evidence(
      names.enumerated().map { Signals.start($1, at: 10 + Double($0) * 0.001) }
        + names.enumerated().map { Signals.end($1, at: 14 + Double($0) * 0.001) }
        + [Signals.start("Ana", at: 30), Signals.end("Ana", at: 33)])

    #expect(result.intervals.map(\.name) == ["Ana"])
    #expect(abs(result.intervals[0].start - 29.7) < 1e-9)
  }

  @Test("duas pessoas falando ao mesmo tempo continuam valendo")
  func twoSimultaneousSpeakersAreKept() {
    let result = evidence([
      Signals.start("Ana", at: 10), Signals.start("Bruno", at: 10.01),
      Signals.end("Ana", at: 14), Signals.end("Bruno", at: 14.01),
    ])

    #expect(result.intervals.map(\.name).sorted() == ["Ana", "Bruno"])
  }

  @Test("um indicador aceso por mais de 2 minutos não é fala, com ou sem fim")
  func indicatorLitTooLongIsDropped() {
    let result = evidence(
      [
        Signals.start("Ana", at: 5),
        Signals.start("Bruno", at: 10), Signals.end("Bruno", at: 200),
        Signals.start("Carla", at: 20), Signals.end("Carla", at: 80),
      ], duration: 600)

    #expect(result.intervals.map(\.name) == ["Carla"])
  }

  // MARK: Homônimos

  @Test("o mesmo nome duas vezes numa lista de participantes são duas pessoas")
  func duplicatedParticipantIsAHomonym() {
    let result = evidence([Signals.participants(["Ana", "Bruno", "Bruno"], at: 2)])

    #expect(result.homonyms == [NameEvidence.key(of: "Bruno")])
  }

  @Test("uma lista sem repetição não tem homônimo; basta uma lista com repetição")
  func homonymInAnyList() {
    let result = evidence([
      Signals.participants(["Ana", "Bruno"], at: 2),
      Signals.participants(["Ana", "Bruno", "ana"], at: 50),
    ])

    #expect(result.homonyms == [NameEvidence.key(of: "Ana")])
  }

  @Test("sem listas de participantes, não há homônimo")
  func noParticipantsNoHomonyms() {
    #expect(evidence([Signals.start("Ana", at: 1)]).homonyms.isEmpty)
  }
}
