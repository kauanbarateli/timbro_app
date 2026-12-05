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

/// De que tipo de sinal da extensão (seção 8.2) vem uma evidência de nome.
public enum SignalKind: String, Sendable, Codable, CaseIterable {
  /// O orador em destaque na aba do Meet.
  case speaking
  /// A legenda, com o nome de quem fala.
  case caption
  /// A lista de participantes.
  case participants

  /// Como a revisão chama a origem de uma sugestão.
  public var originLabel: String {
    switch self {
    case .speaking: "orador em destaque"
    case .caption: "legenda"
    case .participants: "lista de participantes"
    }
  }
}

/// Um nome proposto para um grupo de voz (seção 9, regra 3), com as falas que o sustentam e a
/// origem dos sinais. A sugestão nasce em `NameAttribution` (ticket 14); a revisão (ticket 10) a lê.
public struct Suggestion: Equatable, Sendable, Codable {
  public var name: String
  /// Falas do grupo em que `name` recebeu voto.
  public var votes: Int
  /// Falas do grupo em que alguém, de qualquer nome, recebeu voto. É o "4" de "3 de 4 falas". A
  /// decisão pesa os votos (a legenda vale mais que o orador em destaque); a contagem mostrada não.
  public var totalVotes: Int
  public var origins: Set<SignalKind>
  /// A sugestão passou no limiar da regra **[Q2]** e entra no `.md` como nome exibido. As que não
  /// passaram só aparecem na revisão.
  public var isApplied: Bool
  /// O nome passou no limiar do grupo, mas não vale sozinho: outro grupo o levou com mais votos, ou
  /// há dois participantes com esse nome (seção 9, regra 4). Aparece na revisão como alternativa.
  public var isAlternative: Bool

  public init(
    name: String, votes: Int, totalVotes: Int, origins: Set<SignalKind>, isApplied: Bool = false,
    isAlternative: Bool = false
  ) {
    self.name = name
    self.votes = votes
    self.totalVotes = totalVotes
    self.origins = origins
    self.isApplied = isApplied
    self.isAlternative = isAlternative
  }

  /// Os documentos gravados antes do ticket 14 não têm `isAlternative`.
  public init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    name = try container.decode(String.self, forKey: .name)
    votes = try container.decode(Int.self, forKey: .votes)
    totalVotes = try container.decode(Int.self, forKey: .totalVotes)
    origins = try container.decode(Set<SignalKind>.self, forKey: .origins)
    isApplied = try container.decodeIfPresent(Bool.self, forKey: .isApplied) ?? false
    isAlternative = try container.decodeIfPresent(Bool.self, forKey: .isAlternative) ?? false
  }

  /// "legenda e orador em destaque", na ordem fixa dos tipos, para o texto não variar.
  public var originsDescription: String {
    let labels = SignalKind.allCases.filter(origins.contains).map(\.originLabel)
    return labels.joined(separator: " e ")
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
  public var suggestion: Suggestion?
  public var confirmedName: String?

  public init(
    id: SpeakerID, kind: Kind, provisionalLabel: String, suggestion: Suggestion? = nil,
    confirmedName: String? = nil
  ) {
    self.id = id
    self.kind = kind
    self.provisionalLabel = provisionalLabel
    self.suggestion = suggestion
    self.confirmedName = confirmedName
  }

  /// Nome exibido: o confirmado, depois a sugestão aprovada pela regra **[Q2]**, depois o rótulo
  /// provisório (seção 4.2). A correção manual vence a sugestão.
  public var displayName: String {
    if let confirmedName { return confirmedName }
    if let suggestion, suggestion.isApplied { return suggestion.name }
    return provisionalLabel
  }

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
  /// O texto como o motor o reconheceu.
  public var text: String
  public var speakerID: SpeakerID
  public var flags: Set<Flag>
  /// O texto limpo no Mac (ticket 42). Nulo quando a fala fica como foi reconhecida. O `.md` usa
  /// este; a revisão mostra o reconhecido.
  public var cleanedText: String?

  public init(
    id: UUID = UUID(), start: TimeInterval, end: TimeInterval, text: String, speakerID: SpeakerID,
    flags: Set<Flag> = [], cleanedText: String? = nil
  ) {
    self.id = id
    self.start = start
    self.end = end
    self.text = text
    self.speakerID = speakerID
    self.flags = flags
    self.cleanedText = cleanedText
  }
}

extension SessionDocument {
  /// Se alguma fala usa o texto limpo no Mac.
  public var isCleaned: Bool { utterances.contains { $0.cleanedText != nil } }

  /// O mesmo documento com o texto limpo que `other` tem das falas que continuam iguais. A
  /// revisão salva a sua cópia sem perder a limpeza que terminou enquanto ela estava aberta.
  func takingCleanedText(from other: SessionDocument) -> SessionDocument {
    let cleaned = Dictionary(
      other.utterances.compactMap { utterance in
        utterance.cleanedText.map { (utterance.id, (utterance.text, $0)) }
      }, uniquingKeysWith: { first, _ in first })
    var copy = self
    for index in copy.utterances.indices {
      if let (text, clean) = cleaned[copy.utterances[index].id], text == copy.utterances[index].text
      {
        copy.utterances[index].cleanedText = clean
      }
    }
    return copy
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
