import Foundation

/// O que falta pedir de uma reunião longa e o que já chegou (ticket 30): os trechos da visão geral,
/// a junção deles e os trechos das falas, numa fila na ordem do documento, em que as metades de um
/// pedido dividido e a junção passam à frente. É só estado: quem faz as chamadas é o
/// `MeetingOrganizer`, várias ao mesmo tempo, e o documento sai na ordem da transcrição, qualquer
/// que seja a ordem das respostas.
struct LongMeetingPlan {
  /// Um trecho da reunião a pedir, ou a junção das visões gerais.
  struct Piece: Sendable {
    enum Kind: Equatable, Sendable { case overview, merge, part }

    let kind: Kind
    /// Onde o trecho fica no documento: `[2]` é o terceiro, `[2, 1]` a primeira metade dele.
    let path: [Int]
    let call: OrganizationCall
    /// As falas do trecho. A junção não tem.
    let lines: ArraySlice<NumberedTranscript.Line>

    func half(_ number: Int, of lines: ArraySlice<NumberedTranscript.Line>) -> Piece {
      Piece(kind: kind, path: path + [number], call: call.half(number), lines: lines)
    }
  }

  /// Um pedido que precisa de uma chamada.
  struct Pending: Sendable {
    let piece: Piece
    let instructions: String
    let input: String
    /// O hash do pedido, com que o que ele trouxer é guardado.
    let key: String
    /// Só nas falas: o assunto que o começo da resposta continua, ou `nil` no começo da reunião.
    /// Vazio quando o trecho anterior ainda não voltou: o título é o dele, posto na montagem.
    var continuing: String? = nil
  }

  /// O que um pedido trouxe, já conferido.
  enum Value: Sendable {
    case overview(OrganizationProgress.Overview)
    case topics([OrganizedMeeting.Topic])
  }

  private typealias Overview = OrganizationProgress.Overview
  private typealias Topic = OrganizedMeeting.Topic

  private let transcript: NumberedTranscript
  /// O que a pessoa pede a mais: entra nos pedidos da visão geral, dos blocos e da junção, nunca
  /// nos das falas.
  private let guidance: OrganizationGuidance
  private let smallestPartCharacters: Int
  /// Com uma chamada de cada vez, cada parte diz o assunto em andamento. Com várias, a anterior
  /// ainda não voltou: nenhuma diz, e o mesmo título em seguida é juntado na montagem.
  private let givesHint: Bool
  private(set) var progress: OrganizationProgress
  private var queue: [Piece]
  /// Os trechos da visão geral que ainda não voltaram.
  private var openOverviews: Int
  private var partials: [(path: [Int], overview: Overview)] = []
  private var overview: Overview?
  private var cleaned: [(path: [Int], topics: [Topic])] = []

  init(
    _ transcript: NumberedTranscript, guidance: OrganizationGuidance = .none, partCharacters: Int,
    overviewCharacters: Int, smallestPartCharacters: Int, givesHint: Bool,
    resuming progress: OrganizationProgress
  ) {
    self.transcript = transcript
    self.guidance = guidance
    self.smallestPartCharacters = smallestPartCharacters
    self.givesHint = givesHint
    self.progress = progress
    // A visão geral numa chamada até o limite; acima dele, uma por bloco.
    var overviews = [
      Piece(kind: .overview, path: [0], call: .overview, lines: transcript.lines[...])
    ]
    if transcript.length > overviewCharacters {
      let blocks = transcript.parts(upTo: overviewCharacters / 2)
      overviews = blocks.enumerated().map { index, lines in
        Piece(
          kind: .overview, path: [index], call: .block(index + 1, of: blocks.count), lines: lines)
      }
    }
    let parts = transcript.parts(upTo: partCharacters)
    queue =
      overviews
      + parts.enumerated().map { index, lines in
        Piece(kind: .part, path: [index], call: .part(index + 1, of: parts.count), lines: lines)
      }
    openOverviews = overviews.count
  }

  // MARK: A fila

  /// O próximo pedido que precisa de uma chamada, ou `nil` se não há um agora. No caminho, o que
  /// está guardado de antes entra no lugar, e o trecho que já tinha ido em metades vai nelas.
  mutating func next() -> Pending? {
    while !queue.isEmpty {
      let piece = queue.removeFirst()
      switch piece.kind {
      case .overview:
        let pending = overviewRequest(piece)
        if let done = progress.overviews?[pending.key] {
          take(done, from: piece)
        } else if !(progress.isSplit(pending.key) && halve(piece)) {
          return pending
        }
      case .merge:
        let input = transcript.input(merging: orderedPartials)
        let instructions = OrganizationInstructions.mergedOverview(guidance)
        let key = OrganizationProgress.key(instructions, input)
        guard let done = progress.overviews?[key] else {
          return Pending(piece: piece, instructions: instructions, input: input, key: key)
        }
        overview = done
      case .part:
        // O que foi guardado com o assunto em andamento vale sem ele, e o contrário: os dois
        // jeitos pedem as mesmas falas.
        let hint = lastTitle(before: piece.path)
        let plain = partRequest(piece, hint: nil)
        let hinted = hint.map { partRequest(piece, hint: $0) }
        var pending = (givesHint ? hinted : nil) ?? plain
        let keys = [pending.key, (givesHint ? plain : hinted)?.key].compactMap(\.self)
        if let done = stored(keys, covering: piece.lines) {
          cleaned.append((piece.path, done))
        } else if !(keys.contains(where: progress.isSplit) && halve(piece)) {
          let isStart = piece.lines.startIndex == transcript.lines.startIndex
          pending.continuing = givesHint ? hint : isStart ? nil : ""
          return pending
        }
      }
    }
    return nil
  }

  private func stored(_ keys: [String], covering lines: ArraySlice<NumberedTranscript.Line>)
    -> [Topic]?
  {
    for key in keys {
      if let topics = progress.topics(for: key, covering: lines) { return topics }
    }
    return nil
  }

  /// O pedido volta para a frente, para ir de novo.
  mutating func requeue(_ pending: Pending) {
    queue.insert(pending.piece, at: 0)
  }

  /// O pedido não passou inteiro: anota que ele vai em metades, que passam à frente. `false` se o
  /// trecho é pequeno demais para ter metades, ou se é a junção.
  mutating func split(_ pending: Pending) -> Bool {
    guard pending.piece.kind != .merge, halve(pending.piece) else { return false }
    progress.splits = (progress.splits ?? []).union([pending.key])
    return true
  }

  private mutating func halve(_ piece: Piece) -> Bool {
    // No menor tamanho não há metades: o pedido passa, ou a organização para nele.
    guard let (first, second) = transcript.halves(of: piece.lines, smallest: smallestPartCharacters)
    else { return false }
    queue.insert(contentsOf: [piece.half(1, of: first), piece.half(2, of: second)], at: 0)
    if piece.kind == .overview { openOverviews += 1 }
    return true
  }

  // MARK: O que chega

  mutating func keep(_ value: Value, for pending: Pending) {
    switch value {
    case .topics(let topics):
      progress.parts[pending.key] = topics
      cleaned.append((pending.piece.path, topics))
    case .overview(let value):
      progress.overviews = (progress.overviews ?? [:]).merging([pending.key: value]) { $1 }
      if pending.piece.kind == .merge {
        overview = value
      } else {
        take(value, from: pending.piece)
      }
    }
  }

  /// As visões gerais parciais juntadas pelo app, no lugar da junção que não passa.
  mutating func joinOverviews(for merge: Pending) {
    keep(.overview(Overview(joining: orderedPartials)), for: merge)
  }

  /// Com todos os trechos da visão geral de volta, ela está pronta, ou falta juntar.
  private mutating func take(_ partial: Overview, from piece: Piece) {
    partials.append((piece.path, partial))
    openOverviews -= 1
    guard openOverviews == 0 else { return }
    if partials.count == 1 {
      overview = partial
    } else {
      queue.insert(Piece(kind: .merge, path: [], call: .merge, lines: []), at: 0)
    }
  }

  // MARK: Pedidos

  private var orderedPartials: [Overview] {
    partials.sorted { $0.path.lexicographicallyPrecedes($1.path) }.map(\.overview)
  }

  private func overviewRequest(_ piece: Piece) -> Pending {
    let isWholeMeeting = piece.call == .overview
    let instructions =
      isWholeMeeting
      ? OrganizationInstructions.overview(guidance)
      : OrganizationInstructions.blockOverview(guidance)
    var notes: [String] = []
    if let block = piece.call.part, let blocks = piece.call.parts {
      notes = ["Bloco \(block) de \(blocks) de uma reunião muito longa."]
    }
    let input = transcript.input(piece.lines, notes: notes)
    return Pending(
      piece: piece, instructions: instructions, input: input,
      key: OrganizationProgress.key(instructions, input))
  }

  private func partRequest(_ piece: Piece, hint: String?) -> Pending {
    var note = "Parte \(piece.call.part ?? 1) de \(piece.call.parts ?? 1) de uma reunião longa."
    if let hint {
      note +=
        " O assunto em andamento é: \(hint). Se a conversa continua nele, use o mesmo título."
    }
    let instructions = OrganizationInstructions.transcriptPart
    let input = transcript.input(piece.lines, notes: [note])
    return Pending(
      piece: piece, instructions: instructions, input: input,
      key: OrganizationProgress.key(instructions, input))
  }

  // MARK: O documento

  /// O resumo e as falas limpas na ordem da transcrição. `nil` enquanto faltar pedido.
  func meeting() -> OrganizedMeeting? {
    guard queue.isEmpty, let overview else { return nil }
    var topics: [Topic] = []
    for piece in orderedCleaned { Self.append(piece.topics, to: &topics) }
    return OrganizedMeeting(
      summary: overview.summary, decisions: overview.decisions, tasks: overview.tasks,
      extras: overview.extras, topics: topics)
  }

  private var orderedCleaned: [(path: [Int], topics: [Topic])] {
    cleaned.sorted { $0.path.lexicographicallyPrecedes($1.path) }
  }

  /// O último assunto com título entre os trechos que vêm antes deste.
  private func lastTitle(before path: [Int]) -> String? {
    orderedCleaned.filter { $0.path.lexicographicallyPrecedes(path) }
      .flatMap(\.topics).last { !$0.title.isEmpty }?.title
  }

  /// Junta os assuntos de um trecho aos anteriores: o mesmo título em seguida é o mesmo assunto, e o
  /// sem título continua o anterior.
  private static func append(_ more: [Topic], to topics: inout [Topic]) {
    for topic in more {
      if let last = topics.indices.last, topic.title.isEmpty || topics[last].title == topic.title {
        topics[last].passages += topic.passages
      } else {
        topics.append(topic)
      }
    }
  }
}
