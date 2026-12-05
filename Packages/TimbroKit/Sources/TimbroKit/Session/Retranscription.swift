import Foundation

/// **Transcrever de novo** (ticket 43): o motor que a pessoa escolhe para ouvir outra vez a mesma
/// gravação, enquanto o áudio ainda está no disco.
public enum RetranscriptionChoice: String, Codable, Sendable, CaseIterable {
  /// A Apple, por arquivo.
  case apple
  /// O Parakeet que está no disco: o Ultra, ou o v3 de quem só tem ele.
  case parakeet
  /// O serviço na nuvem, quando está ligado, confirmado e com chave.
  case cloud
}

/// Um motor oferecido, como o painel e a revisão o mostram.
public struct RetranscriptionOption: Equatable, Sendable, Identifiable {
  public var choice: RetranscriptionChoice
  /// "Apple", "Parakeet Ultra", "Nuvem (AssemblyAI)".
  public var name: String
  /// "cerca de 2 min", ou o que se sabe da espera.
  public var detail: String

  public var id: RetranscriptionChoice { choice }

  public init(choice: RetranscriptionChoice, name: String, detail: String) {
    self.choice = choice
    self.name = name
    self.detail = detail
  }

  /// O que o VoiceOver lê no botão do motor.
  public var accessibilityLabel: String { "Transcrever de novo: \(name), \(detail)" }
}

/// O que a **Transcrever de novo** tem a dizer agora, para o painel e o VoiceOver.
public enum RetranscriptionStatus: Equatable, Sendable {
  case none
  /// Em andamento, com o motor.
  case running(engine: String)
  /// O app fechou no meio, e ela é oferecida ao reabrir.
  case interrupted
  /// Terminou: o que o painel salvo diz, e se não saiu.
  case finished(note: String, failed: Bool)
}

/// O pedido de uma nova transcrição. Vai no manifesto enquanto ela anda, e é por ele que uma queda no
/// meio é retomada. As instruções congeladas da gravação continuam como estavam: este pedido, a
/// escolha explícita de outro motor, só vale para essa passada.
struct RetranscriptionRequest: Codable, Equatable, Sendable {
  var choice: RetranscriptionChoice
  /// Com o Parakeet, o modelo escolhido.
  var parakeetModel: ParakeetVersion? = nil
  /// Com a nuvem, o serviço, a região e o modelo.
  var cloud: CloudSettings? = nil

  /// O motor como o painel o chama.
  var name: String {
    switch choice {
    case .apple: "Apple"
    case .parakeet: parakeetModel == .v3 ? "Parakeet v3" : "Parakeet Ultra"
    case .cloud: "Nuvem (AssemblyAI)"
    }
  }

  /// "com a Apple", "com o Parakeet Ultra", "na nuvem".
  var phrase: String {
    switch choice {
    case .apple: "com a Apple"
    case .parakeet: "com o \(name)"
    case .cloud: "na nuvem"
    }
  }

  /// Como o motor deve ouvir: as instruções congeladas, com o motor deste pedido. A nuvem não usa o
  /// motor local.
  func applied(to instructions: LocalInstructions) -> LocalInstructions {
    var result = instructions
    switch choice {
    case .apple:
      result.engine = .apple
      result.parakeetModel = nil
    case .parakeet:
      result.engine = .parakeet
      result.parakeetModel = parakeetModel
    case .cloud:
      break
    }
    return result
  }
}

/// Quanto uma nova transcrição deve demorar, pelas medidas de `docs/evidencias/43` num M5. Serve
/// só para a pessoa saber se espera um instante ou vai tomar um café.
enum RetranscriptionEstimate {
  /// Segundos de trabalho por segundo de áudio, somadas as duas faixas.
  static func rate(for request: RetranscriptionRequest, hasTerms: Bool) -> Double? {
    switch request.choice {
    case .apple: Rate.apple
    case .parakeet:
      request.parakeetModel == .v3 ? Rate.v3 : hasTerms ? Rate.ultraWithTerms : Rate.ultra
    // Depende da rede e da fila do serviço: não há o que prometer.
    case .cloud: nil
    }
  }

  /// As medianas numa faixa de 1 h, arredondadas para cima: Apple 33 s, Parakeet 9 s, Ultra com
  /// termos 14 s e separação de vozes 24 s.
  private enum Rate {
    static let apple = 0.01
    static let v3 = 0.003
    static let ultra = 0.003
    static let ultraWithTerms = 0.004
    /// A separação de vozes, quando não há turnos salvos.
    static let separation = 0.007
  }

  /// "cerca de 2 min". `separating` é o tamanho da faixa remota que ainda precisa das vozes.
  static func text(
    for request: RetranscriptionRequest, audio: TimeInterval, separating: TimeInterval = 0,
    hasTerms: Bool = false
  ) -> String? {
    guard let rate = rate(for: request, hasTerms: hasTerms) else { return nil }
    return spoken(audio * rate + separating * Rate.separation)
  }

  /// Abaixo de 45 s, "menos de 1 min"; daí para cima, arredonda para o minuto de cima.
  static func spoken(_ seconds: TimeInterval) -> String {
    guard seconds >= 45 else { return "menos de 1 min" }
    let minutes = Int((seconds / 60).rounded(.up))
    guard minutes >= 60 else { return "cerca de \(minutes) min" }
    return String(format: "cerca de %d h %02d min", minutes / 60, minutes % 60)
  }
}
