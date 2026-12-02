import Foundation

/// O que o painel **Gravando** diz sobre as fontes (prancha 03): o subtítulo e, se a faixa remota
/// está muda, o aviso. Vive no pacote para ser testado sem a interface.
public struct RecordingSourcesSummary: Equatable, Sendable {
  public var sourceApp: SourceApp?
  public var warning: SourceWarning?

  public init(sourceApp: SourceApp?, warning: SourceWarning? = nil) {
    self.sourceApp = sourceApp
    self.warning = warning
  }

  /// "Microfone e áudio da reunião ativos" com as duas fontes entregando, "Microfone ativo" quando
  /// só o microfone grava ou quando a reunião está muda ou caiu, e "Áudio da reunião ativo" quando
  /// é o microfone que não entrega (o aviso diz o resto).
  public var subtitle: String {
    guard sourceApp != nil else { return "Microfone ativo" }
    if warning?.affectsMeetingAudio == true { return "Microfone ativo" }
    if warning?.affectsMicrophone == true { return "Áudio da reunião ativo" }
    return "Microfone e áudio da reunião ativos"
  }

  /// "Sem áudio do Firefox", enquanto a faixa remota não teve som.
  public var alert: String? { warning?.message }

  /// Dica ao parar o ponteiro: o aviso por extenso, ou o escopo real da captura.
  public var help: String? {
    if let warning { return warning.explanation }
    return sourceApp.map { CaptureScope(app: $0).summary }
  }
}
