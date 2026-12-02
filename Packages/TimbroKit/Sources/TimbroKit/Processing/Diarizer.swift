import Foundation

/// Trecho contínuo em que uma voz fala na faixa remota, como o diarizador o delimita. O `group`
/// identifica a voz só dentro desta faixa: quem decide **Participante N** é a montagem
/// (especificação, seção 7).
public struct VoiceTurn: Equatable, Sendable, Codable {
  public var group: String
  public var start: TimeInterval
  public var end: TimeInterval

  public init(group: String, start: TimeInterval, end: TimeInterval) {
    self.group = group
    self.start = start
    self.end = end
  }
}

public enum DiarizationError: Error, Equatable, Sendable, LocalizedError {
  /// O modelo de separação de vozes não foi baixado. O processamento nunca o baixa sozinho.
  case modelMissing
  case failed(String)

  public var errorDescription: String? {
    switch self {
    case .modelMissing: "O modelo de separação de vozes ainda não foi baixado."
    case .failed(let reason): "A separação de vozes falhou: \(reason)"
    }
  }
}

/// Faixa remota para turnos por grupo de voz (especificação, seção 4.1). Só a faixa remota passa
/// por aqui: o microfone é sempre **Você**. Uma faixa sem fala devolve `[]`.
public protocol Diarizer: Sendable {
  func diarize(track: URL) async throws -> [VoiceTurn]
}
