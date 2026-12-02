import Foundation

/// Modelo que concentra as decisões de rótulo, sugestão e correção. O Markdown e a revisão leem
/// só dele (especificação, seção 4.2).
public struct SessionDocument: Equatable, Sendable, Codable {
  public var sessionID: UUID
  public var title: String
  public var startedAt: Date
  /// Linha do tempo, sem pausas.
  public var duration: TimeInterval
  /// "Microfone", "Google Meet · Firefox", "WhatsApp".
  public var sourceLabel: String
  public var speakers: [Speaker]
  /// Ordenadas por início na hora de renderizar.
  public var utterances: [Utterance]
  public var gaps: [Gap]
  public var version: Int
  public var reviewed: Bool

  public init(
    sessionID: UUID, title: String, startedAt: Date, duration: TimeInterval, sourceLabel: String,
    speakers: [Speaker], utterances: [Utterance], gaps: [Gap] = [], version: Int = 1,
    reviewed: Bool = false
  ) {
    self.sessionID = sessionID
    self.title = title
    self.startedAt = startedAt
    self.duration = duration
    self.sourceLabel = sourceLabel
    self.speakers = speakers
    self.utterances = utterances
    self.gaps = gaps
    self.version = version
    self.reviewed = reviewed
  }

  public func speaker(for id: SpeakerID) -> Speaker? {
    speakers.first { $0.id == id }
  }
}

public struct SpeakerID: Hashable, Sendable, Codable, ExpressibleByStringLiteral {
  public var rawValue: String

  public init(_ rawValue: String) { self.rawValue = rawValue }
  public init(stringLiteral value: String) { rawValue = value }

  public init(from decoder: any Decoder) throws {
    rawValue = try decoder.singleValueContainer().decode(String.self)
  }
  public func encode(to encoder: any Encoder) throws {
    var container = encoder.singleValueContainer()
    try container.encode(rawValue)
  }
}

public struct Speaker: Equatable, Sendable, Codable {
  public enum Kind: Equatable, Sendable, Codable {
    case you
    case voiceGroup(Int)
  }

  public var id: SpeakerID
  public var kind: Kind
  /// "Você" ou "Participante N".
  public var provisionalLabel: String
  public var confirmedName: String?

  public init(
    id: SpeakerID, kind: Kind, provisionalLabel: String, confirmedName: String? = nil
  ) {
    self.id = id
    self.kind = kind
    self.provisionalLabel = provisionalLabel
    self.confirmedName = confirmedName
  }

  /// Nome exibido: o confirmado, e na falta dele o rótulo provisório. As sugestões de nome entram
  /// aqui quando o ticket 14 existir.
  public var displayName: String { confirmedName ?? provisionalLabel }

  /// Quem fala no microfone. Usa o nome configurado quando existir.
  public static func you(name: String? = nil) -> Speaker {
    let trimmed = name?.trimmingCharacters(in: .whitespacesAndNewlines)
    return Speaker(
      id: "voce", kind: .you, provisionalLabel: "Você",
      confirmedName: (trimmed?.isEmpty ?? true) ? nil : trimmed)
  }
}

public struct Utterance: Equatable, Sendable, Codable {
  public enum Flag: String, Sendable, Codable {
    case inaudible, overlap, reassigned
    /// A voz do trecho é um palpite: o diarizador não deu grupo a ele, ou o trecho cobre duas
    /// vozes e não dá para dividi-lo. Não aparece no Markdown; a revisão (ticket 10) lê.
    case uncertainVoice
  }

  public var id: UUID
  public var start: TimeInterval
  public var end: TimeInterval
  public var text: String
  public var speakerID: SpeakerID
  public var flags: Set<Flag>

  public init(
    id: UUID = UUID(), start: TimeInterval, end: TimeInterval, text: String, speakerID: SpeakerID,
    flags: Set<Flag> = []
  ) {
    self.id = id
    self.start = start
    self.end = end
    self.text = text
    self.speakerID = speakerID
    self.flags = flags
  }
}

/// Trecho em que uma faixa deveria ter áudio e não teve.
public struct Gap: Equatable, Sendable, Codable {
  public enum Reason: String, Sendable, Codable {
    case meetingAudioUnavailable
    case microphoneUnavailable
    /// A gravação acabou porque o disco ficou sem espaço. É um ponto (`start == end`), não um
    /// trecho, e o Markdown o escreve como nota de encerramento.
    case diskFull

    var description: String {
      switch self {
      case .meetingAudioUnavailable: "áudio da reunião indisponível"
      case .microphoneUnavailable: "microfone indisponível"
      case .diskFull: "pouco espaço livre no disco"
      }
    }

    /// Se o motivo encerra a gravação em vez de abrir um trecho sem áudio.
    var endsTheRecording: Bool { self == .diskFull }
  }

  public var start: TimeInterval
  public var end: TimeInterval
  public var reason: Reason

  public init(start: TimeInterval, end: TimeInterval, reason: Reason) {
    self.start = start
    self.end = end
    self.reason = reason
  }
}
