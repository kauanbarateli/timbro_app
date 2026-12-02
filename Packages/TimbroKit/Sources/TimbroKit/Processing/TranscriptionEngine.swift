import Foundation

/// O motor local que transcreve as faixas (ticket 23). A Apple é o padrão, até as faixas reais da
/// call decidirem (especificação, seção 7). A escolha é congelada no manifesto com as instruções,
/// ao iniciar a gravação.
public enum TranscriptionEngine: String, Codable, Sendable, CaseIterable, Identifiable {
  /// `SpeechTranscriber` do macOS 26: sem download, com dica de idioma e vocabulário.
  case apple
  /// Parakeet TDT 0,6B v3 (NVIDIA), pelo FluidAudio: 469 MB baixados por ação explícita.
  case parakeet

  public static let `default`: TranscriptionEngine = .apple

  public var id: String { rawValue }

  /// Como a janela de Configurações chama o motor.
  public var name: String {
    switch self {
    case .apple: "Apple"
    case .parakeet: "Parakeet v3"
    }
  }

  /// O idioma escolhido e os nomes e termos preferidos chegam ao motor. O Parakeet ainda não os
  /// usa: reconhece o idioma sozinho e não recebe vocabulário.
  public var usesLanguageAndTerms: Bool { self == .apple }
}
