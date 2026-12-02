import Foundation

/// As etapas reais do processamento, na ordem em que acontecem. `separatingVoices` só existe
/// quando há faixa remota e um diarizador. `suggestingNames` entra com o ticket 14.
public enum ProcessingStep: String, Equatable, Sendable {
  case transcribing
  case separatingVoices
  case writingMarkdown
}

public enum SessionFailure: Equatable, Sendable {
  /// O microfone não abriu.
  case capture(String)
  /// Não foi possível criar a pasta ou a faixa da sessão.
  case storage(String)
  case transcription(String)
  case export(String)

  /// Texto curto para o painel.
  public var message: String {
    switch self {
    case .capture(let reason), .storage(let reason), .transcription(let reason),
      .export(let reason):
      reason
    }
  }

  var kind: String {
    switch self {
    case .capture: "capture"
    case .storage: "storage"
    case .transcription: "transcription"
    case .export: "export"
    }
  }
}

/// Os estados do ciclo da sessão (especificação, seção 5) que o ticket 05 cobre. Pausa, revisão,
/// exportação pendente e sessão interrompida entram nos tickets 07, 08 e 10.
public enum SessionState: Equatable, Sendable {
  case ready
  case needsPermission(missing: Set<Permission>)
  case recording(startedAt: Date)
  case processing(step: ProcessingStep, progress: Double)
  case saved(file: URL, version: Int, needsReview: Bool)
  case failed(reason: SessionFailure, recoverable: Bool)

  /// Nome estável do estado, o mesmo que o manifesto grava.
  public var kind: String {
    switch self {
    case .ready: "ready"
    case .needsPermission: "needsPermission"
    case .recording: "recording"
    case .processing: "processing"
    case .saved: "saved"
    case .failed: "failed"
    }
  }
}
