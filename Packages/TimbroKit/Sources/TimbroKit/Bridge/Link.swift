import Foundation
import Observation
import os

/// Quem conversa com o app pela ponte. Cada processo `timbro-bridge` aberto pelo navegador é uma
/// conexão.
public struct ConnectionID: Hashable, Sendable, ExpressibleByIntegerLiteral {
  public let rawValue: Int

  public init(_ rawValue: Int) { self.rawValue = rawValue }
  public init(integerLiteral value: Int) { self.rawValue = value }
}

/// Uma mensagem do app e o destino dela: uma conexão, ou todas (`to == nil`).
public struct Outbound: Equatable, Sendable {
  public var message: AppMessage
  public var to: ConnectionID?

  public init(_ message: AppMessage, to: ConnectionID? = nil) {
    self.message = message
    self.to = to
  }
}

/// Por que o app descartou uma mensagem ou um sinal. Vai ao log e aos testes, nunca à extensão.
public enum DropReason: String, Equatable, Sendable {
  case version
  case malformed
  case noSession = "no_session"
  case linkMismatch = "link_mismatch"
  case sessionMismatch = "session_mismatch"
  case seqNotIncreasing = "seq_not_increasing"
  case paused
  case inPause = "in_pause"
  case invalidName = "invalid_name"
  case rateLimited = "rate_limited"
}

/// Um sinal que passou pelas regras 3 a 7, já normalizado, com o `receivedAt` e o `timelineAt`.
public struct AcceptedSignal: Equatable, Sendable {
  public enum Payload: Equatable, Sendable {
    case speaking(name: String, state: SpeakingState)
    case caption(name: String, text: String?)
    case participants(names: [String])

    /// `speaking`, `caption` ou `participants`, como no contrato.
    var kind: String {
      switch self {
      case .speaking: "speaking"
      case .caption: "caption"
      case .participants: "participants"
      }
    }

    /// Quem ou quantos o sinal cita, para o log privado. Nunca o texto da legenda.
    var subject: String {
      switch self {
      case .speaking(let name, _), .caption(let name, _): name
      case .participants(let names): "\(names.count) nomes"
      }
    }
  }

  public var seq: Int64
  /// `Date.now()` na página, em milissegundos desde 1970.
  public var observedAt: Int64
  /// Quando o app recebeu, em milissegundos desde 1970.
  public var receivedAt: Int64
  /// Segundos na linha do tempo da gravação, sem contar as pausas (seção 8.4).
  public var timelineAt: Double
  public var payload: Payload
}

public struct LinkOutcome: Equatable, Sendable {
  public var replies: [Outbound] = []
  public var accepted: [AcceptedSignal] = []
  public var dropped: DropReason?
}

/// O vínculo entre uma aba do Meet e a sessão ativa (seção 8.3 e P1 a P12 do `Protocol/README.md`).
///
/// Existe no máximo um por sessão. O `Link` sabe da sessão só o que o contrato precisa: a fase, o
/// id, o início e as pausas. A `Session` avisa das mudanças por `sessionDidChange`; as respostas
/// que o app dá por conta própria (`status`, `collect`, `link.revoked`) saem por `send`.
@MainActor
@Observable
public final class Link {
  /// O que o painel mostra: há uma aba vinculada e a extensão que a vinculou está conectada.
  public enum Presence: Equatable, Sendable {
    case none
    /// `nil` quando a extensão não disse qual é o navegador.
    case linked(BrowserKind?)
  }

  public private(set) var presence: Presence = .none

  /// Se há uma extensão ligada à ponte, com ou sem aba vinculada. Configurações › Integrações a
  /// mostra; o painel de gravação não depende dela.
  public enum Connection: Equatable, Sendable {
    case none
    /// `nil` quando a extensão não disse qual é o navegador.
    case connected(BrowserKind?)
  }

  public private(set) var connection: Connection = .none
  /// Os sinais aceitos na sessão, na ordem. O destino definitivo é do ticket 13.
  public private(set) var signals: [AcceptedSignal] = []
  /// `captionText` do `link.ack` (Q3): se o texto das legendas segue para o app.
  public var captionText: Bool

  /// Para onde vão as mensagens que o app envia sem que a extensão tenha perguntado.
  @ObservationIgnored public var send: (@MainActor ([Outbound]) -> Void)?

  /// Chamada com cada sinal aceito, na ordem, junto com o `linkId` do vínculo que o enviou. A
  /// `Session` liga aqui a gravação do `sinais.jsonl`.
  @ObservationIgnored public var onSignalAccepted:
    (@MainActor (_ signal: AcceptedSignal, _ linkID: String) -> Void)?

  @ObservationIgnored private let clock: any SessionClock
  @ObservationIgnored private var phase: AppPhase = .idle
  @ObservationIgnored private var sessionID: String?
  @ObservationIgnored private var sessionStartedAt: Int64?
  @ObservationIgnored private var sourceBrowser: BrowserKind?
  @ObservationIgnored private var pauses: [Pause] = []
  @ObservationIgnored private var current: Current?
  @ObservationIgnored private var recent: [Int64] = []
  @ObservationIgnored private var browsers: [ConnectionID: BrowserKind] = [:]
  /// As conexões que disseram `hello` e seguem abertas.
  @ObservationIgnored private var greeted: Set<ConnectionID> = []
  @ObservationIgnored private var lastStatus: Status?

  private struct Pause: Equatable {
    var start: Int64
    var end: Int64?
  }

  private struct Current: Equatable {
    var linkID: String
    var lastSeq: Int64
    /// A conexão que vinculou. Fica `nil` quando ela cai: o vínculo continua, porque a extensão
    /// retoma com o mesmo `linkId` (P5).
    var owner: ConnectionID?
    /// O navegador da extensão que vinculou: o `hello` de outro não assume o vínculo à espera.
    var browser: BrowserKind?
  }

  private struct Status: Equatable {
    var app: AppPhase
    var sessionID: String?
    var linkID: String?
    var sourceBrowser: BrowserKind?
  }

  public init(captionText: Bool = true, clock: any SessionClock = SystemClock()) {
    self.captionText = captionText
    self.clock = clock
  }

  /// O estado inicial dos cenários de `Protocol/fixtures/scenarios`.
  struct Snapshot {
    var phase: AppPhase
    var sessionID: String?
    var sessionStartedAt: Int64?
    var captionText: Bool
    var pauses: [(start: Int64, end: Int64?)] = []
    var link: (linkID: String, lastSeq: Int64)?
    var owner: ConnectionID?
  }

  init(_ snapshot: Snapshot, clock: any SessionClock = SystemClock()) {
    self.captionText = snapshot.captionText
    self.clock = clock
    self.phase = snapshot.phase
    self.sessionID = snapshot.sessionID
    self.sessionStartedAt = snapshot.sessionStartedAt
    self.pauses = snapshot.pauses.map { Pause(start: $0.start, end: $0.end) }
    self.current = snapshot.link.map {
      Current(linkID: $0.linkID, lastSeq: $0.lastSeq, owner: snapshot.owner)
    }
    refreshPresence()
  }

  // MARK: Mensagens da extensão

  /// Lê o quadro de uma conexão, aplica as regras e entrega as respostas por `send`.
  public func receive(_ frame: Data, from connection: ConnectionID) {
    let outcome = handle(BridgeCodec.decodeIncoming(frame), from: connection, at: nowMilliseconds())
    if let reason = outcome.dropped {
      BridgeLog.link.debug("Descartado: \(reason.rawValue, privacy: .public)")
    }
    for signal in outcome.accepted {
      // Nomes só como dado privado. O texto da legenda nunca vai ao log (especificação, 12).
      BridgeLog.link.debug(
        "Sinal aceito: \(signal.payload.kind, privacy: .public) \(signal.seq, privacy: .public) \(signal.payload.subject, privacy: .private)"
      )
      if let linkID = current?.linkID { onSignalAccepted?(signal, linkID) }
    }
    if !outcome.replies.isEmpty { send?(outcome.replies) }
  }

  /// As regras da seção 8.3, uma mensagem por vez. `at` é o `receivedAt`.
  func handle(_ incoming: IncomingMessage, from connection: ConnectionID, at: Int64) -> LinkOutcome
  {
    switch incoming {
    case .versionMismatch(let linkID):
      // Regra 1.
      return LinkOutcome(
        replies: [Outbound(.linkReject(linkID: linkID, reason: .version), to: connection)],
        dropped: .version)
    case .malformed:
      return LinkOutcome(dropped: .malformed)
    case .message(.hello(let hello)):
      greeted.insert(connection)
      if let browser = hello.browser { browsers[connection] = browser }
      // Uma extensão que volta a conectar assume o vínculo que a anterior deixou, se for do mesmo
      // navegador: com dois navegadores, o outro não o herda.
      if let link = current, link.owner == nil, sameBrowser(link.browser, hello.browser) {
        current?.owner = connection
      }
      refreshPresence()
      return LinkOutcome(replies: [Outbound(statusMessage, to: connection)])
    case .message(.ping):
      return LinkOutcome(replies: [Outbound(.pong, to: connection)])
    case .message(.linkRequest(let request)):
      return link(request, from: connection)
    case .message(.linkClose(let close)):
      if current?.linkID == close.linkID {
        current = nil
        refreshPresence()
      }
      return LinkOutcome()
    case .message(.signal(let signal)):
      return accept(signal, at: at)
    }
  }

  /// Regra 2 e P5: com sessão ativa, um pedido novo substitui o vínculo anterior.
  private func link(_ request: ExtensionMessage.LinkRequest, from connection: ConnectionID)
    -> LinkOutcome
  {
    guard let sessionID, isActive else {
      return LinkOutcome(
        replies: [
          Outbound(.linkReject(linkID: request.linkID, reason: .noSession), to: connection)
        ],
        dropped: .noSession)
    }
    var replies: [Outbound] = []
    if let previous = current, previous.linkID != request.linkID {
      replies.append(Outbound(.linkRevoked(linkID: previous.linkID, reason: .relinkedElsewhere)))
      current = Current(
        linkID: request.linkID, lastSeq: 0, owner: connection, browser: browsers[connection])
    } else if current == nil {
      current = Current(
        linkID: request.linkID, lastSeq: 0, owner: connection, browser: browsers[connection])
    } else {
      // O mesmo `linkId` outra vez (a ponte reiniciou): novo `ack`, e o último `seq` fica.
      current?.owner = connection
      if let browser = browsers[connection] { current?.browser = browser }
    }
    recent = []
    refreshPresence()
    replies.append(
      Outbound(
        .linkAck(
          linkID: request.linkID, sessionID: sessionID, collect: phase == .recording,
          captionText: captionText),
        to: connection))
    return LinkOutcome(replies: replies)
  }

  /// Regras 3 a 7, nesta ordem.
  private func accept(_ signal: ExtensionMessage.Signal, at: Int64) -> LinkOutcome {
    // Regra 3.
    guard let link = current, link.linkID == signal.linkID else {
      return LinkOutcome(dropped: .linkMismatch)
    }
    guard signal.sessionID == sessionID else { return LinkOutcome(dropped: .sessionMismatch) }
    // Regra 4.
    guard signal.seq > link.lastSeq else { return LinkOutcome(dropped: .seqNotIncreasing) }
    // Regra 5.
    if phase == .paused { return LinkOutcome(dropped: .paused) }
    if pauses.contains(where: {
      signal.observedAt >= $0.start && ($0.end.map { signal.observedAt < $0 } ?? true)
    }) {
      return LinkOutcome(dropped: .inPause)
    }

    // Regra 6.
    let payload: AcceptedSignal.Payload
    switch signal.payload {
    case .speaking(let name, let state):
      guard let name = DisplayName.normalize(name) else {
        return LinkOutcome(dropped: .invalidName)
      }
      payload = .speaking(name: name, state: state)
    case .caption(let name, let text):
      guard let name = DisplayName.normalize(name) else {
        return LinkOutcome(dropped: .invalidName)
      }
      let kept =
        captionText ? text.flatMap { $0.isEmpty ? nil : DisplayName.truncatedCaption($0) } : nil
      payload = .caption(name: name, text: kept)
    case .participants(let names):
      let valid = names.compactMap { $0.flatMap(DisplayName.normalize) }
      payload = .participants(names: Array(valid.prefix(DisplayName.maxParticipants)))
    }

    // Regra 7: janela deslizante de 1 s, por `receivedAt`, sobre os sinais que chegaram até aqui.
    recent.removeAll { $0 <= at - 1_000 }
    guard recent.count < 20 else { return LinkOutcome(dropped: .rateLimited) }
    recent.append(at)

    current?.lastSeq = signal.seq
    let accepted = AcceptedSignal(
      seq: signal.seq, observedAt: signal.observedAt, receivedAt: at,
      timelineAt: timelineSeconds(forObservedAt: signal.observedAt), payload: payload)
    signals.append(accepted)
    return LinkOutcome(accepted: [accepted])
  }

  /// Seção 8.4: o tempo na gravação, sem contar as pausas. Uma pausa ainda aberta conta até o
  /// instante do sinal.
  private func timelineSeconds(forObservedAt observedAt: Int64) -> Double {
    let paused = pauses.reduce(into: Int64(0)) { total, pause in
      let end = min(pause.end ?? observedAt, observedAt)
      total += max(0, end - min(pause.start, observedAt))
    }
    return Double(observedAt - (sessionStartedAt ?? observedAt) - paused) / 1_000
  }

  // MARK: Mudanças da sessão

  /// A `Session` chama depois de cada mudança de estado, com o app de origem da gravação, se
  /// houver. Encerrar a gravação revoga o vínculo; o `status` sai a cada mudança do que ele informa
  /// (progresso de transcrição não conta).
  public func sessionDidChange(
    to state: SessionState, sessionID id: UUID?, sourceApp: SourceApp? = nil
  ) {
    let next: AppPhase =
      switch state {
      case .recording: .recording
      case .paused: .paused
      case .processing: .processing
      case .ready, .needsPermission, .saved, .reviewing, .exportPending, .failed, .interrupted:
        .idle
      }
    var outgoing: [Outbound] = []
    sourceBrowser = sourceApp?.bridgeBrowser

    switch (phase, next) {
    case (.idle, .recording):
      beginSession(id: id, state: state)
    case (.recording, .processing), (.paused, .processing), (.recording, .idle), (.paused, .idle):
      phase = next
      outgoing += endLink(reason: .sessionEnded)
    default:
      phase = next
    }
    if next == .idle { sessionID = nil }

    outgoing += statusIfChanged()
    deliver(outgoing)
  }

  /// Pausa da gravação. A `Session` chama aqui ao pausar (ticket 07), antes de anunciar o estado
  /// `paused`: é daqui que a extensão recebe `collect: false`.
  public func pause() { pause(at: nowMilliseconds()) }

  func pause(at: Int64) {
    guard phase == .recording else { return }
    deliver(event(.pause, at: at).replies + statusIfChanged())
  }

  public func resume() { resume(at: nowMilliseconds()) }

  func resume(at: Int64) {
    guard phase == .paused else { return }
    deliver(event(.resume, at: at).replies + statusIfChanged())
  }

  /// A conexão acabou. O vínculo fica à espera de que a extensão volte com o mesmo `linkId`.
  public func connectionClosed(_ connection: ConnectionID) {
    browsers[connection] = nil
    greeted.remove(connection)
    if current?.owner == connection { current?.owner = nil }
    refreshPresence()
  }

  // MARK: Núcleo dos cenários

  /// `pause`, `resume` e `end_session` dos cenários, sem o `status` que o app acrescenta. Devolve
  /// só as respostas que o contrato descreve.
  enum Event { case pause, resume, endSession }

  func event(_ event: Event, at: Int64) -> LinkOutcome {
    switch event {
    case .pause:
      phase = .paused
      pauses.append(Pause(start: at, end: nil))
      return LinkOutcome(
        replies: current.map { [Outbound(.collect(linkID: $0.linkID, enabled: false))] } ?? [])
    case .resume:
      phase = .recording
      if let open = pauses.lastIndex(where: { $0.end == nil }) { pauses[open].end = at }
      return LinkOutcome(
        replies: current.map { [Outbound(.collect(linkID: $0.linkID, enabled: true))] } ?? [])
    case .endSession:
      phase = .processing
      return LinkOutcome(replies: endLink(reason: .sessionEnded))
    }
  }

  // MARK: Apoio

  private var isActive: Bool { phase == .recording || phase == .paused }

  /// Quem não disse o navegador não é recusado.
  private func sameBrowser(_ linked: BrowserKind?, _ greeting: BrowserKind?) -> Bool {
    linked == nil || greeting == nil || linked == greeting
  }

  private var statusMessage: AppMessage {
    let status = currentStatus
    return .status(
      app: status.app, sessionID: status.sessionID, linkID: status.linkID,
      sourceBrowser: status.sourceBrowser)
  }

  private var currentStatus: Status {
    Status(
      app: phase, sessionID: phase == .idle ? nil : sessionID, linkID: current?.linkID,
      sourceBrowser: isActive ? sourceBrowser : nil)
  }

  private func statusIfChanged() -> [Outbound] {
    let status = currentStatus
    guard status != lastStatus else { return [] }
    lastStatus = status
    return [Outbound(statusMessage)]
  }

  private func beginSession(id: UUID?, state: SessionState) {
    phase = .recording
    sessionID = id?.uuidString.lowercased()
    if case .recording(let startedAt) = state {
      sessionStartedAt = Int64((startedAt.timeIntervalSince1970 * 1_000).rounded())
    }
    pauses = []
    signals = []
    recent = []
    current = nil
    refreshPresence()
  }

  private func endLink(reason: LinkRevokeReason) -> [Outbound] {
    guard let link = current else { return [] }
    current = nil
    refreshPresence()
    return [Outbound(.linkRevoked(linkID: link.linkID, reason: reason))]
  }

  private func refreshPresence() {
    let next: Presence
    if let owner = current?.owner { next = .linked(browsers[owner]) } else { next = .none }
    if presence != next { presence = next }
    let nextConnection: Connection =
      greeted.isEmpty ? .none : .connected(greeted.lazy.compactMap { self.browsers[$0] }.first)
    if connection != nextConnection { connection = nextConnection }
  }

  private func deliver(_ messages: [Outbound]) {
    if !messages.isEmpty { send?(messages) }
  }

  private func nowMilliseconds() -> Int64 {
    Int64((clock.now().timeIntervalSince1970 * 1_000).rounded())
  }
}

enum BridgeLog {
  static let link = Logger(subsystem: "com.kauanbarateli.timbro", category: "bridge")
}
