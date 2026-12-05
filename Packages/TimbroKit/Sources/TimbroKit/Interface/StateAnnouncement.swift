import Foundation

/// O que o VoiceOver anuncia a cada transição de estado da sessão (especificação, seção 13.1).
/// O ícone mostra o mesmo desenho para estados diferentes (a pose de atenção cobre a falta de
/// permissão, a falha, a gravação interrompida e a pasta indisponível), então o anúncio parte do
/// estado, não da pose.
public struct StateAnnouncement: Equatable, Sendable {
  public enum Priority: Equatable, Sendable {
    case normal
    /// Pede atenção já: permissão, falha, repouso do Mac, pasta indisponível, gravação interrompida.
    case high
  }

  public var text: String
  public var priority: Priority
  /// Identifica a transição: o que muda sem ser transição (o progresso, o contador) não muda a
  /// chave, e quem anuncia pula a repetição.
  public var key: String

  public init(text: String, priority: Priority = .normal, key: String) {
    self.text = text
    self.priority = priority
    self.key = key
  }

  /// O anúncio do estado. `pauseReason` diz por que a gravação está pausada, e `retranscription`,
  /// se o processamento, a interrupção ou o arquivo salvo são de uma **Transcrever de novo**, que o
  /// estado não carrega. Devolve `nil` só se algum estado novo ainda não tiver texto.
  public init?(
    state: SessionState, pauseReason: PauseReason? = nil,
    retranscription: RetranscriptionStatus = .none
  ) {
    if let spoken = Self.retranscription(retranscription, state: state) {
      self = spoken
      return
    }
    switch state {
    case .ready:
      self.init(text: "Timbro, pronto para gravar", key: "ready")
    case .needsPermission(let missing):
      self.init(
        text: "Timbro precisa de permissão: \(Self.permissionNames(missing))", priority: .high,
        key: "needsPermission")
    case .recording:
      self.init(text: "Timbro, gravando", key: "recording")
    case .paused:
      if pauseReason == .systemSleep {
        self.init(
          text: "Timbro, gravação pausada porque o Mac entrou em repouso", priority: .high,
          key: "paused.systemSleep")
      } else {
        self.init(text: "Timbro, gravação pausada", key: "paused.user")
      }
    case .processing(let step, _):
      let spoken =
        switch step {
        case .transcribingInCloud: "transcrevendo na nuvem"
        case .transcribing: "transcrevendo a gravação"
        case .separatingVoices: "separando as vozes"
        case .writingMarkdown: "gerando o Markdown"
        }
      self.init(text: "Timbro, \(spoken)", key: "processing.\(step.rawValue)")
    case .saved(_, _, let needsReview):
      self.init(
        text: needsReview
          ? "Timbro, transcrição salva. Há falantes para revisar." : "Timbro, transcrição salva",
        key: needsReview ? "saved.review" : "saved")
    case .exportPending:
      self.init(
        text: "Timbro, pasta indisponível. A transcrição está guardada.", priority: .high,
        key: "exportPending")
    case .reviewing:
      self.init(text: "Timbro, revisão de falantes aberta", key: "reviewing")
    case .failed(let reason, _):
      self.init(
        text: "Timbro, \(reason.title.lowercasedFirst)", priority: .high,
        key: "failed.\(reason.title)")
    case .interrupted:
      self.init(
        text: "Timbro, gravação interrompida. Há áudio para processar.", priority: .high,
        key: "interrupted")
    }
  }

  /// O que a **Transcrever de novo** (ticket 43) muda no anúncio, ou `nil` quando vale o do estado.
  private static func retranscription(
    _ status: RetranscriptionStatus, state: SessionState
  ) -> StateAnnouncement? {
    switch (status, state) {
    case (.running, .processing(.transcribing, _)),
      (.running, .processing(.transcribingInCloud, _)):
      return StateAnnouncement(text: "Timbro, transcrevendo de novo", key: "retranscribing")
    case (.interrupted, .interrupted):
      return StateAnnouncement(
        text: "Timbro, transcrição interrompida. A anterior continua salva.", priority: .high,
        key: "interrupted.retranscription")
    case (.finished(let note, let failed), .saved(_, _, let needsReview)):
      let review = needsReview && !failed ? " Há falantes para revisar." : ""
      return StateAnnouncement(
        text: "Timbro, \(note.lowercasedFirst)\(review)", priority: failed ? .high : .normal,
        key: failed ? "saved.retranscription.failed" : "saved.retranscription")
    default:
      return nil
    }
  }

  /// O que mudou na organização pelo Claude da sessão salva (ticket 24), sem transição de estado.
  /// A falha pede atenção.
  public static func organization(_ status: OrganizationStatus) -> StateAnnouncement? {
    switch status {
    case .off: nil
    case .organizing:
      StateAnnouncement(text: "Timbro, organizando com o Claude", key: "organization.organizing")
    case .organized:
      StateAnnouncement(text: "Timbro, reunião organizada", key: "organization.organized")
    case .failed:
      StateAnnouncement(
        text: "Timbro, não organizei a reunião. A transcrição está salva.", priority: .high,
        key: "organization.failed")
    }
  }

  /// O que mudou na limpeza no Mac da sessão salva (ticket 42). A porcentagem não muda a chave, e
  /// a falha é um aviso comum: a transcrição está salva.
  public static func cleanup(_ status: CleanupStatus) -> StateAnnouncement? {
    switch status {
    case .off: nil
    case .cleaning:
      StateAnnouncement(text: "Timbro, limpando a transcrição no Mac", key: "cleanup.cleaning")
    case .cleaned:
      StateAnnouncement(text: "Timbro, transcrição limpa no Mac", key: "cleanup.cleaned")
    case .unchanged:
      StateAnnouncement(text: "Timbro, a limpeza não mudou a transcrição", key: "cleanup.unchanged")
    case .failed:
      StateAnnouncement(
        text: "Timbro, não limpei no Mac. A transcrição está salva.", key: "cleanup.failed")
    }
  }

  /// O aviso de que a retenção apagou gravações antigas: aparece com a sessão em `ready`.
  public static func notice(title: String) -> StateAnnouncement {
    StateAnnouncement(text: "Timbro, \(title.lowercasedFirst)", key: "notice.\(title)")
  }

  private static func permissionNames(_ missing: Set<Permission>) -> String {
    let needsMeetingAudio = missing.contains(.systemAudio) || missing.contains(.screenRecording)
    switch (missing.contains(.microphone), needsMeetingAudio) {
    case (true, true): return "microfone e áudio da reunião"
    case (false, true): return "áudio da reunião"
    default: return "microfone"
    }
  }
}

extension String {
  fileprivate var lowercasedFirst: String {
    guard let first else { return self }
    return first.lowercased() + dropFirst()
  }
}
