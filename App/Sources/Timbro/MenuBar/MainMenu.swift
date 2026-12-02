import AppKit

/// Menu do app. O Timbro não tem janelas, mas um app regular precisa de ⌘Q, ⌘H e ⌘,.
enum MainMenu {
  static func install(actions: AppActions) {
    let main = NSMenu()
    let appItem = NSMenuItem()
    main.addItem(appItem)

    let menu = NSMenu(title: "Timbro")
    appItem.submenu = menu

    menu.addItem(
      withTitle: "Sobre o Timbro",
      action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)),
      keyEquivalent: "")
    menu.addItem(.separator())

    menu.addItem(makeItem(title: "Ajustes…", key: ",", handler: actions.openSettings))
    menu.addItem(.separator())

    menu.addItem(
      withTitle: "Ocultar Timbro", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
    let hideOthers = NSMenuItem(
      title: "Ocultar outros",
      action: #selector(NSApplication.hideOtherApplications(_:)),
      keyEquivalent: "h")
    hideOthers.keyEquivalentModifierMask = [.command, .option]
    menu.addItem(hideOthers)
    menu.addItem(
      withTitle: "Mostrar todos",
      action: #selector(NSApplication.unhideAllApplications(_:)),
      keyEquivalent: "")
    menu.addItem(.separator())

    menu.addItem(makeItem(title: "Encerrar Timbro", key: "q", handler: actions.quit))

    NSApp.mainMenu = main
  }
}

/// Alvo de menu que chama um fechamento. O item guarda o alvo em `representedObject`, então ele
/// vive enquanto o menu viver.
private final class ActionTarget: NSObject {
  private let handler: Action

  init(_ handler: @escaping Action) { self.handler = handler }

  @objc func fire() { handler() }
}

private func makeItem(title: String, key: String, handler: @escaping Action) -> NSMenuItem {
  let target = ActionTarget(handler)
  let item = NSMenuItem(title: title, action: #selector(ActionTarget.fire), keyEquivalent: key)
  item.target = target
  item.representedObject = target
  return item
}
