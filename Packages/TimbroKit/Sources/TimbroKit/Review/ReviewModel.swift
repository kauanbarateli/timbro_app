import Foundation
import Observation

/// Toca o trecho de um grupo. O app usa `AVAudioPlayer`, que não pede permissão; os testes usam um
/// falso.
@MainActor
public protocol ReviewAudioPlayer: AnyObject {
  /// Chamada quando o trecho acaba sozinho.
  var onFinish: (@MainActor () -> Void)? { get set }
  func play(_ clip: ReviewClip, in track: URL) throws
  func stop()
}

/// O estado da janela de revisão (especificação, seção 10). Guarda o documento que a pessoa está
/// corrigindo, encadeia as operações puras de `Review` e traduz as teclas em chamadas: setas
/// entre grupos, Espaço toca o trecho, Return confirma, ⌘S salva, Esc sai. A janela só liga cada
/// tecla ao método de mesmo nome.
@MainActor
@Observable
public final class ReviewModel {
  /// O documento com as correções feitas até agora.
  public private(set) var document: SessionDocument
  /// O documento como a sessão o entregou, para saber se algo mudou.
  public let original: SessionDocument
  public let remoteTrack: URL?
  public let participants: [String]
  /// Os motores de **Transcrever de novo…** (ticket 43). Vazio, sem o áudio, esconde a ação.
  public let retranscriptionOptions: [RetranscriptionOption]
  /// A escolha do motor está aberta sobre a revisão.
  public private(set) var isChoosingEngine = false

  public private(set) var selectedGroupID: SpeakerID?
  /// O texto do campo de nome do grupo escolhido. Vazio mostra o nome atual como dica.
  public var nameDraft = ""
  public private(set) var isPlaying = false
  /// Por que o trecho não tocou, quando não tocou.
  public private(set) var playbackError: String?
  /// Frase para o VoiceOver anunciar depois de uma correção.
  public private(set) var announcement: String?
  /// Esc ou **Sair sem revisar** com correções por salvar: a janela pergunta antes de descartar.
  public private(set) var isConfirmingLeave = false

  @ObservationIgnored private let player: any ReviewAudioPlayer
  @ObservationIgnored private let onSave: @MainActor (SessionDocument) -> Void
  @ObservationIgnored private let onLeave: @MainActor () -> Void
  @ObservationIgnored private let onRetranscribe:
    @MainActor (RetranscriptionChoice, SessionDocument) -> Void

  public init(
    context: ReviewContext, player: any ReviewAudioPlayer,
    onSave: @escaping @MainActor (SessionDocument) -> Void,
    onLeave: @escaping @MainActor () -> Void,
    onRetranscribe: @escaping @MainActor (RetranscriptionChoice, SessionDocument) -> Void = {
      _, _ in
    }
  ) {
    document = context.document
    original = context.document
    remoteTrack = context.remoteTrack
    participants = context.participants
    retranscriptionOptions = context.retranscription
    self.player = player
    self.onSave = onSave
    self.onLeave = onLeave
    self.onRetranscribe = onRetranscribe
    player.onFinish = { [weak self] in self?.isPlaying = false }
    selectedGroupID = Review.groups(in: context.document).first?.id
    nameDraft = Self.draft(for: document, group: selectedGroupID)
  }

  // MARK: Leitura

  public var groups: [ReviewGroup] { Review.groups(in: document) }

  public var selectedGroup: ReviewGroup? {
    groups.first { $0.id == selectedGroupID }
  }

  /// As falas do grupo escolhido, por ordem de tempo.
  public var selectedUtterances: [Utterance] {
    guard let selectedGroupID else { return [] }
    return document.utterances.filter { $0.speakerID == selectedGroupID }
      .sorted { $0.start < $1.start }
  }

  /// As falas de qualquer grupo que ainda pedem uma decisão.
  public var flaggedUtterances: [Utterance] { Review.flaggedUtterances(in: document) }

  /// Há correção feita, ou um nome digitado e ainda não aplicado.
  public var hasChanges: Bool { document != original || hasPendingName }

  /// O trecho do grupo escolhido, ou `nil` sem fala ou sem faixa para tocar.
  public var selectedClip: ReviewClip? {
    guard remoteTrack != nil, let selectedGroupID,
      let utterance = ReviewClip.utterance(of: selectedGroupID, in: document)
    else { return nil }
    return ReviewClip(for: utterance, trackDuration: nil)
  }

  /// O botão de ouvir fica ligado só com o trecho e a faixa.
  public var canPlay: Bool { selectedClip != nil }

  /// As opções do autocompletar para o nome digitado.
  public var nameOptions: [String] {
    guard let selectedGroupID else { return [] }
    return ReviewNames.matching(
      nameDraft,
      in: ReviewNames.candidates(
        participants: participants, in: document, forGroup: selectedGroupID))
  }

  /// Os falantes para onde uma fala pode ir: todos, menos o dela.
  public func moveTargets(for utterance: Utterance) -> [Speaker] {
    document.speakers.filter { $0.id != utterance.speakerID }
  }

  public func speakerName(for id: SpeakerID) -> String {
    document.speaker(for: id)?.displayName ?? "Participante"
  }

  // MARK: Escolher o grupo (setas)

  public func select(_ id: SpeakerID) {
    guard id != selectedGroupID, groups.contains(where: { $0.id == id }) else { return }
    applyPendingName()
    stopPlayback()
    selectedGroupID = id
    nameDraft = Self.draft(for: document, group: id)
    playbackError = nil
  }

  /// Seta para baixo. Pára no último grupo.
  public func selectNext() { selectGroup(offsetBy: 1) }

  /// Seta para cima. Pára no primeiro grupo.
  public func selectPrevious() { selectGroup(offsetBy: -1) }

  private func selectGroup(offsetBy offset: Int) {
    let ids = groups.map(\.id)
    guard !ids.isEmpty else { return }
    let current = ids.firstIndex { $0 == selectedGroupID } ?? (offset > 0 ? -1 : ids.count)
    select(ids[min(max(current + offset, 0), ids.count - 1)])
  }

  // MARK: Nome (Return)

  /// **Confirmar** (Return): com um nome digitado, ele vale para o grupo; sem, aceita a sugestão.
  public func confirmSelected() {
    guard let selectedGroupID else { return }
    if hasPendingName {
      applyPendingName()
    } else {
      let before = document
      document = Review.confirm(selectedGroupID, in: document)
      if document != before { announceName(of: selectedGroupID) }
    }
    nameDraft = Self.draft(for: document, group: selectedGroupID)
  }

  /// Aplica o que está no campo de nome ao grupo escolhido, se algo foi digitado.
  public func applyPendingName() {
    guard hasPendingName, let selectedGroupID else { return }
    document = Review.rename(selectedGroupID, to: nameDraft, in: document)
    announceName(of: selectedGroupID)
  }

  /// Escolhe uma das opções do autocompletar.
  public func choose(name: String) {
    nameDraft = name
    confirmSelected()
  }

  private var hasPendingName: Bool {
    guard let selectedGroupID else { return false }
    let draft = nameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !draft.isEmpty else { return false }
    return draft != (document.speaker(for: selectedGroupID)?.confirmedName ?? "")
  }

  private static func draft(for document: SessionDocument, group: SpeakerID?) -> String {
    guard let group else { return "" }
    return document.speaker(for: group)?.confirmedName ?? ""
  }

  private func announceName(of group: SpeakerID) {
    guard let speaker = document.speaker(for: group),
      let number = groups.first(where: { $0.id == group })?.number
    else { return }
    announcement = "Grupo \(number) agora é \(speaker.displayName)"
  }

  // MARK: Mover uma fala

  public func move(_ utterance: UUID, to speaker: SpeakerID) {
    let before = document
    document = Review.reassign(utterance, to: speaker, in: document)
    if document != before { announcement = "Fala movida para \(speakerName(for: speaker))" }
  }

  // MARK: Trecho (Espaço)

  /// Espaço: toca o trecho do grupo escolhido, ou pára se já está tocando.
  public func togglePlayback() {
    if isPlaying {
      stopPlayback()
      return
    }
    guard let clip = selectedClip, let remoteTrack else { return }
    playbackError = nil
    do {
      try player.play(clip, in: remoteTrack)
      isPlaying = true
    } catch {
      playbackError = "Não foi possível tocar o trecho."
    }
  }

  public func stopPlayback() {
    guard isPlaying else { return }
    player.stop()
    isPlaying = false
  }

  // MARK: Transcrever de novo (ticket 43)

  /// **Transcrever de novo…**: abre a escolha do motor sobre a revisão.
  public func askRetranscription() {
    guard !retranscriptionOptions.isEmpty else { return }
    stopPlayback()
    isChoosingEngine = true
    announcement = "Escolha o motor para transcrever de novo"
  }

  /// **Voltar** (Esc): fecha a escolha e continua a revisão.
  public func cancelRetranscription() { isChoosingEngine = false }

  /// O motor escolhido. As correções feitas até aqui, o nome ainda digitado inclusive, vão junto:
  /// o texto novo parte delas.
  public func retranscribe(with choice: RetranscriptionChoice) {
    guard retranscriptionOptions.contains(where: { $0.choice == choice }) else { return }
    applyPendingName()
    stopPlayback()
    isChoosingEngine = false
    onRetranscribe(choice, document)
  }

  // MARK: Salvar e sair (⌘S, Esc)

  /// **Salvar revisão** (⌘S): aplica o nome ainda digitado e entrega o documento à sessão, que o
  /// grava como a próxima versão.
  public func save() {
    applyPendingName()
    stopPlayback()
    onSave(document)
  }

  /// **Sair sem revisar** (Esc). Sem correções, sai de uma vez; com elas, pergunta antes.
  public func requestLeave() {
    if hasChanges {
      isConfirmingLeave = true
    } else {
      leave()
    }
  }

  /// Sai e descarta as correções por salvar. O arquivo atual continua como está.
  public func confirmLeave() {
    isConfirmingLeave = false
    leave()
  }

  public func cancelLeave() { isConfirmingLeave = false }

  private func leave() {
    stopPlayback()
    onLeave()
  }
}
