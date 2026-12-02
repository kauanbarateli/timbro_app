import AppKit
import TimbroKit

final class AppDelegate: NSObject, NSApplicationDelegate {
  private var iconController: FloatingIconController!
  private var controlsController: ControlsPanelController!
  private var statusItemController: StatusItemController!

  func applicationDidFinishLaunching(_ notification: Notification) {
    let actions = makeActions()

    controlsController = ControlsPanelController(
      actions: ControlsActions(
        chooseMicrophone: actions.chooseMicrophone,
        chooseMeetingAudio: actions.chooseMeetingAudio,
        startRecording: actions.startRecording,
        openSettings: actions.openSettings
      ))

    iconController = FloatingIconController()
    iconController.onClick = actions.toggleControls
    iconController.onDragBegan = { [weak self] in self?.controlsController.close() }
    iconController.show()

    statusItemController = StatusItemController(actions: actions)
    MainMenu.install(actions: actions)

    #if DEBUG
      DebugLaunchOptions.apply(
        hooks: DebugHooks(
          openControls: { [weak self] in self?.toggleControls() },
          clickIcon: { [weak self] in self?.iconController.debugSimulateClick() },
          dragIcon: { [weak self] dx, dy in self?.iconController.debugSimulateDrag(dx: dx, dy: dy)
          },
          dumpState: { [weak self] in self?.debugState() ?? [:] }),
        controlsActions: ControlsActions())
    #endif
  }

  /// Clique no ícone do Dock: mostra o painel, como o clique no ícone flutuante.
  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool
  {
    if !controlsController.isOpen { toggleControls() }
    return false
  }

  // MARK: Ações

  private func makeActions() -> AppActions {
    AppActions(
      toggleControls: { [weak self] in self?.toggleControls() },
      chooseMicrophone: { Log.ui.info("Microfone: menu de dispositivo ainda não existe") },
      chooseMeetingAudio: { Log.ui.info("Áudio da reunião: menu de origem ainda não existe") },
      startRecording: { Log.ui.info("Iniciar gravação: ainda sem ação (ticket 05)") },
      openSettings: { Log.ui.info("Ajustes: ainda sem janela (ticket 18)") },
      quit: { NSApp.terminate(nil) }
    )
  }

  /// Abre o painel junto do ícone. Se o menu da barra abriu o painel, o ícone continua sendo a
  /// âncora, porque ele é quem fica na tela.
  private func toggleControls() {
    controlsController.toggle(anchoredTo: iconController.circleFrame)
  }

  #if DEBUG
    private func debugState() -> [String: Any] {
      [
        "activationPolicy": NSApp.activationPolicy() == .regular ? "regular" : "outro",
        "appIsActive": NSApp.isActive,
        "icon": iconController.debugInfo,
        "controls": controlsController.debugInfo,
        "statusItem": statusItemController.debugInfo,
        "mainMenuTitles": NSApp.mainMenu?.items.compactMap { $0.submenu?.title } ?? [],
      ]
    }
  #endif
}
