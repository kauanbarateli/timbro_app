import Foundation

/// O andamento da organização pelo Claude (especificação, seção 11.1) da sessão salva.
public enum OrganizationStatus: Equatable, Sendable {
  /// Não há organização: o interruptor está desligado, ou não há o que organizar.
  case off
  case organizing
  case organized
  /// O `.md` da transcrição ficou. **Tentar de novo** chama `retryOrganization()`.
  case failed(OrganizationFailure)

  /// A linha do painel de arquivo salvo.
  public var note: String? {
    switch self {
    case .off: nil
    case .organizing: "Organizando com o Claude…"
    case .organized: "Organizada pelo Claude."
    case .failed(let failure): "Não organizei: \(failure.reason). A transcrição está salva."
    }
  }
}

/// A organização de uma sessão que já não está na tela falhou. O painel pronto avisa.
public struct OrganizationProblem: Equatable, Sendable {
  let job: OrganizationJob
  public let failure: OrganizationFailure

  public var sessionID: UUID { job.sessionID }
  /// O título da reunião: dado privado.
  public var title: String { job.document.title }
  public var message: String {
    "Não organizei “\(title)”: \(failure.reason). A transcrição está salva."
  }
}
