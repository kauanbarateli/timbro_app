import AppKit

// App regular (ícone no Dock), sem janelas: o ícone flutuante e o painel são NSPanel.
let application = NSApplication.shared
let appDelegate = AppDelegate()
application.delegate = appDelegate
application.setActivationPolicy(.regular)
application.run()
