import Foundation

/// Um exemplo do pedido: a fala e como ela deve sair.
public struct CleanupExample: Equatable, Sendable {
  public let input: String
  public let output: String

  public init(input: String, output: String) {
    self.input = input
    self.output = output
  }
}

/// O pedido ao modelo do Mac. O escolhido pela medição é o `standard`.
public struct CleanupPrompt: Equatable, Sendable {
  public enum ExampleStyle: Equatable, Sendable {
    /// Os exemplos escritos dentro das instruções.
    case inline
    /// Os exemplos como conversa já acontecida.
    case turns
  }

  public var instructions: String
  public var examples: [CleanupExample]
  public var style: ExampleStyle

  public init(
    instructions: String, examples: [CleanupExample] = [], style: ExampleStyle = .inline
  ) {
    self.instructions = instructions
    self.examples = examples
    self.style = style
  }

  /// As instruções como vão ao modelo, com os exemplos escritos nelas quando é esse o estilo.
  public var composedInstructions: String {
    guard style == .inline, !examples.isEmpty else { return instructions }
    let list = examples.map { "Fala: \($0.input)\nLimpa: \($0.output)" }
    return instructions + "\n\nExemplos:\n" + list.joined(separator: "\n\n")
  }

  public static let looseInstructions = """
    Você limpa a transcrição de uma reunião em português do Brasil. Receberá uma fala.
    Devolva a mesma fala, apenas limpa:
    - tire hesitações e muletas, como "hum", "ah", "é", "né", "tipo" e "aí", quando não têm sentido;
    - quando a pessoa se corrige ("na terça, não, quarta"), deixe só a versão corrigida;
    - tire palavras repetidas por gagueira;
    - ajuste a pontuação e as maiúsculas.
    Não resuma, não reescreva, não troque palavras, não acrescente nada e não traduza.
    Responda só com a fala limpa.
    """

  public static let strictInstructions = """
    Você apaga muletas de uma fala transcrita em português do Brasil. Copie a fala palavra por \
    palavra, na mesma ordem, e apague só:
    1. hesitações: "hum", "ah", "ahn", "né", e "tipo", "aí" e "é" quando não fazem sentido;
    2. a parte errada de uma autocorreção: em "na terça, não, quarta", fica "na quarta";
    3. uma palavra repetida por gagueira: "eu eu acho" fica "eu acho".
    Todas as outras palavras ficam, sem trocar nenhuma. Responda só com a fala.
    """

  public static let englishInstructions = """
    You clean up Brazilian Portuguese meeting transcripts. You get one utterance. Copy it word for \
    word, in the same order, in Portuguese, and only delete: filler sounds ("hum", "ah", "né", and \
    "tipo", "aí", "é" when they carry no meaning), the discarded part of a self-correction (in "na \
    terça, não, quarta", keep "na quarta"), and stuttered repeated words. Never translate, \
    summarize, rephrase, or add words. Reply with the utterance only.
    """

  /// O pedido escolhido pela medição (`docs/evidencias/42/medicoes.md`): as instruções estritas
  /// com um exemplo dado como conversa já acontecida.
  public static let standard = CleanupPrompt(
    instructions: strictInstructions, examples: [defaultExamples[0]], style: .turns)

  public static let defaultExamples = [
    CleanupExample(
      input: "Hum, então a Paula, tipo, vai mandar o boleto na segunda, não, na quinta, né.",
      output: "Então a Paula vai mandar o boleto na quinta."),
    CleanupExample(
      input: "É, eu eu acho que o servidor, aí, está pronto.",
      output: "Eu acho que o servidor está pronto."),
  ]
}
