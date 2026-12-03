import Foundation

// Contrato v1 da ponte (especificação, 8.2; esquema em `Protocol/timbro-bridge.v1.schema.json`).
// Os identificadores seguem o glossário em inglês. Os ids trafegam como texto, do jeito que a
// extensão os mandou: `UUID.uuidString` seria maiúsculo e a extensão compara texto.

// MARK: Valores fechados

public enum BrowserKind: String, CaseIterable, Equatable, Sendable {
  case firefox, chrome, chromium

  /// O nome que o painel mostra: "Meet vinculado · Firefox".
  public var displayName: String {
    switch self {
    case .firefox: "Firefox"
    case .chrome: "Chrome"
    case .chromium: "Chromium"
    }
  }
}

public enum LinkCloseReason: String, Equatable, Sendable {
  case tabClosed = "tab_closed"
  case navigated
  case user
}

public enum SpeakingState: String, Equatable, Sendable {
  case start, end
}

/// O estado do app como a extensão o conhece (`status.app`).
public enum AppPhase: String, Equatable, Sendable {
  case idle, recording, paused, processing
}

public enum LinkRejectReason: String, Equatable, Sendable {
  case noSession = "no_session"
  case version
}

public enum LinkRevokeReason: String, Equatable, Sendable {
  case sessionEnded = "session_ended"
  case relinkedElsewhere = "relinked_elsewhere"
}

/// Gerado pela ponte, nunca pelo app.
public enum BridgeErrorCode: String, Equatable, Sendable {
  case appClosed = "app_closed"
  case frameTooLarge = "frame_too_large"
  case badFrame = "bad_frame"
}

// MARK: Da extensão para o app

/// O que o app lê da extensão. No modo tolerante (o do app, seção 8.3), tudo o que o app não
/// exige para agir é opcional.
public enum ExtensionMessage: Equatable, Sendable {
  case hello(Hello)
  case linkRequest(LinkRequest)
  case signal(Signal)
  case linkClose(LinkClose)
  case ping

  public struct Hello: Equatable, Sendable {
    public var browser: BrowserKind?
    public var extensionVersion: String?

    public init(browser: BrowserKind?, extensionVersion: String?) {
      self.browser = browser
      self.extensionVersion = extensionVersion
    }
  }

  /// O app só exige o `linkId`; os demais campos são opcionais na leitura.
  public struct LinkRequest: Equatable, Sendable {
    public var linkID: String
    public var tabID: Int?
    public var meetingCode: String?
    public var meetingTitle: String?
    public var observedAt: Int64?

    public init(
      linkID: String, tabID: Int? = nil, meetingCode: String? = nil, meetingTitle: String? = nil,
      observedAt: Int64? = nil
    ) {
      self.linkID = linkID
      self.tabID = tabID
      self.meetingCode = meetingCode
      self.meetingTitle = meetingTitle
      self.observedAt = observedAt
    }
  }

  /// Um sinal como chegou, antes da regra 6: nomes e texto ainda não foram normalizados.
  public struct Signal: Equatable, Sendable {
    public var linkID: String
    public var sessionID: String
    public var seq: Int64
    public var observedAt: Int64
    public var payload: Payload

    public enum Payload: Equatable, Sendable {
      case speaking(name: String, state: SpeakingState)
      case caption(name: String, text: String?)
      /// Um item que não é texto chega como `nil` e é descartado pela regra 6.
      case participants(names: [String?])
    }

    public init(linkID: String, sessionID: String, seq: Int64, observedAt: Int64, payload: Payload)
    {
      self.linkID = linkID
      self.sessionID = sessionID
      self.seq = seq
      self.observedAt = observedAt
      self.payload = payload
    }
  }

  public struct LinkClose: Equatable, Sendable {
    public var linkID: String
    public var reason: LinkCloseReason?

    public init(linkID: String, reason: LinkCloseReason?) {
      self.linkID = linkID
      self.reason = reason
    }
  }
}

// MARK: Do app para a extensão

public enum AppMessage: Equatable, Sendable {
  /// `sourceBrowser` é o navegador de onde a gravação em curso tira o áudio da reunião (P13).
  case status(app: AppPhase, sessionID: String?, linkID: String?, sourceBrowser: BrowserKind? = nil)
  case linkAck(linkID: String, sessionID: String, collect: Bool, captionText: Bool)
  case linkReject(linkID: String?, reason: LinkRejectReason)
  case collect(linkID: String, enabled: Bool)
  case linkRevoked(linkID: String, reason: LinkRevokeReason)
  case pong
  case bridgeError(BridgeErrorCode)
}
