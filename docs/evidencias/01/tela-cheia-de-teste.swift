// App mínimo que ocupa a tela inteira num Space nativo de tela cheia, como o Firefox faz.
// Serve só para verificar se o ícone do Timbro aparece sobre um app em tela cheia.
//   swiftc tela-cheia-de-teste.swift -o /tmp/tela-cheia-de-teste && /tmp/tela-cheia-de-teste 25
// Argumento: segundos até encerrar (padrão 20).
import AppKit

let seconds = Double(CommandLine.arguments.dropFirst().first ?? "") ?? 20

let app = NSApplication.shared
app.setActivationPolicy(.regular)

let window = NSWindow(
  contentRect: NSRect(x: 100, y: 100, width: 900, height: 600),
  styleMask: [.titled, .closable, .resizable],
  backing: .buffered, defer: false)
window.title = "Tela cheia de teste"
window.collectionBehavior = [.fullScreenPrimary]
window.backgroundColor = NSColor(calibratedRed: 0.17, green: 0.42, blue: 0.69, alpha: 1)
window.makeKeyAndOrderFront(nil)
app.activate()
window.toggleFullScreen(nil)

DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { NSApp.terminate(nil) }
app.run()
