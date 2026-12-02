import Foundation

/// Por que a fonte do áudio da reunião não abriu. As mensagens vão para o painel, em português.
enum MeetingAudioError: LocalizedError, Equatable {
  case hal(operation: String, status: Int32, hint: String?)
  case noOutputDevice
  case unsupportedFormat
  case appNotRunning(String)
  case screenCaptureUnavailable(String)
  case noDisplay

  var errorDescription: String? {
    switch self {
    case .hal(let operation, let status, let hint):
      "\(operation) falhou (código \(status))." + (hint.map { " \($0)" } ?? "")
    case .noOutputDevice:
      "O Mac não tem uma saída de som padrão."
    case .unsupportedFormat:
      "O formato do áudio do app não é suportado."
    case .appNotRunning(let name):
      "O \(name) não está aberto."
    case .screenCaptureUnavailable(let detail):
      "O macOS não liberou a captura: \(detail)"
    case .noDisplay:
      "O macOS não achou nenhuma tela para a captura."
    }
  }
}
