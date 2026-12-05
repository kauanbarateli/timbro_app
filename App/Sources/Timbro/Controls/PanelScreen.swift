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
  /// `retranscribingWith` é o motor de uma **Transcrever de novo** (ticket 43), com **Cancelar**.
  case preparing(step: ProcessingStep, progress: Double, retranscribingWith: String? = nil)
  /// Prancha 03 · Arquivo salvo. `note` diz o andamento da organização pelo Claude, o motor que fez
  /// o texto e por que as vozes não foram separadas. `canReview` mostra **Revisar falantes**: há
  /// rótulo provisório, sugestão por confirmar ou fala em dúvida (ticket 10).
  /// `canRetryOrganization` mostra **Tentar de novo**: a organização falhou (ticket 24).
  /// `offersNewRecording` mostra **Nova gravação**: há organização a mostrar, e dá para começar a
  /// próxima sem fechá-la (ticket 26).
  case saved(
    fileName: String, folder: String, note: String? = nil, canReview: Bool = false,
    canRetryOrganization: Bool = false, offersNewRecording: Bool = false,
    offersRetranscription: Bool = false)
  /// A escolha do motor de **Transcrever de novo…**, no lugar do arquivo salvo (ticket 43).
  case retranscriptionChoice(options: [RetranscriptionOption])
  /// Prancha 02 · Permissão de áudio. `missing` diz qual falta: microfone, áudio do sistema ou as
  /// duas.
  case permission(missing: Set<Permission>)
  /// No layout da permissão, com ícone de atenção (prancha 10, especificação 13).
  case failure(title: String, message: String, canRetry: Bool)
  /// Ao abrir o app havia uma gravação que parou no meio (ticket 08): **Processar o que foi
  /// gravado** ou **Descartar**. `message` diz quando foi e quanto áudio sobrou.
  case interrupted(message: String)
  /// O app fechou no meio de uma **Transcrever de novo** (ticket 43): **Continuar** ou **Manter a
  /// anterior**.
  case retranscriptionInterrupted(message: String)
  /// A pasta de destino não serve (ticket 08): **Escolher outro local**. A transcrição está
  /// guardada. `message` diz qual pasta falhou.
  case exportPending(message: String)
  /// Um aviso solto, no layout da permissão: as sessões antigas que a retenção apagou.
  case notice(title: String, message: String)
  /// A organização pelo Claude de uma reunião já fechada falhou (ticket 24): **Tentar de novo** ou
  /// **Entendi**. `message` diz qual reunião e por quê.
  case organizationFailed(message: String)

  /// Qual tela é, sem os valores que mudam dentro dela. O painel só faz fundido entre telas
  /// diferentes, e não a cada ponto do progresso.
  enum Kind: Hashable {
    case controls, recording, paused, preparing, saved, permission, failure
    case interrupted, exportPending, notice, retranscriptionChoice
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
    case .interrupted, .retranscriptionInterrupted: .interrupted
    case .exportPending: .exportPending
    case .notice, .organizationFailed: .notice
    case .retranscriptionChoice: .retranscriptionChoice
    }
  }

  /// O título dos avisos soltos, que o VoiceOver anuncia quando aparecem.
  var noticeTitle: String? {
    switch self {
    case .notice(let title, _): title
    case .organizationFailed: NoticeScreen.Content.organizationFailedTitle
    default: nil
    }
  }

  /// As linhas a mais da tela de controles; nenhuma nas outras telas.
  var controlsExtras: ControlsExtras {
    if case .controlsExtended(let extras) = self { extras } else { .none }
  }

  /// Tamanho do painel, sem a margem da sombra, medido nas pranchas (1 pt = 1 px).
  var size: CGSize {
    switch self {
    case .controls: CGSize(width: Metrics.Panel.width, height: Metrics.Panel.height)
    case .controlsExtended(let extras):
      CGSize(width: Metrics.Panel.width, height: extras.panelHeight)
    case .recording, .paused:
      CGSize(width: Metrics.Status.width, height: Metrics.Status.recordingHeight)
    case .preparing(_, _, let retranscribing):
      CGSize(
        width: Metrics.Status.width,
        height: PreparingScreen.height(retranscribing: retranscribing != nil))
    case .saved(_, _, let note, _, let canRetry, let offersNew, let offersRetranscription):
      CGSize(
        width: Metrics.Status.width,
        height: Self.savedHeight(
          note: note,
          linkRows: Self.savedLinkRows(
            hasOrganizationLinks: canRetry || offersNew,
            offersRetranscription: offersRetranscription)))
    case .retranscriptionChoice(let options):
      CGSize(
        width: Metrics.Status.width,
        height: RetranscriptionChoiceScreen.height(options: options.count))
    case .permission: CGSize(width: Metrics.Panel.width, height: 198)
    case .failure, .notice: CGSize(width: Metrics.Panel.width, height: 190)
    case .interrupted(let message), .retranscriptionInterrupted(let message):
      CGSize(width: Metrics.Panel.width, height: NoticeScreen.height(fitting: message))
    case .exportPending: CGSize(width: Metrics.Panel.width, height: 198)
    case .organizationFailed(let message):
      CGSize(
        width: Metrics.Panel.width,
        height: NoticeScreen.height(
          fitting: message, lineLimit: NoticeScreen.Content.organizationFailedLineLimit))
    }
  }

  var cornerRadius: CGFloat {
    switch self {
    case .recording, .paused, .preparing, .saved, .retranscriptionChoice:
      Metrics.Status.cornerRadius
    default: Metrics.Panel.cornerRadius
    }
  }

  /// A prancha do arquivo salvo tem 182 pt. A nota soma 34 pt com até duas linhas e 16 pt por
  /// linha a mais; cada linha de links (**Tentar de novo** e **Nova gravação**; **Transcrever de
  /// novo…**) soma 24 pt. Sem nota, o vão do quadro já guarda metade da primeira.
  static func savedHeight(note: String?, linkRows: Int = 0) -> CGFloat {
    guard let note else { return linkRows == 0 ? 182 : 170 + CGFloat(linkRows) * 24 }
    let extraLines = max(SavedScreen.noteLines(note) - 2, 0)
    return 182 + 34 + CGFloat(extraLines) * 16 + CGFloat(linkRows) * 24
  }

  static func savedLinkRows(hasOrganizationLinks: Bool, offersRetranscription: Bool) -> Int {
    (hasOrganizationLinks ? 1 : 0) + (offersRetranscription ? 1 : 0)
  }

  /// Progresso total da barra de **Preparando transcrição**: a transcrição ocupa quase tudo, separar
  /// as vozes (que não informa progresso) ocupa o trecho seguinte, e gravar o arquivo fecha o
  /// último.
  static func overallProgress(step: ProcessingStep, progress: Double) -> Double {
    let clamped = min(max(progress, 0), 1)
    switch step {
    case .transcribingInCloud: return clamped * 0.9
    case .transcribing: return clamped * 0.8
    case .separatingVoices: return 0.8 + clamped * 0.1
    case .writingMarkdown: return 0.9 + clamped * 0.1
    }
  }

  /// `pauseReason` é o motivo da pausa, que o estado `paused` não carrega. `savedNote`,
  /// `organization`, `cleanup` e `hasEarlierNotes` são do painel de arquivo salvo. `recovery` é o
  /// resumo da gravação interrompida (`Session.recovery`). `retentionNotice`, o aviso das sessões
  /// antigas apagadas, e `organizationProblem`, a organização que falhou numa sessão já fechada,
  /// ocupam o painel enquanto a sessão está em `ready`, nesta ordem. `retranscription` diz se o
  /// processamento ou a interrupção são de uma **Transcrever de novo**; com `choosingEngine`, o
  /// arquivo salvo dá lugar à escolha entre as `retranscriptionOptions`.
  init(
    state: SessionState, pauseReason: PauseReason? = nil, savedNote: String? = nil,
    recovery: RecoverySummary? = nil, retentionNotice: String? = nil,
    organization: OrganizationStatus = .off, cleanup: CleanupStatus = .off,
    hasEarlierNotes: Bool = false,
    organizationProblem: String? = nil, retranscription: RetranscriptionStatus = .none,
    retranscriptionOptions: [RetranscriptionOption] = [], choosingEngine: Bool = false,
    timeZone: TimeZone = .current
  ) {
    switch state {
    case .ready:
      if let retentionNotice {
        self = .notice(title: "Gravações antigas apagadas", message: retentionNotice)
      } else if let organizationProblem {
        self = .organizationFailed(message: organizationProblem)
      } else {
        self = .controls
      }
    case .interrupted:
      let message =
        recovery?.message(timeZone: timeZone)
        ?? "O Timbro fechou durante uma gravação. Há áudio para processar."
      self =
        retranscription == .interrupted
        ? .retranscriptionInterrupted(message: message) : .interrupted(message: message)
    case .exportPending(let reason):
      self = .exportPending(message: Self.exportPendingMessage(reason))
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
      var engine: String?
      if case .running(let name) = retranscription { engine = name }
      self = .preparing(step: step, progress: progress, retranscribingWith: engine)
    case .saved(let file, _, let needsReview):
      if choosingEngine, !retranscriptionOptions.isEmpty {
        self = .retranscriptionChoice(options: retranscriptionOptions)
        return
      }
      var failed = false
      if case .failed = organization { failed = true }
      self = .saved(
        fileName: file.lastPathComponent, folder: FolderLabel.make(forFile: file), note: savedNote,
        canReview: needsReview, canRetryOrganization: failed,
        offersNewRecording: organization != .off || cleanup != .off || hasEarlierNotes,
        offersRetranscription: !retranscriptionOptions.isEmpty)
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

  /// "Não encontrei Documentos / Reuniões. A transcrição está guardada..." O texto diz qual pasta
  /// falhou e que não é preciso processar de novo.
  static func exportPendingMessage(_ reason: ExportFailure) -> String {
    let folder = FolderLabel.make(for: reason.folder)
    let lead =
      switch reason {
      case .folderUnavailable: "Não encontrei \(folder)."
      case .writeFailed: "Não consegui gravar em \(folder)."
      }
    return "\(lead) A transcrição está guardada, e o Timbro tenta de novo ao abrir."
  }

  /// Telas de resultado que aparecem sozinhas, mesmo com o painel fechado: a pessoa precisa saber
  /// que a gravação terminou, falhou ou não tem permissão. A pausa do repouso também: sem ela, a
  /// reunião seguiria sem gravar, e a pessoa não saberia.
  var opensItself: Bool {
    switch self {
    case .saved, .permission, .failure, .interrupted, .retranscriptionInterrupted, .exportPending,
      .notice, .organizationFailed:
      true
    case .paused(_, let reason): reason == .systemSleep
    default: false
    }
  }
}
