import Foundation

/// A reunião como o Claude a organizou, já conferida. Horário, quem fala, marcadores e lacunas não
/// estão aqui: saem do documento da sessão na hora de escrever o `.md`.
public struct OrganizedMeeting: Equatable, Sendable, Codable {
  /// O corpo da seção **Resumo**, em Markdown.
  public var summary: String
  public var decisions: String
  public var tasks: String
  /// As seções extras pedidas (ticket 29), na ordem pedida. `nil` quando nenhuma foi pedida, e num
  /// registro de antes delas.
  public var extras: [ExtraSection]?
  public var topics: [Topic]

  public struct Topic: Equatable, Sendable, Codable {
    public var title: String
    public var passages: [Passage]

    public init(title: String, passages: [Passage]) {
      self.title = title
      self.passages = passages
    }
  }

  /// Uma seção a mais, pedida em Configurações › Instruções (ticket 29).
  public struct ExtraSection: Equatable, Sendable, Codable {
    /// O que sai no corpo de uma seção sem nada.
    public static let emptyBody = "Nenhum item registrado."

    public var title: String
    public var body: String

    public init(title: String, body: String) {
      self.title = title
      self.body = body
    }
  }

  /// Uma fala limpa. Junta uma ou mais falas seguidas da mesma pessoa.
  public struct Passage: Equatable, Sendable, Codable {
    public var utteranceIDs: [UUID]
    public var text: String

    public init(utteranceIDs: [UUID], text: String) {
      self.utteranceIDs = utteranceIDs
      self.text = text
    }
  }

  public init(
    summary: String, decisions: String, tasks: String, extras: [ExtraSection]? = nil,
    topics: [Topic]
  ) {
    self.summary = summary
    self.decisions = decisions
    self.tasks = tasks
    self.extras = extras
    self.topics = topics
  }
}
