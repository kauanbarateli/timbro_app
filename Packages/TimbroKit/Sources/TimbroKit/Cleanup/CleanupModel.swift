import Foundation

/// Se o modelo do Mac pode limpar agora e, se não, por quê.
public enum CleanupAvailability: String, Codable, Equatable, Sendable {
  case available
  case deviceNotEligible
  /// O Apple Intelligence está desligado nos Ajustes do Sistema.
  case intelligenceOff
  /// O modelo ainda está sendo baixado ou preparado pelo macOS.
  case modelNotReady
  case languageUnsupported
  case unavailable
}

/// O modelo que limpa um trecho de cada vez. O de verdade é o do Mac (`AppleCleanupModel`);
/// testes e o modo falso usam outro.
public protocol CleanupModel: Sendable {
  func availability(for locale: Locale) -> CleanupAvailability
  /// A resposta crua do modelo para um trecho.
  func clean(_ text: String) async throws -> String
}
