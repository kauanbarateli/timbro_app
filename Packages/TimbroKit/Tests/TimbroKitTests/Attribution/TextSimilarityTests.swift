import Foundation
import Testing

@testable import TimbroKit

@Suite("Atribuição: similaridade entre legenda e fala")
struct TextSimilarityTests {
  @Test("textos iguais valem 1, e a caixa, o acento e a pontuação não contam")
  func identicalTexts() {
    #expect(
      TextSimilarity.score("Envio a primeira versão amanhã.", "envio a primeira versao amanha") == 1
    )
  }

  @Test("textos sem relação valem quase nada")
  func unrelatedTexts() {
    #expect(
      TextSimilarity.score("Envio a primeira versão amanhã.", "O orçamento fecha na sexta.") < 0.3)
  }

  @Test("o motor e a legenda divergem em poucas palavras: continua parecido")
  func slightlyDifferentTexts() {
    let caption = "Entendido, vou revisar o orçamento até sexta."
    let speech = "Entendido. Vou revisar o orçamentos até a sexta."
    #expect(TextSimilarity.score(caption, speech) >= 0.8)
  }

  @Test("a fala é um pedaço da legenda: ainda passa de 0,5")
  func utteranceInsideCaption() {
    let caption = "Bom dia, pessoal. Entendido, vou revisar o orçamento até sexta."
    #expect(TextSimilarity.score(caption, "Entendido, vou revisar o orçamento até sexta.") >= 0.5)
  }

  @Test("uma palavra solta não casa com uma frase inteira")
  func singleWordDoesNotMatchASentence() {
    #expect(TextSimilarity.score("Sim.", "Sim, eu mando o prazo amanhã de manhã.") < 0.5)
  }

  @Test("texto vazio ou curto demais não casa com nada")
  func emptyTexts() {
    #expect(TextSimilarity.score("", "Bom dia") == 0)
    #expect(TextSimilarity.score("a", "a") == 0)
  }

  @Test("a comparação é simétrica")
  func symmetric() {
    let first = "Eu mando o prazo amanhã."
    let second = "Eu mando o prazo amanhã, combinado?"
    #expect(TextSimilarity.score(first, second) == TextSimilarity.score(second, first))
  }
}
