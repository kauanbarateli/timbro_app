import AppKit

/// As ações do app, ligadas igualmente ao painel, ao item da barra de menus e ao menu do app.
/// Gravação e ajustes ainda não existem: por enquanto só registram no log.
typealias Action = @MainActor () -> Void

struct AppActions {
  var toggleControls: Action
  var chooseMicrophone: Action
  var chooseMeetingAudio: Action
  var startRecording: Action
  var openSettings: Action
  var quit: Action
}
