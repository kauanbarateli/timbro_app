import AppKit

// A ação explícita que baixa os pesos dos preparos (ticket 39): faz e sai, sem abrir o app.
if CommandLine.arguments.contains(PreparationModelsCommand.flag) {
  PreparationModelsCommand.runAndExit()
}

// App regular (ícone no Dock), sem janelas: o ícone flutuante e o painel são NSPanel.
let application = NSApplication.shared
let appDelegate = AppDelegate()
application.delegate = appDelegate
application.setActivationPolicy(.regular)
application.run()
