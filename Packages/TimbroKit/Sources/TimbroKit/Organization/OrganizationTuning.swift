import Foundation

/// Os ajustes da organização que só se mudam por `defaults`, sem tela (ticket 30):
/// `organize.concurrency`, quantas chamadas ao Claude de uma reunião longa andam ao mesmo tempo, e
/// `organize.partModel`, o modelo das falas limpas. Lidos no começo de cada reunião.
public struct OrganizationTuning: Equatable, Sendable {
  public static let defaultConcurrency = 3
  /// Mais que isto só gasta o limite de pedidos.
  public static let maximumConcurrency = 8
  /// Uma chamada de cada vez, com o modelo de quem fala com o Claude: como antes do ticket 30.
  public static let serial = OrganizationTuning(concurrency: 1)

  static let concurrencyKey = "organize.concurrency"
  static let partModelKey = "organize.partModel"

  /// De 1 ao máximo.
  public let concurrency: Int
  /// `nil`: o mesmo modelo da visão geral.
  public let partModel: String?

  public init(concurrency: Int = defaultConcurrency, partModel: String? = nil) {
    self.concurrency = min(max(concurrency, 1), Self.maximumConcurrency)
    self.partModel = partModel
  }

  /// O que o `defaults write` deixou, em número ou em texto. Um valor que não é número vale como
  /// nenhum.
  public static func read(from defaults: UserDefaults) -> OrganizationTuning {
    let concurrency: Int =
      switch defaults.object(forKey: concurrencyKey) {
      case let number as NSNumber: number.intValue
      case let text as String: Int(text.trimmingCharacters(in: .whitespaces)) ?? defaultConcurrency
      default: defaultConcurrency
      }
    let model = defaults.string(forKey: partModelKey)?
      .trimmingCharacters(in: .whitespacesAndNewlines)
    return OrganizationTuning(
      concurrency: concurrency,
      // Uma chave colada aqui iria no argumento do `claude`, que qualquer processo enxerga.
      partModel: model.flatMap { $0.isEmpty || AnthropicAPI.looksLikeKey($0) ? nil : $0 })
  }
}
