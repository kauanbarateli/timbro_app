import Foundation

/// O que o painel **Pausado** diz: de que fontes é a pausa e, quando veio do repouso do Mac, o
/// motivo (especificação, seção 13). Vive no pacote para ser testado sem a interface.
public struct PauseSummary: Equatable, Sendable {
  public var sourceApp: SourceApp?
  public var reason: PauseReason

  public init(sourceApp: SourceApp?, reason: PauseReason) {
    self.sourceApp = sourceApp
    self.reason = reason
  }

  /// "Microfone e áudio da reunião pausados", ou "Microfone pausado" sem origem.
  public var subtitle: String {
    sourceApp != nil ? "Microfone e áudio da reunião pausados" : "Microfone pausado"
  }

  /// O motivo, quando não foi a pessoa que pausou.
  public var detail: String? {
    switch reason {
    case .user: nil
    case .systemSleep: "O Mac entrou em repouso. Continue quando quiser."
    }
  }

  /// Texto do VoiceOver para o contador parado.
  public var spokenState: String {
    switch reason {
    case .user: "Gravação pausada"
    case .systemSleep: "Gravação pausada porque o Mac entrou em repouso"
    }
  }
}
