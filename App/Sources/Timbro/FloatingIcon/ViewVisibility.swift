import AppKit
import SwiftUI

/// Diz se a vista está à vista: numa janela visível, que não está encoberta nem minimizada. A
/// prévia da aba Aparência para o relógio quando isto vira falso, e volta quando vira verdadeiro.
/// Trocar de aba tira a vista da janela, então o mesmo gancho cobre as duas coisas.
private struct VisibilityReader: NSViewRepresentable {
  var onChange: @MainActor (Bool) -> Void

  func makeNSView(context: Context) -> VisibilityView {
    let view = VisibilityView()
    view.onChange = onChange
    return view
  }

  func updateNSView(_ view: VisibilityView, context: Context) {
    view.onChange = onChange
  }

  final class VisibilityView: NSView {
    var onChange: @MainActor (Bool) -> Void = { _ in }
    private var observers: [NSObjectProtocol] = []
    private var last: Bool?

    /// Sair da hierarquia leva a vista a uma janela nula, e é aí que os observadores se soltam.
    override func viewDidMoveToWindow() {
      super.viewDidMoveToWindow()
      observers.forEach(NotificationCenter.default.removeObserver)
      observers = []
      if let window {
        for name in [
          NSWindow.didChangeOcclusionStateNotification, NSWindow.didMiniaturizeNotification,
          NSWindow.didDeminiaturizeNotification,
        ] {
          observers.append(
            NotificationCenter.default.addObserver(forName: name, object: window, queue: .main) {
              [weak self] _ in
              MainActor.assumeIsolated { self?.report() }
            })
        }
      }
      report()
    }

    override func viewDidHide() {
      super.viewDidHide()
      report()
    }

    override func viewDidUnhide() {
      super.viewDidUnhide()
      report()
    }

    private func report() {
      let visible =
        window.map { $0.occlusionState.contains(.visible) && !$0.isMiniaturized } ?? false
      let value = visible && !isHiddenOrHasHiddenAncestor
      guard value != last else { return }
      last = value
      // Adiado: o AppKit pode chamar isto no meio de uma atualização do SwiftUI, e mudar estado
      // observado ali é indefinido.
      Task { @MainActor [onChange] in onChange(value) }
    }
  }
}

extension View {
  /// Avisa quando a vista passa a estar à vista numa janela visível, ou deixa de estar.
  func onVisibilityChange(_ action: @escaping @MainActor (Bool) -> Void) -> some View {
    background(VisibilityReader(onChange: action).frame(width: 0, height: 0))
  }
}
