import Foundation

/// O que já passou de uma reunião longa: as visões gerais conferidas, as falas limpas dos trechos
/// prontos e os pedidos que precisaram ser divididos, cada um preso ao hash do texto do pedido. Com
/// a entrada mudada, como um nome trocado, o pedido muda e o guardado não vale.
struct OrganizationProgress: Codable, Equatable, Sendable {
  struct Overview: Codable, Equatable, Sendable {
    var summary: String
    var decisions: String
    var tasks: String
    /// As seções extras (ticket 29). `nil` sem nenhuma pedida, e num progresso de antes delas.
    var extras: [OrganizedMeeting.ExtraSection]?
  }

  var overviews: [String: Overview]?
  /// Os assuntos de cada trecho pronto, pelo hash do pedido dele.
  var parts: [String: [OrganizedMeeting.Topic]] = [:]
  /// Os pedidos que não passaram inteiros e foram em metades.
  var splits: Set<String>?

  /// O hash de um pedido: as instruções e a entrada.
  static func key(_ instructions: String, _ input: String) -> String {
    ExportLedger.hash(of: Data("\(instructions)\u{0}\(input)".utf8))
  }

  func isSplit(_ key: String) -> Bool { splits?.contains(key) == true }

  /// Os assuntos guardados de um pedido, se ainda cobrem exatamente as falas do trecho.
  func topics(for key: String, covering lines: ArraySlice<NumberedTranscript.Line>)
    -> [OrganizedMeeting.Topic]?
  {
    guard let topics = parts[key],
      topics.flatMap(\.passages).flatMap(\.utteranceIDs) == lines.map(\.utterance.id)
    else { return nil }
    return topics
  }
}

extension OrganizationProgress.Overview {
  /// As visões gerais parciais juntadas sem o Claude: os resumos em sequência e os itens de todas.
  init(joining partials: [Self]) {
    self.init(
      summary: partials.map(\.summary).joined(separator: "\n\n"),
      decisions: Self.items(partials.map(\.decisions), none: "Nenhuma decisão registrada."),
      tasks: Self.items(partials.map(\.tasks), none: "Nenhuma tarefa registrada."),
      extras: Self.extras(partials.compactMap(\.extras)))
  }

  /// As seções extras das parciais, cada uma com os itens de todas.
  private static func extras(_ partials: [[OrganizedMeeting.ExtraSection]])
    -> [OrganizedMeeting.ExtraSection]?
  {
    partials.first?.map { section in
      let bodies = partials.flatMap { $0.filter { $0.title == section.title }.map(\.body) }
      return OrganizedMeeting.ExtraSection(
        title: section.title, body: items(bodies, none: OrganizedMeeting.ExtraSection.emptyBody))
    }
  }

  /// As linhas de todas as seções, cada uma uma vez, sem as que só dizem que não há nada.
  private static func items(_ sections: [String], none: String) -> String {
    var seen: Set<Substring> = []
    let lines = sections.flatMap { $0.split(whereSeparator: \.isNewline) }
      .filter {
        !$0.allSatisfy(\.isWhitespace) && !$0.contains(none.dropLast()) && seen.insert($0).inserted
      }
    return lines.isEmpty ? none : lines.joined(separator: "\n")
  }
}

/// O que acontece numa organização que quem a guarda precisa saber na hora.
enum OrganizationEvent: Sendable {
  /// Um pedido de uma reunião longa passou, ou vai em metades.
  case progress(OrganizationProgress)
  /// Uma tentativa falhou. `reply` é o texto recusado, quando chegou: dado privado.
  case attemptFailed(OrganizationDiagnosis, OrganizationFailure, reply: String?)
  /// O pedido de uma chamada não passou inteiro e vai em metades.
  case split(OrganizationCall)
}
