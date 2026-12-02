import Foundation
import Testing

@testable import TimbroKit

private let saoPaulo = TimeZone(identifier: "America/Sao_Paulo")!

/// Os ids das falas, fixos para os testes apontarem para elas.
private func id(_ number: Int) -> UUID {
  UUID(uuidString: "00000000-0000-0000-0000-0000000000\(String(format: "%02d", number))")!
}

private let p1: SpeakerID = "participante-1"
private let p2: SpeakerID = "participante-2"
private let p3: SpeakerID = "participante-3"

/// Uma reunião de 3 participantes remotos, no ponto em que a revisão começa: o Participante 1 tem
/// uma sugestão que passou no limiar (entra no `.md`), o 2 tem uma que não passou (só aparece na
/// revisão), o 3 não tem nenhuma. Uma fala curta ("Sim.") ficou sem voz certa, e outra caiu numa
/// sobreposição.
private func reviewDocument() -> SessionDocument {
  func utterance(
    _ number: Int, _ start: TimeInterval, _ length: TimeInterval = 3, by speaker: SpeakerID,
    _ text: String, flags: Set<Utterance.Flag> = []
  ) -> Utterance {
    Utterance(
      id: id(number), start: start, end: start + length, text: text, speakerID: speaker,
      flags: flags)
  }
  return SessionDocument(
    sessionID: UUID(uuidString: "7F9C2E1A-3B4D-4C5E-9F60-1A2B3C4D5E6F")!,
    title: "Reunião de 01-12-2026 14h03",
    startedAt: Date(timeIntervalSince1970: 1_796_144_602), duration: 65, sourceLabel: "Firefox",
    speakers: [
      .you(),
      Speaker(
        id: p1, kind: .voiceGroup(1), provisionalLabel: "Participante 1",
        suggestion: Suggestion(
          name: "Bernardo", votes: 4, totalVotes: 4, origins: [.caption], isApplied: true)),
      Speaker(
        id: p2, kind: .voiceGroup(2), provisionalLabel: "Participante 2",
        suggestion: Suggestion(
          name: "Carla", votes: 3, totalVotes: 4, origins: [.speaking, .caption])),
      Speaker(id: p3, kind: .voiceGroup(3), provisionalLabel: "Participante 3"),
    ],
    utterances: [
      utterance(1, 2, by: "voce", "Bom dia, vamos começar a reunião."),
      utterance(2, 6, by: p1, "Bom dia! Pode falar, estamos ouvindo."),
      utterance(3, 9, by: "voce", "Preciso falar sobre o orçamento de dezembro."),
      utterance(4, 16, 6.5, by: p2, "Entendido. Vou revisar o orçamento até sexta."),
      utterance(5, 21, by: p3, "Eu mando o prazo amanhã."),
      utterance(6, 24, 0.6, by: p3, "Sim.", flags: [.uncertainVoice]),
      utterance(7, 30, 2, by: p1, "Fechado, então."),
      utterance(8, 35, by: p2, "Mais uma coisa, rapidinho.", flags: [.overlap]),
      utterance(9, 41, by: "voce", "Pronto, é isso. Obrigado!"),
    ])
}

/// Dá um nome a cada grupo de voz.
private func namedGroups(in document: SessionDocument) -> SessionDocument {
  [p1, p2, p3].reduce(document) { Review.rename($1, to: "Alguém \($1.rawValue)", in: $0) }
}

@Suite("Revisão: operações sobre o documento")
struct ReviewOperationTests {
  // MARK: Confirmar

  @Test("confirmar aceita a sugestão: o nome vira o confirmado")
  func confirmAcceptsTheSuggestion() {
    let document = Review.confirm(p2, in: reviewDocument())

    #expect(document.speaker(for: p2)?.confirmedName == "Carla")
    #expect(document.speaker(for: p2)?.displayName == "Carla")
  }

  @Test("confirmar uma sugestão que já entrava no .md a fixa como nome confirmado")
  func confirmPinsAnAppliedSuggestion() {
    let document = Review.confirm(p1, in: reviewDocument())

    #expect(document.speaker(for: p1)?.confirmedName == "Bernardo")
  }

  @Test("sem sugestão não há o que confirmar: o documento não muda")
  func confirmWithoutSuggestionChangesNothing() {
    let original = reviewDocument()

    #expect(Review.confirm(p3, in: original) == original)
  }

  @Test("confirmar não desfaz um nome que a pessoa já escreveu")
  func confirmKeepsTheNameThePersonTyped() {
    var document = Review.rename(p2, to: "Carla Souza", in: reviewDocument())
    document = Review.confirm(p2, in: document)

    #expect(document.speaker(for: p2)?.confirmedName == "Carla Souza")
  }

  // MARK: Renomear

  @Test("renomear grava o nome sem os espaços das pontas")
  func renameTrimsTheName() {
    let document = Review.rename(p3, to: "  Diego  ", in: reviewDocument())

    #expect(document.speaker(for: p3)?.confirmedName == "Diego")
  }

  @Test("a correção manual vence a sugestão, mesmo a que já entrava no .md")
  func manualRenameBeatsTheSuggestion() {
    let document = Review.rename(p1, to: "Bernardo Lima", in: reviewDocument())

    #expect(document.speaker(for: p1)?.displayName == "Bernardo Lima")
    #expect(document.speaker(for: p1)?.suggestion?.name == "Bernardo")
  }

  @Test("nome em branco desfaz a confirmação: volta a sugestão aprovada ou o rótulo provisório")
  func blankNameUndoesTheConfirmation() {
    var document = Review.rename(p1, to: "Bernardo Lima", in: reviewDocument())
    document = Review.rename(p1, to: "   ", in: document)
    document = Review.rename(p2, to: "", in: Review.confirm(p2, in: document))

    #expect(document.speaker(for: p1)?.confirmedName == nil)
    #expect(document.speaker(for: p1)?.displayName == "Bernardo")
    #expect(document.speaker(for: p2)?.displayName == "Participante 2")
  }

  @Test("grupo que não existe: nenhuma operação muda o documento")
  func unknownGroupLeavesTheDocumentAlone() {
    let original = reviewDocument()
    let ghost: SpeakerID = "participante-9"

    #expect(Review.confirm(ghost, in: original) == original)
    #expect(Review.rename(ghost, to: "Alguém", in: original) == original)
    #expect(Review.reassign(id(5), to: ghost, in: original) == original)
    #expect(Review.reassign(UUID(), to: p1, in: original) == original)
  }

  // MARK: Mover uma fala

  @Test("mover uma fala a leva para o outro falante e a marca como corrigida à mão")
  func reassignMovesAnUtterance() throws {
    let original = reviewDocument()
    let document = Review.reassign(id(6), to: p2, in: original)

    let moved = try #require(document.utterances.first { $0.id == id(6) })
    #expect(moved.speakerID == p2)
    #expect(moved.flags == [.reassigned])
    #expect(moved.text == "Sim.")
    #expect(moved.start == 24)
    // Nenhuma outra fala mudou.
    #expect(
      document.utterances.filter { $0.id != id(6) } == original.utterances.filter { $0.id != id(6) }
    )
  }

  @Test("a pessoa decidiu a fala em dúvida: a dúvida some, e a sobreposição continua no texto")
  func reassignResolvesTheDoubtButKeepsTheOverlap() throws {
    let document = Review.reassign(id(8), to: p1, in: reviewDocument())

    let moved = try #require(document.utterances.first { $0.id == id(8) })
    #expect(moved.flags == [.overlap, .reassigned])
  }

  @Test("deixar a fala onde está também é uma decisão: a dúvida some e a fala fica como decidida")
  func keepingAnUtteranceIsADecision() throws {
    let document = Review.reassign(id(6), to: p3, in: reviewDocument())

    let kept = try #require(document.utterances.first { $0.id == id(6) })
    #expect(kept.speakerID == p3)
    #expect(kept.flags == [.reassigned])
  }

  @Test("a fala pode ir para Você, e voltar")
  func reassignToYouAndBack() throws {
    let toYou = Review.reassign(id(5), to: "voce", in: reviewDocument())
    #expect(toYou.utterances.first { $0.id == id(5) }?.speakerID == "voce")

    let back = Review.reassign(id(5), to: p3, in: toYou)
    #expect(back.utterances.first { $0.id == id(5) }?.speakerID == p3)
    #expect(back.utterances.first { $0.id == id(5) }?.flags == [.reassigned])
  }

  // MARK: Salvar

  @Test("salvar a revisão marca o documento como revisado e abre a versão seguinte")
  func finalizingBumpsTheVersion() {
    let document = Review.finalized(reviewDocument())

    #expect(document.reviewed)
    #expect(document.version == 2)
    #expect(Review.finalized(document).version == 3)
  }

  @Test("o grupo que ficou sem falas sai do arquivo; o Você e os grupos com falas ficam")
  func finalizingDropsGroupsTheReviewEmptied() {
    var document = reviewDocument()
    document = Review.reassign(id(2), to: p2, in: document)
    document = Review.reassign(id(7), to: p2, in: document)

    let saved = Review.finalized(document)

    #expect(saved.speakers.map(\.id) == ["voce", p2, p3])
    #expect(Review.groups(in: saved).map(\.id) == [p2, p3])
    // Todas as falas continuam apontando para um falante que existe.
    #expect(saved.utterances.allSatisfy { saved.speaker(for: $0.speakerID) != nil })
  }

  @Test("o Você fica no arquivo mesmo sem falas (a reunião pode ter sido só ouvida)")
  func finalizingKeepsYouWithoutUtterances() {
    var document = reviewDocument()
    document.utterances.removeAll { $0.speakerID == "voce" }

    #expect(Review.finalized(document).speakers.contains { $0.id == "voce" })
  }

  // MARK: Quando há o que revisar

  @Test("rótulo provisório, sugestão não confirmada ou fala marcada pedem revisão")
  func needsReviewReasons() {
    #expect(Review.needsReview(reviewDocument()))

    // Grupos nomeados, mas ainda há falas marcadas.
    #expect(Review.needsReview(namedGroups(in: reviewDocument())))

    // Falas marcadas decididas, mas há um grupo sem nome.
    var decided = Review.reassign(id(6), to: p3, in: reviewDocument())
    decided = Review.reassign(id(8), to: p2, in: decided)
    #expect(Review.needsReview(decided))
  }

  @Test("grupos nomeados e falas marcadas decididas: não há mais o que revisar")
  func everythingDecidedDoesNotAskAgain() {
    var document = namedGroups(in: reviewDocument())
    document = Review.reassign(id(6), to: p3, in: document)
    document = Review.reassign(id(8), to: p2, in: document)

    #expect(!Review.needsReview(document))
    #expect(Review.flaggedUtterances(in: document).isEmpty)
  }

  @Test("só o microfone, ou uma chamada individual já nomeada: não há o que revisar")
  func nothingToReview() {
    let micOnly = SessionDocument(
      sessionID: UUID(), title: "t", startedAt: Date(), duration: 10, sourceLabel: "Microfone",
      speakers: [.you()],
      utterances: [Utterance(start: 1, end: 2, text: "Oi.", speakerID: "voce")])
    let oneToOne = SessionDocument(
      sessionID: UUID(), title: "t", startedAt: Date(), duration: 10, sourceLabel: "WhatsApp",
      speakers: [
        .you(),
        Speaker(
          id: p1, kind: .voiceGroup(1), provisionalLabel: "Participante 1",
          confirmedName: "Bernardo"),
      ],
      utterances: [Utterance(start: 1, end: 2, text: "Oi.", speakerID: p1)])

    #expect(!Review.needsReview(micOnly))
    #expect(!Review.needsReview(oneToOne))
  }

  @Test("depois de salva, a revisão não é oferecida de novo")
  func reviewedDocumentDoesNotAskAgain() {
    #expect(!Review.needsReview(Review.finalized(reviewDocument())))
  }
}

@Suite("Revisão: arquivo antes e depois")
struct ReviewGoldenTests {
  @Test("o Markdown antes da revisão é o arquivo-ouro")
  func beforeMatchesGolden() throws {
    let markdown = MarkdownRenderer.render(reviewDocument(), timeZone: saoPaulo)

    #expect(markdown == (try golden("revisao-antes")))
  }

  @Test("confirmar, renomear e mover uma fala dão o arquivo-ouro depois, na versão 2")
  func afterMatchesGolden() throws {
    var document = reviewDocument()
    document = Review.confirm(p1, in: document)
    document = Review.confirm(p2, in: document)
    document = Review.rename(p3, to: "Diego", in: document)
    document = Review.reassign(id(6), to: p2, in: document)
    document = Review.finalized(document)

    #expect(MarkdownRenderer.render(document, timeZone: saoPaulo) == (try golden("revisao-depois")))
  }

  @Test("dois grupos com o mesmo nome aparecem uma vez só em falantes")
  func sameNameTwiceListsOnce() {
    var document = reviewDocument()
    document = Review.rename(p1, to: "Bernardo", in: document)
    document = Review.rename(p3, to: "Bernardo", in: document)

    let markdown = MarkdownRenderer.render(document, timeZone: saoPaulo)

    #expect(markdown.contains("falantes: [Você, Bernardo, Participante 2]"))
  }
}

@Suite("Revisão: grupos da janela")
struct ReviewGroupTests {
  @Test("a lista traz só os grupos de voz, na ordem de numeração, com o número de falas")
  func groupsListVoiceGroups() {
    let groups = Review.groups(in: reviewDocument())

    #expect(groups.map(\.id) == [p1, p2, p3])
    #expect(groups.map(\.number) == [1, 2, 3])
    #expect(groups.map(\.utteranceCount) == [2, 2, 2])
    #expect(groups.map(\.displayName) == ["Bernardo", "Participante 2", "Participante 3"])
    #expect(groups.map(\.isConfirmed) == [false, false, false])
  }

  @Test("o grupo conta as falas marcadas e aponta a fala mais longa")
  func groupsCountFlaggedAndFindTheLongest() {
    let groups = Review.groups(in: reviewDocument())

    #expect(groups.map(\.flaggedCount) == [0, 1, 1])
    #expect(groups.map(\.longestUtteranceID) == [id(2), id(4), id(5)])
  }

  @Test("mover todas as falas deixa o grupo na lista, com zero falas")
  func emptyGroupStaysListed() {
    var document = reviewDocument()
    document = Review.reassign(id(2), to: p2, in: document)
    document = Review.reassign(id(7), to: p2, in: document)

    let group = Review.groups(in: document).first { $0.id == p1 }
    #expect(group?.utteranceCount == 0)
    #expect(group?.longestUtteranceID == nil)
  }

  @Test("as falas marcadas vêm por ordem de tempo, de qualquer grupo")
  func flaggedUtterancesInOrder() {
    let flagged = Review.flaggedUtterances(in: reviewDocument())

    #expect(flagged.map(\.id) == [id(6), id(8)])
  }

  @Test("a sugestão diz o nome, a origem e quantas falas a sustentam")
  func suggestionDescription() {
    let groups = Review.groups(in: reviewDocument())

    #expect(
      groups[1].suggestionDescription
        == "Sugestão: Carla · orador em destaque e legenda · 3 de 4 falas")
    #expect(groups[0].suggestionDescription == "Sugestão: Bernardo · legenda · 4 de 4 falas")
    #expect(groups[2].suggestionDescription == nil)
  }

  @Test("a alternativa fraca diz que é alternativa e não se aceita com Confirmar")
  func alternativeIsNotConfirmable() {
    var document = reviewDocument()
    document.speakers[2].suggestion?.isAlternative = true

    let group = Review.groups(in: document)[1]

    #expect(
      group.suggestionDescription
        == "Alternativa: Carla · orador em destaque e legenda · 3 de 4 falas")
    #expect(
      group.accessibilityLabel
        == "Grupo 2: Participante 2, 2 falas, alternativa: Carla, 1 fala para conferir")
    #expect(!group.hasConfirmableSuggestion)
    #expect(Review.confirm(p2, in: document) == document)
    // Escolher ou digitar o nome continua valendo.
    #expect(Review.rename(p2, to: "Carla", in: document).speaker(for: p2)?.confirmedName == "Carla")
    #expect(Review.groups(in: reviewDocument())[1].hasConfirmableSuggestion)
  }

  @Test("sugestão já confirmada não é mostrada de novo")
  func confirmedSuggestionIsHidden() {
    let document = Review.confirm(p2, in: reviewDocument())

    #expect(Review.groups(in: document)[1].suggestionDescription == nil)
  }

  @Test("o VoiceOver lê o grupo, o nome e o número de falas")
  func accessibilityLabelReadsGroupNameAndCount() {
    let groups = Review.groups(in: reviewDocument())

    #expect(
      groups[2].accessibilityLabel == "Grupo 3: Participante 3, 2 falas, 1 fala para conferir")
    #expect(
      groups[1].accessibilityLabel
        == "Grupo 2: Participante 2, 2 falas, sugestão: Carla, 1 fala para conferir")
  }

  @Test("o número de falas vai ao singular")
  func accessibilityLabelSingular() {
    var document = reviewDocument()
    document = Review.reassign(id(7), to: p2, in: document)

    let group = Review.groups(in: document)[0]
    #expect(group.accessibilityLabel == "Grupo 1: Bernardo, 1 fala, sugestão não confirmada")
  }
}

@Suite("Revisão: trecho para ouvir")
struct ReviewClipTests {
  private func utterance(start: TimeInterval, length: TimeInterval) -> Utterance {
    Utterance(start: start, end: start + length, text: "x", speakerID: p1)
  }

  @Test("uma fala de 6,5 s toca inteira, com uma folga antes para não cortar a primeira palavra")
  func clipOfALongUtterance() {
    let clip = ReviewClip(for: utterance(start: 16, length: 6.5), trackDuration: nil)

    #expect(abs(clip.start - 15.8) < 0.0001)
    #expect(abs(clip.end - 22.5) < 0.0001)
    #expect(clip.duration >= 5 && clip.duration <= 8)
  }

  @Test("uma fala mais longa que 8 s toca só 8 s")
  func clipIsCappedAtEightSeconds() {
    let clip = ReviewClip(for: utterance(start: 100, length: 30), trackDuration: nil)

    #expect(abs(clip.duration - 8) < 0.0001)
    #expect(abs(clip.start - 99.8) < 0.0001)
  }

  @Test("uma fala curta toca só a fala, sem avançar sobre a voz de outra pessoa")
  func shortUtteranceIsNotExtended() {
    let clip = ReviewClip(for: utterance(start: 21, length: 3), trackDuration: nil)

    #expect(abs(clip.end - 24) < 0.0001)
  }

  @Test("no começo da faixa a folga não vira tempo negativo")
  func clipNeverStartsBeforeZero() {
    let clip = ReviewClip(for: utterance(start: 0.1, length: 6), trackDuration: nil)

    #expect(clip.start == 0)
  }

  @Test("o trecho não passa do fim da faixa")
  func clipEndsWithTheTrack() {
    let clip = ReviewClip(for: utterance(start: 60, length: 9), trackDuration: 62)

    #expect(clip.end == 62)
  }

  @Test("a fala mais longa do grupo é a escolhida, e no empate a primeira")
  func longestUtteranceWinsAndTiesGoToTheFirst() {
    let document = reviewDocument()

    #expect(ReviewClip.utterance(of: p2, in: document)?.id == id(4))
    #expect(ReviewClip.utterance(of: p3, in: document)?.id == id(5))
    // 6,5 s contra 6,5 s: fica a que veio antes.
    var tied = document
    tied.utterances.append(
      Utterance(id: id(20), start: 50, end: 56.5, text: "x", speakerID: p2))
    #expect(ReviewClip.utterance(of: p2, in: tied)?.id == id(4))
    #expect(ReviewClip.utterance(of: "participante-9", in: document) == nil)
  }
}

@Suite("Revisão: autocompletar nomes")
struct ReviewNamesTests {
  private func sinais(_ lists: [[String]]) throws -> URL {
    let url = FileManager.default.temporaryDirectory.appending(
      path: "sinais-\(UUID().uuidString).jsonl")
    let encoder = JSONEncoder()
    let lines = try lists.enumerated().map { index, names -> String in
      let record: [String: Any] = [
        "v": 1, "linkId": "a", "seq": index + 1, "observedAt": 1, "receivedAt": 1,
        "timelineAt": Double(index), "kind": "participants", "names": names,
      ]
      return String(decoding: try JSONSerialization.data(withJSONObject: record), as: UTF8.self)
    }
    _ = encoder
    try (lines.joined(separator: "\n") + "\n").write(to: url, atomically: true, encoding: .utf8)
    return url
  }

  @Test("os participantes vêm do sinais.jsonl, sem repetir e na ordem em que apareceram")
  func participantsFromTheSignalLog() throws {
    let url = try sinais([["Ana", "Bruno", "Bruno"], ["Bruno", "Carla"]])
    defer { try? FileManager.default.removeItem(at: url) }

    #expect(try ReviewNames.participants(inSignalLogAt: url) == ["Ana", "Bruno", "Carla"])
  }

  @Test("o fixture de sinais da reunião de teste")
  func participantsFromTheFixture() throws {
    let url = try #require(
      Bundle.module.url(
        forResource: "sinais-reuniao", withExtension: "jsonl", subdirectory: "Golden"))

    #expect(try ReviewNames.participants(inSignalLogAt: url) == ["Ana Teste", "Bruno Teste"])
  }

  @Test("sem sinais.jsonl a lista é vazia, e não um erro")
  func missingSignalLogIsEmpty() throws {
    let url = FileManager.default.temporaryDirectory.appending(path: "nao-existe.jsonl")

    #expect(try ReviewNames.participants(inSignalLogAt: url) == [])
  }

  @Test("as opções juntam os participantes do Meet e os nomes já usados na sessão")
  func candidatesMergeParticipantsAndSessionNames() {
    var document = reviewDocument()
    document = Review.rename(p3, to: "Diego Alves", in: document)

    let names = ReviewNames.candidates(
      participants: ["Ana", "Bruno"], in: document, forGroup: p1)

    // Os nomes já usados na sessão: o do Participante 3 e as sugestões dos outros grupos.
    #expect(names == ["Ana", "Bruno", "Carla", "Diego Alves"])
  }

  @Test("o seu nome e o do próprio grupo ficam de fora, e nomes iguais entram uma vez")
  func candidatesExcludeYouAndDuplicates() {
    var document = reviewDocument()
    document.speakers[0].confirmedName = "Kauan"

    let names = ReviewNames.candidates(
      participants: ["kauan", "ÁNA", "Ana", "Bernardo", " Bruno "], in: document, forGroup: p1)

    #expect(names == ["ÁNA", "Bruno", "Carla"])
  }

  @Test("o que a pessoa digita filtra as opções sem ligar para acento ou caixa")
  func matchingFiltersByTypedText() {
    let names = ["Ana Teste", "Bruno Teste", "Álvaro", "Joana"]

    #expect(ReviewNames.matching("an", in: names) == ["Ana Teste", "Joana"])
    #expect(ReviewNames.matching("alv", in: names) == ["Álvaro"])
    // Quem começa com o texto vem antes de quem só o contém.
    #expect(ReviewNames.matching("a", in: names) == ["Ana Teste", "Álvaro", "Joana"])
    #expect(ReviewNames.matching("  ", in: names) == names)
    #expect(ReviewNames.matching("zzz", in: names) == [])
  }
}
