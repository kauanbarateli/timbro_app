import Foundation

/// As etapas reais do processamento, na ordem em que acontecem. `separatingVoices` só existe
/// quando há faixa remota e um diarizador. `suggestingNames` entra com o ticket 14.
/// `transcribingInCloud` é o envio e a espera da nuvem (ticket 34); se ela não responde, a sessão
/// volta a `transcribing`, com o motor local.
public enum ProcessingStep: String, Equatable, Sendable {
  case transcribingInCloud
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

  /// O título do painel de falha, o mesmo que o VoiceOver anuncia.
  public var title: String {
    switch self {
    case .capture, .storage: "Não foi possível gravar"
    case .transcription: "Não foi possível transcrever"
    case .export: "Não foi possível salvar"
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

/// Por que o arquivo não pôde ser gravado na pasta de destino. O painel oferece **Escolher outro
/// local**, que exporta o documento já processado sem reprocessar.
public enum ExportFailure: Equatable, Sendable {
  /// A pasta sumiu (apagada, volume removido) ou o caminho não é uma pasta.
  case folderUnavailable(path: String)
  /// A pasta existe, mas o arquivo não pôde ser gravado nela (sem permissão, disco).
  case writeFailed(path: String)

  init(_ error: ExportError) {
    switch error {
    case .folderUnavailable(let path): self = .folderUnavailable(path: path)
    case .writeFailed(let path, _): self = .writeFailed(path: path)
    }
  }

  /// A pasta de destino que falhou.
  public var folder: URL {
    switch self {
    case .folderUnavailable(let path), .writeFailed(let path):
      URL(fileURLWithPath: path, isDirectory: true)
    }
  }

  /// Texto curto para o painel.
  public var message: String {
    switch self {
    case .folderUnavailable: "A pasta de destino não está disponível."
    case .writeFailed: "Não foi possível gravar na pasta de destino."
    }
  }
}

/// Os estados do ciclo da sessão (especificação, seção 5).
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
  /// O texto está pronto e guardado, mas a pasta de destino não serve. **Escolher outro local**.
  case exportPending(reason: ExportFailure)
  /// A janela de revisão de falantes está aberta (ticket 10). O painel fica fechado.
  case reviewing
  case failed(reason: SessionFailure, recoverable: Bool)
  /// Ao abrir o app havia uma gravação que parou no meio: **Processar o que foi gravado** ou
  /// **Descartar**. `Session.recovery` diz do que se trata.
  case interrupted(sessionID: UUID)

  /// Nome estável do estado, o mesmo que o manifesto grava.
  public var kind: String {
    switch self {
    case .ready: "ready"
    case .needsPermission: "needsPermission"
    case .recording: "recording"
    case .paused: "paused"
    case .processing: "processing"
    case .saved: "saved"
    case .exportPending: "exportPending"
    case .reviewing: "reviewing"
    case .failed: "failed"
    case .interrupted: "interrupted"
    }
  }
}
