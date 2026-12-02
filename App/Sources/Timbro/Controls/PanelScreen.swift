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
  /// Prancha 02 com um app de reunião escolhido: o campo do nome da outra pessoa e a linha do
  /// modelo de separação de vozes, a mais (ticket 09). Sem linhas extras, a tela é `.controls`.
  case controlsExtended(ControlsExtras)
  /// Prancha 03 · Gravação em andamento.
  case recording(Elapsed)
  /// Prancha 03 · Gravação pausada. O contador fica parado em `elapsed`; `reason` diz se veio do
  /// repouso do Mac.
  case paused(elapsed: TimeInterval, reason: PauseReason)
  /// Prancha 03 · Preparando Markdown. `progress` é o do passo atual, de 0 a 1.
  case preparing(step: ProcessingStep, progress: Double)
  /// Prancha 03 · Arquivo salvo. `note` diz por que as vozes não foram separadas, quando não foram.
  /// `canReview` mostra **Revisar falantes**: há rótulo provisório, sugestão por confirmar ou fala
  /// em dúvida (ticket 10).
  case saved(fileName: String, folder: String, note: String? = nil, canReview: Bool = false)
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
    case .controls, .controlsExtended: .controls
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
    case .controlsExtended(let extras):
      CGSize(width: Metrics.Panel.width, height: extras.panelHeight)
    case .recording, .paused: CGSize(width: Metrics.Status.width, height: 197)
    case .preparing: CGSize(width: Metrics.Status.width, height: 153)
    case .saved(_, _, let note, _):
      CGSize(width: Metrics.Status.width, height: Self.savedHeight(note: note))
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

  /// A prancha do arquivo salvo tem 182 pt; a nota de vozes não separadas ocupa duas linhas.
  static func savedHeight(note: String?) -> CGFloat { note == nil ? 182 : 182 + 34 }

  /// Progresso total da barra de **Preparando transcrição**: a transcrição ocupa quase tudo, separar
  /// as vozes (que não informa progresso) ocupa o trecho seguinte, e gravar o arquivo fecha o
  /// último.
  static func overallProgress(step: ProcessingStep, progress: Double) -> Double {
    let clamped = min(max(progress, 0), 1)
    switch step {
    case .transcribing: return clamped * 0.8
    case .separatingVoices: return 0.8 + clamped * 0.1
    case .writingMarkdown: return 0.9 + clamped * 0.1
    }
  }

  /// `pauseReason` é o motivo da pausa, que o estado `paused` não carrega. `voiceNote` é o
  /// `voiceSeparationNote` da sessão: aparece só no painel de arquivo salvo.
  init(state: SessionState, pauseReason: PauseReason? = nil, voiceNote: String? = nil) {
    switch state {
    case .ready:
      self = .controls
    case .reviewing:
      // A revisão tem janela própria; o painel fica fechado e, se a pessoa o abrir, mostra os
      // controles, que não iniciam nada enquanto a sessão está em revisão.
      self = .controls
    case .needsPermission(let missing):
      self = .permission(missing: missing)
    case .recording(let startedAt):
      self = .recording(.since(startedAt))
    case .paused(let elapsed):
      self = .paused(elapsed: elapsed, reason: pauseReason ?? .user)
    case .processing(let step, let progress):
      self = .preparing(step: step, progress: progress)
    case .saved(let file, _, let needsReview):
      self = .saved(
        fileName: file.lastPathComponent, folder: FolderLabel.make(forFile: file), note: voiceNote,
        canReview: needsReview)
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
