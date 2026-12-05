import Foundation

/// O motor local que transcreve as faixas (ticket 23). A Apple é o padrão, até as faixas reais da
/// call decidirem (especificação, seção 7). A escolha é congelada no manifesto com as instruções,
/// ao iniciar a gravação.
public enum TranscriptionEngine: String, Codable, Sendable, CaseIterable, Identifiable {
  /// `SpeechTranscriber` do macOS 26: sem download, com dica de idioma. Não usa os termos
  /// preferidos para reconhecer (ticket 38).
  case apple
  /// Parakeet Ultra (pós-treino do Parakeet TDT 0,6B v3 da NVIDIA), pelo FluidAudio, baixado por
  /// ação explícita junto com o modelo CTC dos termos (ticket 31).
  case parakeet

  public static let `default`: TranscriptionEngine = .apple

  public var id: String { rawValue }

  /// Como a janela de Configurações chama o motor.
  public var name: String {
    switch self {
    case .apple: "Apple"
    case .parakeet: "Parakeet Ultra"
    }
  }

  /// O idioma escolhido chega ao motor. O Parakeet reconhece o idioma sozinho. Quem usa os nomes e
  /// termos preferidos para reconhecer está em `SettingsModel.termsReachEngine`.
  public var usesLanguage: Bool { self == .apple }
}
