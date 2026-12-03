import Foundation

/// O que já passou de uma reunião longa: a visão geral conferida e as falas limpas das partes
/// prontas, cada uma presa ao hash do texto do seu pedido. Com a entrada mudada, como um nome
/// trocado, o pedido muda e o guardado não vale.
struct OrganizationProgress: Codable, Equatable, Sendable {
  struct Overview: Codable, Equatable, Sendable {
    var request: String
    var summary: String
    var decisions: String
    var tasks: String
  }

  var overview: Overview?
  /// Os assuntos de cada parte pronta, pelo hash do pedido dela.
  var parts: [String: [OrganizedMeeting.Topic]] = [:]

  /// O hash de um pedido: as instruções e a entrada.
  static func key(_ instructions: String, _ input: String) -> String {
    ExportLedger.hash(of: Data("\(instructions)\u{0}\(input)".utf8))
  }

  /// Os assuntos guardados de um pedido, se ainda cobrem exatamente as falas da parte.
  func topics(for key: String, covering part: ArraySlice<NumberedTranscript.Line>)
    -> [OrganizedMeeting.Topic]?
  {
    guard let topics = parts[key],
      topics.flatMap(\.passages).flatMap(\.utteranceIDs) == part.map(\.utterance.id)
    else { return nil }
    return topics
  }
}

/// O que acontece numa organização que quem a guarda precisa saber na hora.
enum OrganizationEvent: Sendable {
  /// Uma chamada de uma reunião longa passou.
  case progress(OrganizationProgress)
  /// Uma resposta foi recusada. `reply` é o texto dela, quando chegou: dado privado.
  case refused(OrganizationDiagnosis, reply: String?)
}
