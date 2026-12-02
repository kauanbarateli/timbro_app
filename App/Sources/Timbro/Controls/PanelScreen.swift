import Foundation
import TimbroKit

/// O que o painel mostra. Cada tela é um quadro das pranchas 02 e 03; o painel troca de tela
/// quando a sessão muda de estado.
enum PanelScreen: Equatable {
  /// O contador corre desde `startedAt`, ou fica parado num valor, para as capturas de verificação.
  enum Elapsed: Equatable {
    case since(Date)
    case fixed(TimeInterval)
  }

  /// Prancha 02 · Controles rápidos.
  case controls
  /// Prancha 03 · Gravação em andamento.
  case recording(Elapsed)
  /// Prancha 03 · Gravação pausada. O contador fica parado em `elapsed`; `reason` diz se veio do
  /// repouso do Mac.
  case paused(elapsed: TimeInterval, reason: PauseReason)
  /// Prancha 03 · Preparando Markdown. `progress` é o do passo atual, de 0 a 1.
  case preparing(step: ProcessingStep, progress: Double)
  /// Prancha 03 · Arquivo salvo.
  case saved(fileName: String, folder: String)
  /// Prancha 02 · Permissão de áudio. `missing` diz qual falta: microfone, áudio do sistema ou as
  /// duas.
  case permission(missing: Set<Permission>)
  /// No layout da permissão, com ícone de atenção (prancha 10, especificação 13).
  case failure(title: String, message: String, canRetry: Bool)

  /// Qual tela é, sem os valores que mudam dentro dela. O painel só faz fundido entre telas
  /// diferentes, e não a cada ponto do progresso.
  enum Kind: Hashable {
    case controls, recording, paused, preparing, saved, permission, failure
  }

  var kind: Kind {
    switch self {
    case .controls: .controls
    case .recording: .recording
    case .paused: .paused
    case .preparing: .preparing
    case .saved: .saved
    case .permission: .permission
    case .failure: .failure
    }
  }

  /// Tamanho do painel, sem a margem da sombra, medido nas pranchas (1 pt = 1 px).
  var size: CGSize {
    switch self {
    case .controls: CGSize(width: Metrics.Panel.width, height: Metrics.Panel.height)
    case .recording, .paused: CGSize(width: Metrics.Status.width, height: 197)
    case .preparing: CGSize(width: Metrics.Status.width, height: 153)
    case .saved: CGSize(width: Metrics.Status.width, height: 182)
    case .permission: CGSize(width: Metrics.Panel.width, height: 198)
    case .failure: CGSize(width: Metrics.Panel.width, height: 190)
    }
  }

  var cornerRadius: CGFloat {
    switch self {
    case .recording, .paused, .preparing, .saved: Metrics.Status.cornerRadius
    default: Metrics.Panel.cornerRadius
    }
  }

  /// Progresso total da barra de **Preparando transcrição**: a transcrição ocupa quase tudo, e
  /// gravar o arquivo fecha o último trecho.
  static func overallProgress(step: ProcessingStep, progress: Double) -> Double {
    let clamped = min(max(progress, 0), 1)
    switch step {
    case .transcribing: return clamped * 0.9
    case .writingMarkdown: return 0.9 + clamped * 0.1
    }
  }

  /// `pauseReason` é o motivo da pausa, que o estado `paused` não carrega.
  init(state: SessionState, pauseReason: PauseReason? = nil) {
    switch state {
    case .ready:
      self = .controls
    case .needsPermission(let missing):
      self = .permission(missing: missing)
    case .recording(let startedAt):
      self = .recording(.since(startedAt))
    case .paused(let elapsed):
      self = .paused(elapsed: elapsed, reason: pauseReason ?? .user)
    case .processing(let step, let progress):
      self = .preparing(step: step, progress: progress)
    case .saved(let file, _, _):
      self = .saved(fileName: file.lastPathComponent, folder: FolderLabel.make(forFile: file))
    case .failed(let reason, let recoverable):
      let title =
        switch reason {
        case .capture, .storage: "Não foi possível gravar"
        case .transcription: "Não foi possível transcrever"
        case .export: "Não foi possível salvar"
        }
      self = .failure(title: title, message: reason.message, canRetry: recoverable)
    }
  }

  /// Telas de resultado que aparecem sozinhas, mesmo com o painel fechado: a pessoa precisa saber
  /// que a gravação terminou, falhou ou não tem permissão. A pausa do repouso também: sem ela, a
  /// reunião seguiria sem gravar, e a pessoa não saberia.
  var opensItself: Bool {
    switch self {
    case .saved, .permission, .failure: true
    case .paused(_, let reason): reason == .systemSleep
    default: false
    }
  }
}
