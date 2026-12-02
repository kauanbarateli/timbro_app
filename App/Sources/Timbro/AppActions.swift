import AppKit

/// As ações do app, ligadas igualmente ao painel, ao item da barra de menus e ao menu do app.
/// Gravar, encerrar e ver o destino são reais. Os ajustes ainda não existem (ticket 18).
typealias Action = @MainActor () -> Void

struct AppActions {
  var toggleControls: Action
  var chooseMicrophone: Action
  var chooseMeetingAudio: Action
  var startRecording: Action
  var stopRecording: Action
  var pauseRecording: Action
  var resumeRecording: Action
  var openSettings: Action
  var quit: Action
}
