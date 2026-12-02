import Foundation

/// Atrasos, limiares e pesos da atribuição de nomes (especificação, seção 9). Os valores padrão são
/// os da especificação; a Prova B os calibra com dados reais, sem mexer no algoritmo.
public struct AttributionRules: Equatable, Sendable {
  // MARK: Intervalos de evidência (passo 1)

  /// O indicador de fala do Meet acende depois da voz. O intervalo de um `speaking` anda esta
  /// duração para trás.
  public var speakingDelay: TimeInterval = 0.3
  /// A legenda aparece depois da fala (inclui os 700 ms em que a extensão espera o bloco parar de
  /// mudar). O intervalo da legenda termina no seu horário menos isto.
  public var captionDelay: TimeInterval = 1.5
  /// Quantos caracteres por segundo a fala tem, para estimar quanto tempo a legenda cobre.
  public var captionCharactersPerSecond: Double = 14

  // MARK: Voto por fala (passo 2)

  /// Falas mais curtas que isto não votam: não dá para separar o que foi dito de quem acendeu.
  public var minimumUtteranceDuration: TimeInterval = 1
  /// A fatia da sobreposição com evidências que um nome precisa cobrir para receber o voto.
  public var coverageShare: Double = 0.6
  /// Quanto a legenda precisa parecer com a fala (0 a 1) para valer mais votos.
  public var captionSimilarity: Double = 0.5
  /// Votos do nome que cobre a fala pelo tempo.
  public var timingVotes: Int = 1
  /// Votos do nome da legenda que parece com a fala.
  public var captionVotes: Int = 2

  // MARK: Sugestão por grupo (passo 3)

  /// Falas distintas, no mínimo, com voto para o nome.
  public var minimumUtterances: Int = 3
  /// A fatia dos votos do grupo que o nome precisa ter.
  public var voteShare: Double = 0.8

  // MARK: Aplicação (passo 7, **[Q2]**)

  /// A sugestão que passa entra no primeiro `.md`. Desligado, todas aparecem só na revisão (o
  /// resultado da Prova B entre 80% e 95% de precisão).
  public var appliesToDocument: Bool = true

  // MARK: Você (passo 5)

  /// Como o próprio Meet chama quem está no microfone. Sinais com estes nomes, ou com o nome de
  /// exibição configurado, não valem para a faixa remota.
  public var ownLabels: Set<String> = ["Você", "You"]

  public init() {}
}
