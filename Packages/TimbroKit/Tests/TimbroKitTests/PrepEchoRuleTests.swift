import Foundation
import Testing

@testable import TimbroKit

/// A regra do eco pelo texto (especificação, seção 7, "Eco no microfone"; ticket 41).
@Suite("Eco no microfone: a regra pelo texto")
struct PrepEchoRuleTests {
  /// Um trecho com as palavras espalhadas por igual entre o começo e o fim.
  private func segment(_ start: Double, _ end: Double, _ text: String) -> Segment {
    let words = text.split(separator: " ")
    let step = (end - start) / Double(max(1, words.count))
    return Segment(
      start: start, end: end, text: text,
      words: words.enumerated().map { index, word in
        .init(
          start: start + step * Double(index), end: start + step * Double(index + 1),
          text: index == words.count - 1 ? String(word) : "\(word) ")
      })
  }

  /// Um trecho feito de pedaços, cada um no seu intervalo.
  private func joined(_ parts: [Segment]) -> Segment {
    let words = parts.enumerated().flatMap { index, part -> [Segment.Word] in
      guard index < parts.count - 1, var last = part.words.last else { return part.words }
      last.text += " "
      return part.words.dropLast() + [last]
    }
    return Segment(
      start: parts.first!.start, end: parts.last!.end,
      text: parts.map(\.text).joined(separator: " "), words: words)
  }

  private var remote: [Segment] {
    [
      segment(10, 16, "Precisamos revisar o cronograma da próxima entrega antes de sexta."),
      segment(30, 33, "Certo, combinado então."),
    ]
  }

  private func cleaned(_ microphone: [Segment]) -> [Segment] {
    EchoTextRule.cleaned(microphone: microphone, remote: remote)
  }

  @Test("sai a fala do microfone que repete a remota no mesmo instante")
  func echo() {
    let microphone = [
      segment(2, 4, "Bom dia a todos, vamos começar."),
      segment(10.1, 16.2, "precisamos revisar o cronograma da próxima entrega antes de sexta"),
    ]
    #expect(cleaned(microphone) == [microphone[0]])
  }

  @Test("uma palavra do eco ouvida de outro jeito não quebra a sequência")
  func oneMiss() {
    let microphone = [
      segment(10.1, 16.2, "precisamos revisar o calendário da próxima entrega antes de sexta")
    ]
    #expect(cleaned(microphone) == [])
  }

  @Test("de uma fala que junta o que a pessoa disse e o eco, só o eco sai")
  func mixed() {
    let mine = segment(6, 9.8, "eu fico com a planilha")
    let echo = segment(10, 13, "precisamos revisar o cronograma da")
    let after = segment(13, 17, "mas amanhã eu confirmo tudo isso")
    let result = cleaned([joined([mine, echo, after])])
    #expect(result.map(\.text) == ["eu fico com a planilha", "mas amanhã eu confirmo tudo isso"])
    #expect(result.map(\.start) == [6, 13])
    #expect(abs(result[0].end - 9.8) < 0.001)
    #expect(result.flatMap(\.words).count == 11)
  }

  @Test("de uma fala quase toda eco, uma frase própria no meio fica")
  func ownPhraseInsideEcho() {
    let before = segment(10.1, 13, "precisamos revisar o cronograma da")
    let mine = segment(13.1, 14.1, "eu cuido disso")
    let after = segment(14.2, 16, "antes de sexta")
    #expect(cleaned([joined([before, mine, after])]).map(\.text) == ["eu cuido disso"])
  }

  @Test("um resto de uma ou duas palavras numa fala quase toda eco sai junto")
  func misheardRest() {
    let echo = segment(10.1, 15, "precisamos revisar o cronograma da próxima entrega")
    let rest = segment(15, 16, "pirebox ontem")
    #expect(cleaned([joined([echo, rest])]) == [])
  }

  @Test("fica a fala própria dita por cima da remota")
  func ownSpeechOverlapping() {
    let microphone = [segment(11, 15, "Eu consigo fechar a documentação de instalação até quinta.")]
    #expect(cleaned(microphone) == microphone)
  }

  @Test("fica a resposta curta dita ao mesmo tempo")
  func shortReply() {
    let microphone = [segment(30.2, 31, "Certo, combinado."), segment(12, 12.4, "sim")]
    #expect(cleaned(microphone) == microphone)
  }

  @Test("o mesmo texto longe no tempo não é eco")
  func sameTextLater() {
    let microphone = [
      segment(40, 46, "Precisamos revisar o cronograma da próxima entrega antes de sexta.")
    ]
    #expect(cleaned(microphone) == microphone)
  }

  @Test("uma fala do microfone sem o tempo das palavras fica como está")
  func withoutWords() {
    let echo = Segment(
      start: 10.2, end: 16, text: "precisamos revisar o cronograma da próxima entrega antes")
    #expect(cleaned([echo]) == [echo])
  }

  @Test("as palavras da reunião sem tempo valem espalhadas pela fala")
  func remoteWithoutWords() {
    let remote = [Segment(start: 10, end: 16, text: "Vamos revisar o cronograma da entrega.")]
    let echo = segment(10.2, 16, "vamos revisar o cronograma da entrega")
    #expect(EchoTextRule.cleaned(microphone: [echo], remote: remote) == [])
  }

  @Test("só uma faixa com eco bastante diz que foi gravada sem fones")
  func leakage() {
    let echoed = segment(
      10.1, 16.2, "precisamos revisar o cronograma da próxima entrega antes de sexta")
    #expect(!EchoTextRule.suggestsLeakage(microphone: [echoed], remote: remote))
    let long = segment(40, 52, "um dois três quatro cinco seis sete oito nove dez onze doze treze")
    let echo = segment(
      40.1, 52.1, "um dois três quatro cinco seis sete oito nove dez onze doze treze")
    #expect(EchoTextRule.suggestsLeakage(microphone: [echo], remote: remote + [long]))
    let own = segment(
      40.1, 52.1, "eu estava pensando em adiar a reunião de amanhã para a semana que vem")
    #expect(!EchoTextRule.suggestsLeakage(microphone: [own], remote: remote + [long]))
  }
}
