import Testing

@testable import TimbroKit

/// A guarda de cada pedaço (ticket 42): a limpeza só pode apagar muletas, gagueiras e o que a
/// autocorreção descartou. O que fugir disso fica com o texto original.
struct CleanupGuardTests {
  private func issues(
    _ original: String, _ cleaned: String, vocabulary: [String] = [],
    examples: [CleanupExample] = []
  ) -> Set<CleanupIssue> {
    Set(
      CleanupGuard(vocabulary: vocabulary, examples: examples)
        .issues(original: original, cleaned: cleaned))
  }

  @Test(arguments: [
    ("Hum, então a gente começa pelo cronograma, né.", "Então a gente começa pelo cronograma."),
    ("A reunião é na terça, não, quarta, às três.", "A reunião é na quarta, às três."),
    ("São doze, quer dizer, treze clientes no piloto.", "São treze clientes no piloto."),
    ("Eu eu acho que o deploy pode ser amanhã.", "Eu acho que o deploy pode ser amanhã."),
    (
      "O valor é de três mil e duzentos, ou melhor, três mil e quinhentos reais.",
      "O valor é de três mil e quinhentos reais."
    ),
    (
      "Eu vou enviar o relatório na segunda, aliás, na terça de manhã.",
      "Eu vou enviar o relatório na terça de manhã."
    ),
    (
      "Vamos marcar para o dia vinte, não, vinte e dois, pode ser?",
      "Vamos marcar para o dia vinte e dois, pode ser?"
    ),
    ("A Letícia, hum, a Letícia vai apresentar.", "A Letícia vai apresentar."),
    ("A gente, a gente ainda não tem o contrato.", "A gente ainda não tem o contrato."),
    ("Eu não, eu não vou assinar sem ler.", "Eu não vou assinar sem ler."),
    ("Tipo assim, a gente tem, né, uns cem usuários.", "A gente tem uns cem usuários."),
    ("É, eu acho que dá para entregar na sexta, né?", "Eu acho que dá para entregar na sexta."),
    ("Quantos tickets sobraram, né?", "Quantos tickets sobraram?"),
    (
      "Qual é o tipo de contrato que a Beatriz mandou?",
      "Qual é o tipo de contrato que a Beatriz mandou?"
    ),
    ("A gente vê isso aí na planilha depois.", "A gente vê isso aí na planilha depois."),
    ("Não, eu não concordo.", "Não, eu não concordo."),
  ])
  func acceptsWhatOnlyRemovesFillersStuttersAndCorrections(original: String, cleaned: String) {
    #expect(issues(original, cleaned) == [])
  }

  @Test func rejectsAHesitationLeftBehind() {
    #expect(issues("Hum, vamos começar.", "Hum, vamos começar.").contains(.leftoverHesitation))
    #expect(issues("Vamos começar, né.", "Vamos começar, né.").contains(.leftoverHesitation))
  }

  @Test func rejectsInventedWords() {
    #expect(
      issues(
        "Qual é o tipo de contrato que a Beatriz mandou?", "A Beatriz mandou um contrato novo."
      )
      .contains(.inventedWords))
  }

  @Test func toleratesOneNewWordButNotAnInventedNameNumberOrNegation() {
    #expect(issues("Vamos na reunião de quinta.", "Vamos à reunião de quinta.") == [])
    #expect(
      issues("Vamos falar do prazo amanhã.", "Vamos falar do prazo com Bruno amanhã.")
        .contains(.inventedWords))
    #expect(
      issues("Vamos falar do prazo amanhã.", "Vamos falar do prazo 3 amanhã.")
        .contains(.inventedWords))
    #expect(
      issues("A gente vai mudar o preço.", "A gente não vai mudar o preço.")
        .contains(.inventedWords))
  }

  @Test func rejectsAReorderedSentence() {
    #expect(
      issues("Envio o relatório na terça de manhã.", "Na manhã de terça envio o relatório.")
        .isEmpty == false)
  }

  @Test func rejectsACorrectionAppliedBackwards() {
    #expect(
      issues("A reunião é na terça, não, quarta.", "A reunião é na terça.")
        .contains(.lostCorrection))
  }

  @Test func rejectsADroppedCorrectionMarkerThatKeepsTheWrongValue() {
    #expect(
      issues(
        "São doze, quer dizer, treze clientes no piloto.", "São doze, treze clientes no piloto."
      )
      .contains(.lostCorrection))
    #expect(
      issues("São doze, quer dizer, treze clientes no piloto.", "Doze clientes no piloto.")
        .contains(.lostCorrection))
  }

  @Test func keepsAnUncorrectedPassageAsAcceptable() {
    #expect(
      issues("A reunião é na terça, não, quarta.", "A reunião é na terça, não, quarta.") == [])
  }

  @Test func rejectsRemovedContent() {
    #expect(
      issues(
        "Não, eu não concordo, a gente tem que testar antes.", "Não, a gente tem que testar antes."
      ).isEmpty == false)
    #expect(
      issues(
        "Eu acho que o deploy do servidor novo pode ficar para amanhã cedo.",
        "O deploy pode ficar para amanhã."
      ).contains(.removedContent))
  }

  @Test func rejectsALostNegationNumberOrName() {
    #expect(
      issues("A gente não vai mudar o preço agora.", "A gente vai mudar o preço agora.")
        .contains(.lostNegation))
    #expect(
      issues("O orçamento ficou em quarenta mil reais.", "O orçamento ficou em mil reais.")
        .contains(.lostNumber))
    #expect(
      issues("Pode mandar o contrato para a Camila hoje.", "Pode mandar o contrato para a hoje.")
        .contains(.lostName))
    #expect(
      issues(
        "Vamos revisar o kubernetes nesta semana.", "Vamos revisar nesta semana.",
        vocabulary: ["Kubernetes"]
      ).contains(.lostName))
  }

  @Test func rejectsAQuestionThatBecameAStatementAndTheOpposite() {
    #expect(
      issues("Quem fica responsável pelo Figma?", "Quem fica responsável pelo Figma.")
        .contains(.changedQuestion))
    #expect(
      issues("Você vai amanhã cedo.", "Você vai amanhã cedo?").contains(.changedQuestion))
  }

  @Test func rejectsAnAnswerThatCopiesTheExample() {
    let example = CleanupExample(
      input: "Hum, a Paula vai mandar o boleto na quinta.",
      output: "A Paula vai mandar o boleto na quinta.")
    #expect(
      issues(
        "Vamos ver o cronograma.", "A Paula vai mandar o boleto na quinta.", examples: [example]
      )
      .contains(.copiedExample))
  }

  @Test func rejectsAnEmptyAnswer() {
    #expect(issues("Hum, é.", "") == [.empty])
    #expect(issues("Hum, é.", " . ").contains(.empty))
  }

  @Test func rejectsATranslation() {
    #expect(
      issues("Vamos falar do orçamento amanhã cedo.", "Let's talk about the budget tomorrow.")
        .contains(.inventedWords))
  }

  /// Os casos de saída esperada do conjunto versionado: o que a pessoa quereria não é recusado.
  @Test func acceptsAlmostEveryExpectedOutputOfTheSet() throws {
    let cases = try CleanupEvaluationSet.load()
    let rejected = cases.filter { !issues($0.fala, $0.limpa).isEmpty }.map(\.id)
    #expect(rejected.count <= 2, "recusadas: \(rejected.joined(separator: ", "))")
  }
}
