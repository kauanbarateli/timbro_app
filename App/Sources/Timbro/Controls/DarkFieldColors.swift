import AppKit
import SwiftUI

extension View {
  /// Para um campo de texto sobre fundo escuro: cursor branco e, no texto selecionado, um fundo em
  /// que o branco continua legível (`Palette.textSelection`). O `.tint(.white)` sozinho pinta a
  /// seleção de cinza claro, com o texto branco a 3,4:1 (ticket 19, acabamento P4).
  func darkFieldColors() -> some View {
    tint(.white).background(FieldSelectionColors())
  }
}

/// Vista vazia atrás do campo, que acerta a cor da seleção no editor de texto da janela. O SwiftUI
/// pinta o editor com o `tint` a cada vez que a edição começa (ao focar, e de novo depois do
/// Return) e não deixa escolher a cor da seleção à parte. A mudança de seleção vem sempre depois
/// dessa pintura, e é aí que a cor é reposta.
private struct FieldSelectionColors: NSViewRepresentable {
  func makeNSView(context: Context) -> FieldSelectionView { FieldSelectionView() }
  func updateNSView(_ view: FieldSelectionView, context: Context) {}
}

private final class FieldSelectionView: NSView {
  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    let center = NotificationCenter.default
    center.removeObserver(self, name: NSTextView.didChangeSelectionNotification, object: nil)
    guard window != nil else { return }
    center.addObserver(
      self, selector: #selector(selectionDidChange(_:)),
      name: NSTextView.didChangeSelectionNotification, object: nil)
  }

  @objc private func selectionDidChange(_ notification: Notification) {
    guard let editor = notification.object as? NSTextView, editor.isFieldEditor,
      editor.window === window
    else { return }
    var attributes = editor.selectedTextAttributes
    attributes[.backgroundColor] = NSColor(Palette.textSelection)
    attributes[.foregroundColor] = NSColor.white
    editor.selectedTextAttributes = attributes
  }
}
