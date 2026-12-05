import Foundation

/// Por que a limpeza no Mac não saiu. A transcrição fica como foi reconhecida.
public enum CleanupFailure: Error, Codable, Equatable, Sendable {
  case unavailable(CleanupAvailability)
  case modelFailed
  case exportFailed

  var reason: String {
    switch self {
    case .unavailable(.intelligenceOff): "o Apple Intelligence está desligado"
    case .unavailable(.deviceNotEligible): "este Mac não tem o Apple Intelligence"
    case .unavailable(.modelNotReady): "o modelo da Apple ainda não está pronto"
    case .unavailable(.languageUnsupported): "a limpeza só trabalha com português"
    case .unavailable: "o modelo da Apple não está disponível"
    case .modelFailed: "o modelo da Apple falhou"
    case .exportFailed: "não consegui gravar o arquivo"
    }
  }

  /// A categoria para o log: sem texto.
  public var logCode: String {
    switch self {
    case .unavailable(let availability): "indisponível (\(availability.rawValue))"
    case .modelFailed: "modelo falhou"
    case .exportFailed: "gravação do arquivo"
    }
  }
}

/// O andamento da limpeza no Mac (ticket 42) da sessão salva.
public enum CleanupStatus: Equatable, Sendable {
  /// Não há limpeza: a opção estava desligada ao gravar, ou o Claude organiza.
  case off
  /// Limpando; `percent` são as falas já vistas.
  case cleaning(percent: Int)
  /// O `.md` usa o texto limpo. Em `kept` falas a conferência recusou a limpeza, e elas ficaram
  /// como foram reconhecidas.
  case cleaned(kept: Int)
  /// Nenhuma fala mudou: o `.md` continua o mesmo.
  case unchanged
  case failed(CleanupFailure)

  /// A linha do painel de arquivo salvo.
  public var note: String? {
    switch self {
    case .off: nil
    case .cleaning(let percent): percent > 0 ? "Limpando no Mac… \(percent)%" : "Limpando no Mac…"
    case .cleaned(0): "Limpa no Mac."
    case .cleaned(1): "Limpa no Mac. Uma fala ficou como foi reconhecida."
    case .cleaned(let kept): "Limpa no Mac. \(kept) falas ficaram como foram reconhecidas."
    case .unchanged: "Nada mudou na limpeza: a transcrição ficou como foi reconhecida."
    case .failed(let failure): "Não limpei no Mac: \(failure.reason). A transcrição está salva."
    }
  }
}
