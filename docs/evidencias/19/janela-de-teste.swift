// App mínimo que faz o papel do Firefox na verificação de foco (ticket 19): uma janela comum com um
// campo de texto, que fica à frente e com o teclado. A cada 0,2 s grava num JSON se o app está
// ativo, se a janela é a chave e o que foi digitado no campo, para o script comparar antes e depois
// de abrir o painel do Timbro.
//   swiftc janela-de-teste.swift -o /tmp/janela-de-teste && /tmp/janela-de-teste estado.json 60
// Argumentos: arquivo de saída e segundos até encerrar (padrão 60).
import AppKit

let output = CommandLine.arguments.dropFirst().first ?? "/tmp/janela-de-teste.json"
let seconds = Double(CommandLine.arguments.dropFirst(2).first ?? "") ?? 60

let app = NSApplication.shared
app.setActivationPolicy(.regular)

let window = NSWindow(
  contentRect: NSRect(x: 300, y: 300, width: 480, height: 160),
  styleMask: [.titled, .closable], backing: .buffered, defer: false)
window.title = "Janela de teste (faz o papel do Meet)"
let field = NSTextField(frame: NSRect(x: 20, y: 60, width: 440, height: 24))
window.contentView?.addSubview(field)
window.makeKeyAndOrderFront(nil)
window.makeFirstResponder(field)
app.activate()

Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { _ in
  let state: [String: Any] = [
    "isActive": NSApp.isActive,
    "windowIsKey": window.isKeyWindow,
    "fieldHasFocus": window.firstResponder === field.currentEditor(),
    "typed": field.stringValue,
    "frontmost": NSWorkspace.shared.frontmostApplication?.localizedName ?? "",
  ]
  if let data = try? JSONSerialization.data(withJSONObject: state, options: [.sortedKeys]) {
    try? data.write(to: URL(fileURLWithPath: output))
  }
}
DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { NSApp.terminate(nil) }
app.run()
