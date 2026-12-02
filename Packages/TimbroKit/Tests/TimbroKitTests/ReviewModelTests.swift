import Foundation
import Testing

@testable import TimbroKit

/// Um tocador que só anota o que lhe pediram.
@MainActor
private final class FakePlayer: ReviewAudioPlayer {
  var onFinish: (@MainActor () -> Void)?
  private(set) var played: [(clip: ReviewClip, track: URL)] = []
  private(set) var stops = 0
  var failure: (any Error)?

  func play(_ clip: ReviewClip, in track: URL) throws {
    if let failure { throw failure }
    played.append((clip, track))
  }
  func stop() { stops += 1 }
}

private struct PlayerFailure: Error {}

private let track = URL(filePath: "/tmp/remota.caf")

private func id(_ number: Int) -> UUID {
  UUID(uuidString: "00000000-0000-0000-0000-0000000000\(String(format: "%02d", number))")!
}

/// Três participantes: o 1 e o 2 com sugestão, o 3 sem, e duas falas em dúvida.
private func document() -> SessionDocument {
  func utterance(
    _ number: Int, _ start: TimeInterval, _ length: TimeInterval = 3, by speaker: SpeakerID,
    flags: Set<Utterance.Flag> = []
  ) -> Utterance {
    Utterance(
      id: id(number), start: start, end: start + length, text: "Fala \(number).",
      speakerID: speaker, flags: flags)
  }
  return SessionDocument(
    sessionID: UUID(), title: "Reunião", startedAt: Date(), duration: 60, sourceLabel: "Firefox",
    speakers: [
      .you(),
      Speaker(
        id: "participante-1", kind: .voiceGroup(1), provisionalLabel: "Participante 1",
        suggestion: Suggestion(name: "Bernardo", votes: 4, totalVotes: 4, origins: [.caption])),
      Speaker(
        id: "participante-2", kind: .voiceGroup(2), provisionalLabel: "Participante 2",
        suggestion: Suggestion(name: "Carla", votes: 3, totalVotes: 4, origins: [.speaking])),
      Speaker(id: "participante-3", kind: .voiceGroup(3), provisionalLabel: "Participante 3"),
    ],
    utterances: [
      utterance(1, 2, by: "voce"),
      utterance(2, 6, 7, by: "participante-1"),
      utterance(3, 16, 5, by: "participante-2"),
      utterance(4, 21, by: "participante-3"),
      utterance(5, 24, 0.6, by: "participante-3", flags: [.uncertainVoice]),
      utterance(6, 35, by: "participante-2", flags: [.overlap]),
    ])
}

@MainActor
@Suite("Janela de revisão: teclado e estado")
struct ReviewModelTests {
  /// O que a sessão recebe, anotado para o teste ler.
  private final class Outcome {
    var saved: [SessionDocument] = []
    var leaves = 0
  }

  private func make(
    remoteTrack: URL? = track, participants: [String] = ["Ana", "Bruno", "Carla"]
  ) -> (ReviewModel, FakePlayer, Outcome) {
    let player = FakePlayer()
    let outcome = Outcome()
    let model = ReviewModel(
      context: ReviewContext(
        document: document(), remoteTrack: remoteTrack, participants: participants),
      player: player, onSave: { outcome.saved.append($0) }, onLeave: { outcome.leaves += 1 })
    return (model, player, outcome)
  }

  // MARK: Setas

  @Test("a janela abre no primeiro grupo")
  func opensOnTheFirstGroup() {
    let (model, _, _) = make()

    #expect(model.selectedGroupID == "participante-1")
    #expect(model.nameDraft == "")
    #expect(model.groups.count == 3)
  }

  @Test("seta para baixo e para cima andam entre os grupos e param nas pontas")
  func arrowsMoveBetweenGroups() {
    let (model, _, _) = make()

    model.selectPrevious()
    #expect(model.selectedGroupID == "participante-1")
    model.selectNext()
    model.selectNext()
    #expect(model.selectedGroupID == "participante-3")
    model.selectNext()
    #expect(model.selectedGroupID == "participante-3")
    model.selectPrevious()
    #expect(model.selectedGroupID == "participante-2")
  }

  @Test("trocar de grupo pára o trecho que está tocando")
  func changingGroupStopsPlayback() {
    let (model, player, _) = make()
    model.togglePlayback()

    model.selectNext()

    #expect(!model.isPlaying)
    #expect(player.stops == 1)
  }

  // MARK: Espaço

  @Test("Espaço toca a fala mais longa do grupo, na faixa remota, e Espaço de novo pára")
  func spaceTogglesTheClip() throws {
    let (model, player, _) = make()

    model.togglePlayback()
    #expect(model.isPlaying)
    let played = try #require(player.played.first)
    #expect(played.track == track)
    // A fala 2, de 7 s, é a mais longa do Participante 1.
    #expect(abs(played.clip.start - 5.8) < 0.0001)
    #expect(abs(played.clip.end - 13) < 0.0001)

    model.togglePlayback()
    #expect(!model.isPlaying)
    #expect(player.stops == 1)
  }

  @Test("quando o trecho acaba sozinho, o botão volta a Ouvir")
  func clipFinishingResetsTheState() {
    let (model, player, _) = make()
    model.togglePlayback()

    player.onFinish?()

    #expect(!model.isPlaying)
  }

  @Test("sem a faixa remota, não há o que tocar")
  func noTrackNoPlayback() {
    let (model, player, _) = make(remoteTrack: nil)

    model.togglePlayback()

    #expect(!model.canPlay)
    #expect(!model.isPlaying)
    #expect(player.played.isEmpty)
  }

  @Test("falha ao tocar vira uma frase e não deixa o botão preso em Tocando")
  func playbackFailureIsReported() {
    let (model, player, _) = make()
    player.failure = PlayerFailure()

    model.togglePlayback()

    #expect(!model.isPlaying)
    #expect(model.playbackError == "Não foi possível tocar o trecho.")
  }

  // MARK: Return

  @Test("Return aceita a sugestão do grupo escolhido")
  func returnConfirmsTheSuggestion() {
    let (model, _, _) = make()

    model.confirmSelected()

    #expect(model.document.speaker(for: "participante-1")?.confirmedName == "Bernardo")
    #expect(model.nameDraft == "Bernardo")
    #expect(model.announcement == "Grupo 1 agora é Bernardo")
  }

  @Test("Return com um nome digitado dá esse nome ao grupo, em vez da sugestão")
  func returnWithTypedNameRenames() {
    let (model, _, _) = make()

    model.nameDraft = "  Bernardo Lima "
    model.confirmSelected()

    #expect(model.document.speaker(for: "participante-1")?.confirmedName == "Bernardo Lima")
  }

  @Test("Return numa alternativa fraca não a aceita: a pessoa escolhe ou digita o nome")
  func returnDoesNotAcceptAnAlternative() {
    var alternative = document()
    alternative.speakers[2].suggestion?.isAlternative = true
    let model = ReviewModel(
      context: ReviewContext(
        document: alternative, remoteTrack: nil, participants: ["Ana", "Bruno", "Carla"]),
      player: FakePlayer(), onSave: { _ in }, onLeave: {})
    model.select("participante-2")

    model.confirmSelected()
    #expect(model.document == model.original)

    // Escolher o nome nas opções vale.
    model.choose(name: "Carla")
    #expect(model.document.speaker(for: "participante-2")?.confirmedName == "Carla")
  }

  @Test("Return num grupo sem sugestão e sem nome digitado não muda nada")
  func returnWithoutSuggestionDoesNothing() {
    let (model, _, _) = make()
    model.select("participante-3")

    model.confirmSelected()

    #expect(model.document == model.original)
    #expect(model.announcement == nil)
  }

  @Test("o nome digitado é aplicado ao trocar de grupo, sem precisar de Return")
  func typedNameIsAppliedWhenLeavingTheGroup() {
    let (model, _, _) = make()

    model.nameDraft = "Bernardo Lima"
    model.selectNext()

    #expect(model.document.speaker(for: "participante-1")?.confirmedName == "Bernardo Lima")
    #expect(model.selectedGroupID == "participante-2")
    #expect(model.nameDraft == "")
  }

  @Test("o campo de nome mostra o nome confirmado ao voltar ao grupo")
  func draftShowsTheConfirmedName() {
    let (model, _, _) = make()
    model.confirmSelected()
    model.selectNext()

    model.selectPrevious()

    #expect(model.nameDraft == "Bernardo")
  }

  // MARK: Autocompletar

  @Test("as opções são os participantes do Meet e os nomes já usados, filtrados pelo que se digita")
  func nameOptionsFollowTheTypedText() {
    let (model, _, _) = make()

    #expect(model.nameOptions == ["Ana", "Bruno", "Carla"])
    model.nameDraft = "br"
    #expect(model.nameOptions == ["Bruno"])
    model.nameDraft = "zz"
    #expect(model.nameOptions.isEmpty)
  }

  @Test("escolher uma opção dá o nome ao grupo")
  func choosingAnOptionRenames() {
    let (model, _, _) = make()

    model.choose(name: "Ana")

    #expect(model.document.speaker(for: "participante-1")?.confirmedName == "Ana")
  }

  // MARK: Mover uma fala

  @Test("mover uma fala a leva para o outro falante e avisa o VoiceOver")
  func movingAnUtterance() {
    let (model, _, _) = make()

    model.move(id(5), to: "participante-2")

    let moved = model.document.utterances.first { $0.id == id(5) }
    #expect(moved?.speakerID == "participante-2")
    #expect(model.announcement == "Fala movida para Participante 2")
    #expect(model.flaggedUtterances.map(\.id) == [id(6)])
  }

  @Test("o menu de mover oferece todos os falantes, menos o da fala")
  func moveTargetsExcludeTheCurrentSpeaker() throws {
    let (model, _, _) = make()
    let utterance = try #require(model.document.utterances.first { $0.id == id(5) })

    #expect(
      model.moveTargets(for: utterance).map(\.id) == ["voce", "participante-1", "participante-2"])
  }

  @Test("as falas do grupo vêm por ordem de tempo")
  func selectedUtterancesAreInOrder() {
    let (model, _, _) = make()
    model.select("participante-2")

    #expect(model.selectedUtterances.map(\.id) == [id(3), id(6)])
  }

  // MARK: ⌘S

  @Test("⌘S entrega o documento corrigido, com o nome ainda digitado, e pára o trecho")
  func saveHandsOverTheDocument() {
    let (model, player, outcome) = make()
    model.confirmSelected()
    model.selectNext()
    model.nameDraft = "Carla Souza"
    model.togglePlayback()

    model.save()

    #expect(outcome.saved.count == 1)
    #expect(outcome.saved[0].speaker(for: "participante-1")?.confirmedName == "Bernardo")
    #expect(outcome.saved[0].speaker(for: "participante-2")?.confirmedName == "Carla Souza")
    #expect(player.stops == 1)
    #expect(outcome.leaves == 0)
  }

  // MARK: Esc

  @Test("Esc sem nenhuma correção sai de uma vez")
  func escapeWithoutChangesLeaves() {
    let (model, _, outcome) = make()

    model.requestLeave()

    #expect(outcome.leaves == 1)
    #expect(!model.isConfirmingLeave)
    #expect(outcome.saved.isEmpty)
  }

  @Test("Esc com correção por salvar pergunta antes, e só sai depois de confirmado")
  func escapeWithChangesAsksFirst() {
    let (model, _, outcome) = make()
    model.confirmSelected()

    model.requestLeave()
    #expect(model.isConfirmingLeave)
    #expect(outcome.leaves == 0)

    model.cancelLeave()
    #expect(!model.isConfirmingLeave)
    #expect(outcome.leaves == 0)

    model.requestLeave()
    model.confirmLeave()
    #expect(outcome.leaves == 1)
    #expect(outcome.saved.isEmpty)
  }

  @Test("um nome digitado e ainda não aplicado também conta como correção por salvar")
  func typedNameCountsAsAChange() {
    let (model, _, outcome) = make()
    model.nameDraft = "Bernardo"

    model.requestLeave()

    #expect(model.isConfirmingLeave)
    #expect(outcome.leaves == 0)
  }

  @Test("sair pára o trecho que estiver tocando")
  func leavingStopsPlayback() {
    let (model, player, _) = make()
    model.togglePlayback()

    model.requestLeave()

    #expect(player.stops == 1)
  }

  // MARK: VoiceOver

  @Test("a lista de grupos traz o rótulo que o VoiceOver lê")
  func groupsCarryAccessibilityLabels() {
    let (model, _, _) = make()

    #expect(
      model.groups.map(\.accessibilityLabel) == [
        "Grupo 1: Participante 1, 1 fala, sugestão: Bernardo",
        "Grupo 2: Participante 2, 2 falas, sugestão: Carla, 1 fala para conferir",
        "Grupo 3: Participante 3, 2 falas, 1 fala para conferir",
      ])
  }

  @Test("um grupo com o nome confirmado diz isso, que o visto da lista não diz a quem ouve")
  func confirmedGroupSaysSo() {
    let (model, _, _) = make()

    model.confirmSelected()

    #expect(model.groups.first?.accessibilityLabel == "Grupo 1: Bernardo, 1 fala, nome confirmado")
  }
}
