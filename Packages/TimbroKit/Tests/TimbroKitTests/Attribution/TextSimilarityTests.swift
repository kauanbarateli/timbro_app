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

  // Na reunião real de 02/12, o Meet reescrevia a legenda e a extensão reenviava o bloco inteiro,
  // de até 500 caracteres, enquanto a fala do motor era curta, ou o contrário: uma fala de 90 s
  // contra uma legenda de uma frase. O tamanho diferente não pode derrubar a semelhança.

  @Test("um bloco longo de legenda que contém a fala casa com ela")
  func longCaptionBlockContainsTheUtterance() {
    let block =
      "Bom dia, pessoal, obrigado por entrarem. Antes de tudo, a pauta de hoje tem três itens. "
      + "Primeiro o cronograma da entrega, depois o orçamento e por fim as contratações. "
      + "Sobre o cronograma, a equipe terminou a primeira parte ontem à noite. "
      + "Entendido, vou revisar o orçamento até sexta e mando para vocês. "
      + "Sobre as contratações, temos duas vagas abertas e uma entrevista amanhã."
    #expect(
      TextSimilarity.score(block, "Entendido, vou revisar o orçamento até sexta e mando para vocês")
        >= 0.5)
  }

  @Test("uma fala longa que contém a legenda casa com ela")
  func longUtteranceContainsTheCaption() {
    let speech =
      "Então, como eu estava dizendo, o cliente pediu mais tempo para aprovar o layout. "
      + "A gente combinou que a primeira versão sai na quinta, com as telas principais. "
      + "Depois disso, o time de dados entra para ligar os relatórios na semana seguinte."
    #expect(
      TextSimilarity.score("a primeira versão sai na quinta, com as telas principais", speech)
        >= 0.5)
  }

  @Test("uma fala longa não casa com a legenda de outro assunto só por usar as mesmas palavras")
  func longUtteranceDoesNotMatchAnotherTopic() {
    let speech =
      "Então, como eu estava dizendo, o cliente pediu mais tempo para aprovar o layout. "
      + "A gente combinou que a primeira versão sai na quinta, com as telas principais. "
      + "Depois disso, o time de dados entra para ligar os relatórios na semana seguinte."
    #expect(
      TextSimilarity.score("o orçamento de marketing fecha na sexta com a diretoria", speech)
        < 0.5)
  }

  @Test("plural no motor e singular na legenda contam como a mesma palavra")
  func pluralAndSingularMatch() {
    #expect(
      TextSimilarity.score(
        "vou mandar os relatórios amanhã cedo", "vou mandar o relatório amanhã cedo") >= 0.5)
  }
}
