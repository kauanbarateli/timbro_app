import Foundation
import Testing

@testable import TimbroKit

private func attribute(
  _ document: SessionDocument, _ signals: [SignalRecord], pauses: [TimeInterval] = [],
  own: Set<String> = [], rules: AttributionRules = AttributionRules()
) -> SessionDocument {
  NameAttribution.apply(
    to: document, signals: signals, pauseStarts: pauses, ownNames: own, rules: rules)
}

private func suggestion(_ group: Int, in document: SessionDocument) -> Suggestion? {
  document.speaker(for: speakerID(group))?.suggestion
}

@Suite("Atribuição: sugestão de nomes por grupo")
struct NameAttributionTests {
  // MARK: Voto e limiar

  @Test("evidência clara: o nome é sugerido, aplicado e aparece como nome exibido")
  func clearEvidenceSuggestsAndAppliesTheName() throws {
    let group = lines(1, count: 4)
    let result = attribute(meeting(group), spoken(by: "Ana", group))

    let suggestion = try #require(suggestion(1, in: result))
    #expect(suggestion.name == "Ana")
    #expect(suggestion.votes == 4)
    #expect(suggestion.totalVotes == 4)
    #expect(suggestion.origins == [.speaking])
    #expect(suggestion.isApplied)
    #expect(!suggestion.isAlternative)
    #expect(result.speaker(for: speakerID(1))?.displayName == "Ana")
  }

  @Test("votos em menos de 3 falas distintas não bastam")
  func twoUtterancesAreNotEnough() {
    let group = lines(1, count: 4)
    let result = attribute(meeting(group), spoken(by: "Ana", Array(group.prefix(2))))

    #expect(suggestion(1, in: result) == nil)
    #expect(result.speaker(for: speakerID(1))?.displayName == "Participante 1")
  }

  @Test(
    "o nome precisa de 80% dos votos do grupo",
    arguments: [
      (ana: 3, bruno: 0, suggests: true),
      (ana: 4, bruno: 1, suggests: true),
      (ana: 5, bruno: 1, suggests: true),
      (ana: 3, bruno: 1, suggests: false),
      (ana: 3, bruno: 3, suggests: false),
    ])
  func eightyPercentOfTheVotes(ana: Int, bruno: Int, suggests: Bool) {
    let all = lines(1, count: ana + bruno)
    let signals =
      spoken(by: "Ana", Array(all.prefix(ana)))
      + spoken(by: "Bruno", Array(all.suffix(bruno)))

    let result = attribute(meeting(all), signals)

    #expect((suggestion(1, in: result)?.name == "Ana") == suggests)
  }

  @Test(
    "o nome precisa cobrir 60% da sobreposição com evidências para votar",
    arguments: [
      (ana: 6.0, bruno: 4.0, votes: true),
      (ana: 7.0, bruno: 3.0, votes: true),
      (ana: 5.0, bruno: 5.0, votes: false),
      (ana: 5.5, bruno: 4.5, votes: false),
    ])
  func sixtyPercentCoverage(ana: Double, bruno: Double, votes: Bool) {
    // Três falas de 10 s: o Ana cobre o começo de cada uma, e o Bruno, o resto.
    let all = lines(1, count: 3, length: 10)
    let signals = all.flatMap {
      Signals.speaking("Ana", from: $0.from, to: $0.from + ana)
        + Signals.speaking("Bruno", from: $0.from + ana, to: $0.from + ana + bruno)
    }

    let result = attribute(meeting(all), signals)

    #expect((suggestion(1, in: result)?.name == "Ana") == votes)
  }

  @Test("sobreposição: dois nomes cobrindo a mesma fala se anulam, e ninguém vota")
  func simultaneousSpeakersCancelEachOther() {
    let all = lines(1, count: 4)
    let signals = spoken(by: "Ana", all) + spoken(by: "Bruno", all)

    #expect(suggestion(1, in: attribute(meeting(all), signals)) == nil)
  }

  @Test("sem evidência sobre a fala, ninguém vota")
  func noEvidenceNoVotes() {
    let all = lines(1, count: 4)
    let elsewhere = spoken(by: "Ana", lines(1, count: 4, first: 200))

    #expect(suggestion(1, in: attribute(meeting(all), elsewhere)) == nil)
  }

  // MARK: Falas curtas

  @Test("fala de menos de 1 s não vota; com 1 s, vota")
  func shortUtterancesDoNotVote() {
    let short = lines(1, count: 3, length: 0.9)
    let exact = lines(1, count: 3, length: 1)

    #expect(suggestion(1, in: attribute(meeting(short), spoken(by: "Ana", short))) == nil)
    #expect(suggestion(1, in: attribute(meeting(exact), spoken(by: "Ana", exact)))?.name == "Ana")
  }

  @Test("respostas curtas com outro nome não derrubam a sugestão do grupo")
  func shortAnswersDoNotChangeTheSuggestion() {
    let long = lines(1, count: 3)
    let short = lines(1, count: 5, first: 100, length: 0.6)
    let signals = spoken(by: "Ana", long) + spoken(by: "Bruno", short)

    let result = attribute(meeting(long + short), signals)

    #expect(suggestion(1, in: result)?.name == "Ana")
    #expect(suggestion(1, in: result)?.totalVotes == 3)
  }

  // MARK: Legenda

  /// Uma legenda de 4 s de leitura (56 caracteres) que chega 1,5 s depois do fim da fala.
  private let spokenText = "Bom dia pessoal, vou enviar a primeira versao do plano hoje"

  private func caption(_ name: String, _ line: Line) -> SignalRecord {
    Signals.caption(name, spokenText, at: line.to + 1.5)
  }

  private func captioned(_ group: Int, count: Int, step: TimeInterval = 10) -> [Line] {
    lines(group, count: count, step: step).map {
      var line = $0
      line.text = spokenText
      return line
    }
  }

  @Test("duas falas com a legenda batendo no texto bastam, mesmo sem a terceira")
  func twoCaptionMatchedUtterancesAreEnough() throws {
    // Na reunião real de 02/12 a legenda foi ligada depois de 3 minutos: o grupo tinha só duas
    // falas com legenda, e as duas batiam com o texto.
    let matched = captioned(1, count: 2)
    let document = meeting(matched + lines(1, count: 2, first: 100))
    let result = attribute(document, matched.map { caption("Ana", $0) })

    let suggestion = try #require(suggestion(1, in: result))
    #expect(suggestion.name == "Ana")
    #expect(suggestion.votes == 2)
    #expect(suggestion.isApplied)

    var stricter = AttributionRules()
    stricter.minimumCaptionUtterances = 3
    #expect(
      NameAttribution.apply(
        to: document, signals: matched.map { caption("Ana", $0) }, rules: stricter
      ).speaker(for: speakerID(1))?.suggestion == nil)
  }

  @Test("legenda atrasada: o atraso de 1,5 s põe o intervalo de volta sobre a fala")
  func delayedCaptionStillVotes() throws {
    let group = captioned(1, count: 3)
    let result = attribute(meeting(group), group.map { caption("Ana", $0) })

    let suggestion = try #require(suggestion(1, in: result))
    #expect(suggestion.name == "Ana")
    #expect(suggestion.origins == [.caption])
  }

  @Test("com o atraso errado, o intervalo da legenda cai longe da fala")
  func wrongCaptionDelayMissesTheUtterance() {
    var rules = AttributionRules()
    rules.captionDelay = 8
    let group = captioned(1, count: 3, step: 30)
    let signals = group.map { caption("Ana", $0) }

    #expect(suggestion(1, in: attribute(meeting(group), signals)) != nil)
    #expect(suggestion(1, in: attribute(meeting(group), signals, rules: rules)) == nil)
  }

  @Test("sem o atraso da legenda, ela vaza para a fala seguinte de outro grupo")
  func withoutTheDelayACaptionLeaksIntoTheNextUtterance() {
    // Ana fala nos grupos 1; o grupo 2 responde 0,5 s depois, e a legenda de Ana chega 1,5 s
    // depois do fim da fala dela, já em cima da resposta.
    let ana = captioned(1, count: 3, step: 20)
    let reply = lines(2, count: 3, first: 14.5, step: 20)
    let signals = ana.map { caption("Ana", $0) }
    let document = meeting(ana + reply)

    #expect(suggestion(2, in: attribute(document, signals)) == nil)

    var noDelay = AttributionRules()
    noDelay.captionDelay = 0
    #expect(suggestion(2, in: attribute(document, signals, rules: noDelay))?.name == "Ana")
  }

  @Test("legenda parecida com a fala vale dois votos, e um indicador que discorda não a derruba")
  func similarCaptionIsWorthTwoVotes() {
    // Ana tem a legenda em 3 falas, e Bruno acende o indicador numa quarta.
    let captionedLines = captioned(1, count: 3)
    let other = lines(1, count: 1, first: 100)
    let signals = captionedLines.map { caption("Ana", $0) } + spoken(by: "Bruno", other)
    let document = meeting(captionedLines + other)

    // Com dois votos por legenda, são 6 de 7 (86%). Com um, seriam 3 de 4 (75%).
    #expect(suggestion(1, in: attribute(document, signals))?.name == "Ana")
    var oneVote = AttributionRules()
    oneVote.captionVotes = 1
    #expect(suggestion(1, in: attribute(document, signals, rules: oneVote)) == nil)
  }

  @Test("legenda sem semelhança com a fala vale só pelo tempo: um voto")
  func unrelatedCaptionCountsOnlyByTime() {
    let captionedLines = lines(1, count: 3)
    let other = lines(1, count: 1, first: 100)
    let unrelated = captionedLines.map {
      Signals.caption("Ana", "O orçamento do próximo trimestre fecha na sexta", at: $0.to + 1.5)
    }
    let document = meeting(captionedLines + other)

    // A legenda cobre a fala, então vota uma vez: 3 de 4 (75%) não passam dos 80%.
    #expect(suggestion(1, in: attribute(document, unrelated + spoken(by: "Bruno", other))) == nil)
    #expect(suggestion(1, in: attribute(document, unrelated))?.votes == 3)
  }

  @Test("o indicador e a legenda do mesmo nome numa fala valem dois votos, não três")
  func speakingAndCaptionOfTheSameNameAreNotSummed() throws {
    let both = captioned(1, count: 3)
    let other = lines(1, count: 2, first: 100)
    let signals = spoken(by: "Ana", both) + both.map { caption("Ana", $0) }
    let document = meeting(both + other)

    // Somados seriam 9 de 11 (82%); com o maior dos dois, são 6 de 8 (75%).
    #expect(suggestion(1, in: attribute(document, signals + spoken(by: "Bruno", other))) == nil)

    let alone = try #require(suggestion(1, in: attribute(meeting(both), signals)))
    #expect(alone.origins == [.speaking, .caption])
    #expect(alone.votes == 3)
  }

  @Test(
    "a legenda vence o indicador numa fala disputada, mas a discordância pesa na sugestão",
    arguments: [
      (contested: 1, suggests: true), (contested: 2, suggests: true),
      (contested: 3, suggests: false),
    ])
  func captionBeatsADisagreeingIndicator(contested: Int, suggests: Bool) {
    let group = captioned(1, count: 4)
    let disputed = Array(group.prefix(contested))
    // Nas falas disputadas, Bruno acende o tempo todo e a legenda de Ana cobre só 1,5 s delas: pelo
    // tempo o voto é dele, mas o texto parece com a fala e vale dois votos a Ana.
    let late = disputed.map { Signals.caption("Ana", spokenText, at: $0.to - 2.5 + 1.5) }
    let signals =
      group.dropFirst(contested).map { caption("Ana", $0) } + late + spoken(by: "Bruno", disputed)

    let result = attribute(meeting(group), signals)

    // Ana soma 8 votos. O Bruno soma 1, 2 ou 3: 89%, 80% e 73% dos votos do grupo.
    #expect((suggestion(1, in: result)?.name == "Ana") == suggests)
  }

  @Test("fala com a voz em dúvida não vota")
  func uncertainVoiceDoesNotVote() {
    let all = lines(1, count: 3)
    var document = meeting(all)
    document.utterances[0].flags = [.uncertainVoice]

    #expect(suggestion(1, in: attribute(document, spoken(by: "Ana", all))) == nil)
  }

  // MARK: Você

  @Test("sinais com o seu nome ou com 'Você' não valem para a faixa remota")
  func ownNameIsIgnoredOnTheRemoteTrack() {
    let group = lines(1, count: 4)

    #expect(
      suggestion(1, in: attribute(meeting(group), spoken(by: "Kauan", group), own: ["Kauan"]))
        == nil)
    #expect(suggestion(1, in: attribute(meeting(group), spoken(by: "Você", group))) == nil)
  }

  @Test("as falas e o falante Você não mudam")
  func youAndUtterancesAreUntouched() {
    let group = lines(1, count: 4)
    let document = meeting(group)

    let result = attribute(document, spoken(by: "Ana", group))

    #expect(result.utterances == document.utterances)
    #expect(result.speaker(for: "voce") == document.speaker(for: "voce"))
  }

  // MARK: Um nome por grupo

  @Test(
    "o mesmo nome em dois grupos fica com quem tem mais votos; o outro, com a alternativa fraca")
  func theNameGoesToTheGroupWithMoreVotes() throws {
    let first = lines(1, count: 5)
    let second = lines(2, count: 3, first: 100)
    let signals = spoken(by: "Ana", first) + spoken(by: "Ana", second)

    let result = attribute(meeting(first + second), signals)

    #expect(suggestion(1, in: result)?.isApplied == true)
    #expect(result.speaker(for: speakerID(1))?.displayName == "Ana")
    let weak = try #require(suggestion(2, in: result))
    #expect(weak.name == "Ana")
    #expect(!weak.isApplied)
    #expect(weak.isAlternative)
    #expect(result.speaker(for: speakerID(2))?.displayName == "Participante 2")
  }

  @Test("empate de votos entre dois grupos: nenhum recebe o nome, os dois ficam com a alternativa")
  func tiedGroupsBothGetTheWeakAlternative() {
    let first = lines(1, count: 4)
    let second = lines(2, count: 4, first: 100)
    let signals = spoken(by: "Ana", first) + spoken(by: "Ana", second)

    let result = attribute(meeting(first + second), signals)

    for group in [1, 2] {
      #expect(suggestion(group, in: result)?.isApplied == false)
      #expect(suggestion(group, in: result)?.isAlternative == true)
    }
  }

  @Test("dois grupos com nomes diferentes recebem cada um o seu")
  func differentNamesDifferentGroups() {
    let first = lines(1, count: 4)
    let second = lines(2, count: 4, first: 100)
    let signals = spoken(by: "Ana", first) + spoken(by: "Bruno", second)

    let result = attribute(meeting(first + second), signals)

    #expect(result.speaker(for: speakerID(1))?.displayName == "Ana")
    #expect(result.speaker(for: speakerID(2))?.displayName == "Bruno")
  }

  // MARK: Homônimos

  @Test("homônimos na lista de participantes: o nome aparece como alternativa nos dois grupos")
  func homonymsAreAlternativesNotNames() {
    let first = lines(1, count: 5)
    let second = lines(2, count: 3, first: 100)
    let signals =
      [Signals.participants(["Ana", "Bruno", "Bruno"], at: 2)]
      + spoken(by: "Bruno", first) + spoken(by: "Bruno", second)

    let result = attribute(meeting(first + second), signals)

    for group in [1, 2] {
      #expect(suggestion(group, in: result)?.name == "Bruno")
      #expect(suggestion(group, in: result)?.isApplied == false)
      #expect(suggestion(group, in: result)?.isAlternative == true)
    }
    #expect(result.speaker(for: speakerID(1))?.displayName == "Participante 1")
  }

  @Test("com um homônimo, nem o grupo único recebe o nome sozinho: não se sabe qual dos dois é")
  func homonymNeverAppliesEvenForASingleGroup() {
    let group = lines(1, count: 4)
    let signals = [Signals.participants(["Bruno", "Bruno"], at: 2)] + spoken(by: "Bruno", group)

    let result = attribute(meeting(group), signals)

    #expect(suggestion(1, in: result)?.isApplied == false)
    #expect(result.speaker(for: speakerID(1))?.displayName == "Participante 1")
  }

  // MARK: Chamada individual

  @Test("grupo com nome informado (chamada individual) ignora os sinais")
  func confirmedGroupIsLeftAlone() {
    let group = lines(1, count: 4)

    let result = attribute(meeting(group, confirmed: [1: "Bernardo"]), spoken(by: "Carla", group))

    #expect(suggestion(1, in: result) == nil)
    #expect(result.speaker(for: speakerID(1))?.displayName == "Bernardo")
  }

  // MARK: Pausa

  @Test("um indicador aberto na pausa fecha no começo dela e não vota nas falas de depois")
  func openIndicatorAtPauseDoesNotLeakPastIt() {
    var first = lines(1, count: 2)
    first.append(Line(group: 1, from: 40, to: 44))
    // Depois da pausa, o grupo 2 fala. O Meet não mandou o fim da fala de Ana: sem fechar o
    // indicador na pausa, ele cobriria a reunião inteira, e Ana votaria nas falas do grupo 2.
    let second = lines(2, count: 3, first: 60)
    // Os dois primeiros têm início e fim; o terceiro só tem início, e a pausa começa em 44,3.
    let signals = spoken(by: "Ana", Array(first.prefix(2))) + [Signals.start("Ana", at: 40.3)]
    // Reunião de 100 s: aceso até o fim, o indicador fica abaixo dos 2 minutos que o descartariam
    // de qualquer jeito, e só a pausa impede o vazamento.
    let document = meeting(first + second, duration: 100)

    let result = attribute(document, signals, pauses: [44.3])

    #expect(suggestion(1, in: result)?.votes == 3)
    #expect(suggestion(2, in: result) == nil)
    #expect(suggestion(2, in: attribute(document, signals, pauses: [])) != nil)
  }

  // MARK: Regras

  @Test("o limiar de votos vem das regras")
  func voteShareComesFromTheRules() {
    let all = lines(1, count: 4)
    let signals =
      spoken(by: "Ana", Array(all.prefix(3))) + spoken(by: "Bruno", Array(all.suffix(1)))

    #expect(suggestion(1, in: attribute(meeting(all), signals)) == nil)

    var relaxed = AttributionRules()
    relaxed.voteShare = 0.7
    #expect(suggestion(1, in: attribute(meeting(all), signals, rules: relaxed))?.name == "Ana")
  }

  @Test("o mínimo de falas vem das regras")
  func minimumUtterancesComesFromTheRules() {
    let group = lines(1, count: 2)
    var rules = AttributionRules()
    rules.minimumUtterances = 2

    #expect(
      suggestion(1, in: attribute(meeting(group), spoken(by: "Ana", group), rules: rules))?.name
        == "Ana")
  }

  @Test("sem aplicar ao documento, a sugestão só aparece na revisão")
  func notApplyingKeepsTheSuggestionForTheReview() {
    let group = lines(1, count: 4)
    var rules = AttributionRules()
    rules.appliesToDocument = false

    let result = attribute(meeting(group), spoken(by: "Ana", group), rules: rules)

    #expect(suggestion(1, in: result)?.name == "Ana")
    #expect(suggestion(1, in: result)?.isApplied == false)
    #expect(suggestion(1, in: result)?.isAlternative == false)
    #expect(result.speaker(for: speakerID(1))?.displayName == "Participante 1")
  }

  // MARK: Estabilidade

  @Test("sem sinais, o documento não muda")
  func noSignalsNoChange() {
    let document = meeting(lines(1, count: 4))

    #expect(attribute(document, []) == document)
  }

  @Test("rodar de novo troca a sugestão anterior, sem somar nem deixar resto")
  func applyingAgainReplacesThePreviousSuggestion() {
    let group = lines(1, count: 4)
    let document = meeting(group)

    let once = attribute(document, spoken(by: "Ana", group))
    let twice = attribute(once, spoken(by: "Ana", group))
    let other = attribute(once, spoken(by: "Bruno", group))
    let none = attribute(once, [Signals.participants(["Ana"], at: 1)])

    #expect(twice == once)
    #expect(suggestion(1, in: other)?.name == "Bruno")
    #expect(suggestion(1, in: none) == nil)
  }

  @Test("o nome sugerido guarda a grafia do Meet, mesmo com caixas diferentes entre os sinais")
  func suggestionKeepsTheSpellingOfTheFirstSignal() {
    let group = lines(1, count: 4)
    let signals =
      Signals.speaking("José Lima", from: group[0].from, to: group[0].to)
      + spoken(by: "JOSÉ LIMA", Array(group.dropFirst()))

    #expect(suggestion(1, in: attribute(meeting(group), signals))?.name == "José Lima")
  }
}
