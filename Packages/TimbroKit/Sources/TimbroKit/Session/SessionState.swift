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

/// Por que a gravação está pausada. Vai ao manifesto e ao painel (o repouso do Mac mostra o motivo).
public enum PauseReason: String, Equatable, Sendable, Codable {
  /// A pessoa tocou em **Pausar**.
  case user
  /// O Mac entrou em repouso. Continuar é manual.
  case systemSleep
}

/// Por que a gravação acabou antes de a pessoa encerrar.
public enum StopReason: String, Equatable, Sendable, Codable {
  /// O disco ficou com menos de 200 MB livres.
  case diskFull
}

/// Os estados do ciclo da sessão (especificação, seção 5) que os tickets 05 a 07 e 10 cobrem.
/// Exportação pendente e sessão interrompida entram no ticket 08.
public enum SessionState: Equatable, Sendable {
  case ready
  case needsPermission(missing: Set<Permission>)
  /// `startedAt` é o início **efetivo**: a cada pausa ele anda para a frente, para que
  /// "agora menos `startedAt`" seja o tempo gravado, sem as pausas. O início real da sessão fica
  /// no manifesto.
  case recording(startedAt: Date)
  /// Gravação pausada. `elapsed` é o tempo gravado até a pausa, em segundos.
  case paused(elapsed: TimeInterval)
  case processing(step: ProcessingStep, progress: Double)
  /// `needsReview`: há grupo sem nome confirmado ou fala em dúvida, e o painel oferece **Revisar
  /// falantes**.
  case saved(file: URL, version: Int, needsReview: Bool)
  /// A janela de revisão de falantes está aberta (ticket 10). O painel fica fechado.
  case reviewing
  case failed(reason: SessionFailure, recoverable: Bool)

  /// Nome estável do estado, o mesmo que o manifesto grava.
  public var kind: String {
    switch self {
    case .ready: "ready"
    case .needsPermission: "needsPermission"
    case .recording: "recording"
    case .paused: "paused"
    case .processing: "processing"
    case .saved: "saved"
    case .reviewing: "reviewing"
    case .failed: "failed"
    }
  }
}
