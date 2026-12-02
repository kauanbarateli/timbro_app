import AppKit
import SwiftUI

/// Uma linha do menu de um chip.
enum ChipMenuEntry {
  /// Cabeçalho de seção.
  case header(String)
  case choice(String, isSelected: Bool, select: @MainActor () -> Void)
  /// Texto que não se escolhe: o escopo da captura, "Nenhum app com áudio agora".
  case note(String)
  case separator
}

/// Um chip que abre um menu pelo clique, pelo Espaço e pelo Return. O `Menu` do SwiftUI só entra no
/// Tab com a Navegação por teclado completa do macOS e não abre por código; aqui o chip é um botão
/// como os outros do painel (`panelKeys`), e o menu é um `NSMenu` que sai de baixo dele.
struct ChipMenu: View {
  let symbol: String
  let title: String
  /// Lidas na hora de abrir.
  let entries: @MainActor () -> [ChipMenuEntry]

  @Environment(\.isOffscreenRender) private var isOffscreenRender
  @State private var anchor = ChipMenuAnchor()

  var body: some View {
    SourceChip(symbol: symbol, title: title, action: open)
      .fixedSize()
      .panelKeys(open)
      // O `ImageRenderer` das capturas não desenha vistas do AppKit, e lá o menu não abre.
      .background { if !isOffscreenRender { ChipMenuAnchorView(anchor: anchor) } }
  }

  private func open() {
    let entries = entries()
    let anchor = anchor
    // O menu roda o próprio laço de eventos até fechar. Aberto de um bloco do laço principal, e não
    // de dentro do clique nem da fila principal, o resto do app segue andando enquanto isso.
    RunLoop.main.perform(inModes: [.default]) {
      MainActor.assumeIsolated { anchor.popUp(entries, title: title) }
    }
  }
}

/// A vista do AppKit atrás do chip, de onde o menu sai.
private final class ChipMenuAnchor {
  weak var view: NSView?

  /// Entre o chip e o menu.
  private static let gap: CGFloat = 4

  func popUp(_ entries: [ChipMenuEntry], title: String) {
    // O painel pode ter fechado entre o pedido e este bloco.
    guard let view, view.window?.isVisible == true else { return }
    let menu = Self.menu(entries)
    let below = view.isFlipped ? view.bounds.maxY + Self.gap : view.bounds.minY - Self.gap
    #if DEBUG
      ChipMenuDebug.opened(menu, chip: title)
    #endif
    menu.popUp(positioning: nil, at: NSPoint(x: view.bounds.minX, y: below), in: view)
    #if DEBUG
      ChipMenuDebug.closed()
    #endif
  }

  private static func menu(_ entries: [ChipMenuEntry]) -> NSMenu {
    let menu = NSMenu()
    menu.autoenablesItems = false
    for entry in entries {
      switch entry {
      case .header(let title):
        menu.addItem(.sectionHeader(title: title))
      case .choice(let title, let isSelected, let select):
        let item = NSMenuItem(
          title: title, action: #selector(ChipMenuChoice.choose(_:)), keyEquivalent: "")
        let choice = ChipMenuChoice(select)
        item.target = choice
        item.representedObject = choice
        item.state = isSelected ? .on : .off
        menu.addItem(item)
      case .note(let text):
        let item = NSMenuItem(title: text, action: nil, keyEquivalent: "")
        item.isEnabled = false
        menu.addItem(item)
      case .separator:
        menu.addItem(.separator())
      }
    }
    return menu
  }
}

/// O que uma escolha do menu faz. O item segura o alvo em `representedObject`: `target` é fraco.
private final class ChipMenuChoice: NSObject {
  private let select: @MainActor () -> Void

  init(_ select: @escaping @MainActor () -> Void) {
    self.select = select
  }

  @objc func choose(_ item: NSMenuItem) {
    #if DEBUG
      ChipMenuDebug.chose(item.title)
    #endif
    select()
  }
}

private struct ChipMenuAnchorView: NSViewRepresentable {
  let anchor: ChipMenuAnchor

  func makeNSView(context: Context) -> NSView {
    let view = PassthroughView()
    anchor.view = view
    return view
  }

  func updateNSView(_ view: NSView, context: Context) {
    anchor.view = view
  }

  /// Só marca o lugar: o ponteiro é do botão.
  private final class PassthroughView: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
  }
}

#if DEBUG
  /// O que o último menu de chip mostrou, para o `dump-state`: um agente não tem a permissão de
  /// acessibilidade que leria o menu aberto na tela.
  enum ChipMenuDebug {
    private static var last: [String: Any] = [:]
    private static weak var openMenu: NSMenu?

    static var info: [String: Any] { last }

    static func opened(_ menu: NSMenu, chip: String) {
      openMenu = menu
      last = [
        "chip": chip, "isOpen": true, "chosen": "",
        "items": menu.items.map { item -> String in
          if item.isSeparatorItem { return "---" }
          if item.isSectionHeader { return "# \(item.title)" }
          let mark = item.state == .on ? "✓ " : ""
          return "\(mark)\(item.title)\(item.isEnabled ? "" : " (não se escolhe)")"
        },
      ]
    }

    static func chose(_ title: String) { last["chosen"] = title }

    static func closed() {
      openMenu = nil
      last["isOpen"] = false
    }

    /// Fecha o menu aberto sem escolher nada.
    static func cancel() { openMenu?.cancelTrackingWithoutAnimation() }
  }
#endif
