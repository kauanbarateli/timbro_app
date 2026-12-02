import Foundation

/// Saída bruta do motor de transcrição: texto com início e fim, em segundos da faixa.
public struct Segment: Equatable, Sendable, Codable {
  public var start: TimeInterval
  public var end: TimeInterval
  public var text: String

  public init(start: TimeInterval, end: TimeInterval, text: String) {
    self.start = start
    self.end = end
    self.text = text
  }
}

public enum TranscriptionError: Error, Equatable, Sendable, LocalizedError {
  /// O Mac não oferece transcrição de fala.
  case unavailable
  /// O idioma não está entre os que o motor aceita. O valor é o idioma em BCP 47.
  case languageUnsupported(String)
  /// O motor aceita o idioma, mas o modelo não foi instalado.
  case modelMissing(String)
  case failed(String)

  public var errorDescription: String? {
    switch self {
    case .unavailable: "Este Mac não oferece transcrição de fala."
    case .languageUnsupported(let language):
      "O idioma \(language) não é aceito pelo motor de transcrição."
    case .modelMissing(let language): "O modelo de fala para \(language) não está instalado."
    case .failed(let reason): "A transcrição falhou: \(reason)"
    }
  }
}

/// Faixa de áudio para trechos com tempo (especificação, seção 4.1). Cada motor fica atrás
/// desta interface, porque a Prova A2 (ticket 04) é quem escolhe o definitivo.
public protocol Transcriber: Sendable {
  /// Transcreve a faixa inteira. `progress` recebe a fração do áudio já transcrita, de 0 a 1,
  /// em qualquer thread. É o que alimenta a barra de **Preparando transcrição**.
  func transcribe(
    track: URL, language: Locale, vocabulary: [String],
    progress: @escaping @Sendable (Double) -> Void
  ) async throws -> [Segment]
}

extension Transcriber {
  public func transcribe(track: URL, language: Locale, vocabulary: [String]) async throws
    -> [Segment]
  {
    try await transcribe(track: track, language: language, vocabulary: vocabulary) { _ in }
  }
}

/// Fração do áudio já transcrita.
public enum TranscriptionProgress {
  public static func fraction(processed: TimeInterval, total: TimeInterval) -> Double {
    guard total > 0, processed.isFinite else { return 0 }
    return min(max(processed / total, 0), 1)
  }
}

/// Compara idiomas por BCP 47, porque o motor devolve `pt_BR` e a configuração diz `pt-BR`.
public enum LocaleMatching {
  public static func firstMatch(for target: Locale, in candidates: [Locale]) -> Locale? {
    let wanted = key(target)
    return candidates.first { key($0) == wanted }
  }

  private static func key(_ locale: Locale) -> String {
    locale.identifier(.bcp47).lowercased()
  }
}
