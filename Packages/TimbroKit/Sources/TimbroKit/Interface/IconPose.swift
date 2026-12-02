import Foundation

/// O que o ícone flutuante mostra, uma pose por estado da sessão (prancha 10). A pose não leva a
/// amplitude: ela vem à parte (`IconAmplitudeMeter`), para o nível poder mudar 30 vezes por
/// segundo sem refazer o resto do ícone.
public enum IconPose: Equatable, Sendable {
  /// Disponível para gravar.
  case idle
  /// Capturando: as barras, o orbe e o balão reagem ao áudio.
  case recording
  case paused
  /// Transcrevendo e separando as vozes.
  case processing
  /// Gerando o Markdown (o Orbe pulsa durante a escrita).
  case writing
  /// O arquivo foi salvo. Dura um instante: depois o ícone volta ao repouso.
  case done
  /// Algo pede atenção: falha, falta de permissão, gravação interrompida ou pasta indisponível.
  /// O painel diz o quê; o ícone só sinaliza.
  case failed

  public init(state: SessionState) {
    switch state {
    case .ready, .reviewing: self = .idle
    case .recording: self = .recording
    case .paused: self = .paused
    case .processing(let step, _):
      // Um passo novo (como sugerir nomes) conta como processamento até ter a sua pose.
      self = step == .writingMarkdown ? .writing : .processing
    case .saved: self = .done
    case .needsPermission, .exportPending, .failed, .interrupted: self = .failed
    }
  }

  /// A pose capta amplitude real do áudio.
  public var reactsToAudio: Bool { self == .recording }

  /// O que o VoiceOver diz do ícone, depois de "Timbro".
  public var spokenState: String {
    switch self {
    case .idle: "pronto para gravar"
    case .recording: "gravando"
    case .paused: "gravação pausada"
    case .processing: "processando a gravação"
    case .writing: "gerando o Markdown"
    case .done: "arquivo salvo"
    case .failed: "precisa de atenção"
    }
  }

  /// "Timbro, gravando".
  public var accessibilityLabel: String { "Timbro, \(spokenState)" }

  /// "Timbro, gravando, 12 minutos": o estado e, enquanto a gravação corre ou está pausada, há
  /// quanto tempo (especificação, seção 13.1). Nas outras poses o tempo não diz nada.
  public func accessibilityLabel(elapsed: TimeInterval?) -> String {
    guard let elapsed, self == .recording || self == .paused else { return accessibilityLabel }
    return "\(accessibilityLabel), \(SpokenDuration.approximate(elapsed))"
  }
}
