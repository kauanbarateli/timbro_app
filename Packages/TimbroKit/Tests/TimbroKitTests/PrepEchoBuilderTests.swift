import Foundation
import Testing

@testable import TimbroKit

/// A regra pelo texto na montagem do documento (ticket 41).
@Suite("Eco: a regra pelo texto na montagem")
struct PrepEchoBuilderTests {
  /// Um trecho com as palavras espalhadas por igual entre o começo e o fim.
  private func spoken(_ start: Double, _ end: Double, _ text: String) -> Segment {
    let words = text.split(separator: " ")
    let step = (end - start) / Double(words.count)
    return Segment(
      start: start, end: end, text: text,
      words: words.enumerated().map {
        .init(
          start: start + step * Double($0.offset), end: start + step * Double($0.offset + 1),
          text: "\($0.element) ")
      })
  }

  private func build(microphone: [Segment], remote: [Segment]?) -> SessionDocument {
    DocumentBuilder.build(
      sessionID: UUID(), title: "Reunião", startedAt: Date(timeIntervalSince1970: 0), duration: 60,
      sourceLabel: "Firefox", microphone: microphone, remote: remote, microphoneGaps: [],
      remoteGaps: [], userName: "Ana")
  }

  private var remote: [Segment] {
    [
      spoken(10, 14, "vamos revisar o orçamento do trimestre até sexta"),
      spoken(30, 33, "e o protótipo fica para a semana que vem"),
    ]
  }

  @Test("a fala do microfone que repete a remota no mesmo instante sai")
  func drops() {
    let document = build(
      microphone: [
        spoken(10.3, 14.2, "vamos revisar o orçamento do trimestre até sexta"),
        spoken(20, 23, "eu fico com a parte da planilha"),
      ], remote: remote)
    #expect(
      document.utterances.map(\.text) == [
        "vamos revisar o orçamento do trimestre até sexta", "eu fico com a parte da planilha",
        "e o protótipo fica para a semana que vem",
      ])
    #expect(document.utterances.filter { $0.speakerID == document.speakers[0].id }.count == 1)
  }

  @Test("a fala própria sobreposta e a resposta curta ficam")
  func keeps() {
    let document = build(
      microphone: [
        spoken(11, 13, "desculpa, posso interromper um minuto"),
        spoken(31, 31.6, "semana que"),
        spoken(50, 53, "e o protótipo fica para a semana que vem"),
      ], remote: remote)
    #expect(document.utterances.count == 5)
  }

  @Test("sem a faixa da reunião, nada sai")
  func microphoneOnly() {
    let document = build(
      microphone: [
        spoken(10.3, 14.2, "vamos revisar o orçamento do trimestre até sexta")
      ], remote: nil)
    #expect(document.utterances.count == 1)
  }
}
