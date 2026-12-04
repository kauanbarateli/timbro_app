#if DEBUG
  import AppKit
  import SwiftUI

  /// A janela de Ajustes desenhada em PNG, sem a permissão de gravação de tela (tickets 18 e 35).
  ///
  /// O `cacheDisplay` desenha a moldura da janela, o título e o conteúdo, mas não o vidro da barra
  /// lateral do macOS, que sairia em branco. Por isso a mesma lista do SwiftUI é desenhada de novo,
  /// numa coluna lisa fora da tela, e colada no lugar da barra, linha sobre linha.
  @MainActor
  enum SettingsSnapshot {
    /// Deixa o SwiftUI e o AppKit terminarem de montar o que a janela mostra.
    static func settle(_ seconds: TimeInterval) {
      let end = Date().addingTimeInterval(seconds)
      while Date() < end { CFRunLoopRunInMode(.defaultMode, 0.02, false) }
    }

    /// A janela inteira, com a moldura, como está agora.
    static func image(of window: NSWindow, scale: Double) -> NSBitmapImageRep? {
      guard let frame = window.contentView?.superview else { return nil }
      frame.layoutSubtreeIfNeeded()
      guard let image = draw(frame, scale: scale) else { return nil }
      guard let split = window.contentViewController as? SettingsSplitViewController,
        let sidebar = split.splitViewItems.first?.viewController.view
      else { return image }
      paintSidebar(
        sidebar.convert(sidebar.bounds, to: frame), of: split, in: window, onto: image, scale: scale
      )
      return image
    }

    static func write(_ image: NSBitmapImageRep, to url: URL) -> Bool {
      guard let data = image.representation(using: .png, properties: [:]) else { return false }
      do {
        try data.write(to: url)
        Log.ui.info("Janela de Ajustes desenhada em arquivo")
        return true
      } catch {
        Log.ui.error("Falha ao gravar o PNG: \(error.localizedDescription, privacy: .private)")
        return false
      }
    }

    /// A altura de conteúdo em que a seção aberta cabe sem rolar.
    static func contentHeight(of split: SettingsSplitViewController) -> CGFloat? {
      guard let detail = split.splitViewItems.last?.viewController.view,
        let scroll = detail.firstDescendant(of: NSScrollView.self),
        let document = scroll.documentView
      else { return nil }
      let insets = scroll.contentInsets
      // O que sobra da janela fora da área de rolagem (a barra de título, por cima dela).
      let outside = max(0, split.view.bounds.height - scroll.frame.height)
      return (document.frame.height + insets.top + insets.bottom + outside).rounded(.up)
    }

    private static func draw(_ view: NSView, scale: Double) -> NSBitmapImageRep? {
      let bounds = view.bounds
      guard bounds.width > 0, bounds.height > 0,
        let image = NSBitmapImageRep(
          bitmapDataPlanes: nil, pixelsWide: Int(bounds.width * scale),
          pixelsHigh: Int(bounds.height * scale), bitsPerSample: 8, samplesPerPixel: 4,
          hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0,
          bitsPerPixel: 0)
      else { return nil }
      image.size = bounds.size
      view.cacheDisplay(in: bounds, to: image)
      return image
    }

    /// Pinta a barra lateral em `rect`, nas coordenadas da moldura (origem embaixo).
    private static func paintSidebar(
      _ rect: NSRect, of split: SettingsSplitViewController, in window: NSWindow,
      onto image: NSBitmapImageRep, scale: Double
    ) {
      guard let frame = window.contentView?.superview,
        let context = NSGraphicsContext(bitmapImageRep: image)
      else { return }
      let appearance = window.effectiveAppearance
      // A lista começa embaixo da barra de título, como a de verdade.
      let height = max(0, window.contentLayoutRect.maxY - rect.minY)
      let replica = SidebarReplica(
        navigation: split.navigation, size: NSSize(width: rect.width, height: height),
        appearance: appearance, scale: scale)
      var offset = NSPoint(x: rect.minX, y: rect.minY)
      if let real = split.sidebarList, real.numberOfRows > 0, let top = replica.firstRowTop {
        offset.y = real.convert(real.rect(ofRow: 0), to: frame).maxY - top
      }
      NSGraphicsContext.saveGraphicsState()
      NSGraphicsContext.current = context
      appearance.performAsCurrentDrawingAppearance {
        NSBezierPath(rect: rect).addClip()
        SidebarReplica.background(for: appearance).setFill()
        rect.fill()
        replica.image?.draw(
          in: NSRect(origin: offset, size: NSSize(width: rect.width, height: height)),
          from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        NSColor.separatorColor.setFill()
        NSRect(x: rect.maxX - 1, y: rect.minY, width: 1, height: rect.height).fill(
          using: .sourceOver)
      }
      NSGraphicsContext.restoreGraphicsState()
      paintWindowButtons(of: window, in: frame, onto: context, scale: scale)
    }

    /// Os três botões da janela, que ficam por cima da barra.
    private static func paintWindowButtons(
      of window: NSWindow, in frame: NSView, onto context: NSGraphicsContext, scale: Double
    ) {
      for kind in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
        guard let button = window.standardWindowButton(kind),
          let picture = draw(button, scale: scale)
        else { continue }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        picture.draw(
          in: button.convert(button.bounds, to: frame), from: .zero, operation: .sourceOver,
          fraction: 1, respectFlipped: true, hints: nil)
        NSGraphicsContext.restoreGraphicsState()
      }
    }
  }

  /// A lista da barra lateral numa coluna lisa fora da tela, desenhada como na janela ativa.
  @MainActor
  private struct SidebarReplica {
    let image: NSBitmapImageRep?
    /// Onde começa a primeira linha, medido de baixo para cima.
    let firstRowTop: CGFloat?

    static func background(for appearance: NSAppearance) -> NSColor {
      appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        ? NSColor(srgbRed: 0.169, green: 0.169, blue: 0.180, alpha: 1)
        : NSColor(srgbRed: 0.945, green: 0.945, blue: 0.953, alpha: 1)
    }

    init(navigation: SettingsNavigation, size: NSSize, appearance: NSAppearance, scale: Double) {
      let window = SettingsRenderWindow(
        contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless],
        backing: .buffered, defer: false)
      window.isReleasedWhenClosed = false
      window.appearance = appearance
      window.backgroundColor = Self.background(for: appearance)
      let root = SidebarSheet(frame: NSRect(origin: .zero, size: size))
      let hosting = NSHostingView(
        rootView: SettingsSidebar(navigation: navigation)
          .environment(\.controlActiveState, .key)
          .scrollContentBackground(.hidden))
      hosting.frame = root.bounds
      hosting.autoresizingMask = [.width, .height]
      root.addSubview(hosting)
      window.contentView = root
      window.showOffscreen()
      SettingsSnapshot.settle(0.25)
      let list = root.firstDescendant(of: NSOutlineView.self)
      if let list {
        Self.emphasize(list, appearance: appearance)
        SettingsSnapshot.settle(0.15)
      }
      root.layoutSubtreeIfNeeded()
      firstRowTop = list.flatMap { list in
        list.numberOfRows > 0 ? list.convert(list.rect(ofRow: 0), to: root).maxY : nil
      }
      let bounds = root.bounds
      let picture = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: Int(bounds.width * scale),
        pixelsHigh: Int(bounds.height * scale), bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0,
        bitsPerPixel: 0)
      picture?.size = bounds.size
      if let picture { root.cacheDisplay(in: bounds, to: picture) }
      image = picture
      window.orderOut(nil)
    }

    /// Fora da tela, o realce da linha escolhida é um material que sai preto, e o texto sai com a
    /// vibração da barra. A linha ganha a cápsula na cor de destaque, e a aparência vale para cada
    /// vista.
    private static func emphasize(_ list: NSOutlineView, appearance: NSAppearance) {
      func apply(_ view: NSView) {
        view.appearance = appearance
        view.subviews.forEach(apply)
      }
      apply(list)
      guard list.selectedRow >= 0,
        let row = list.rowView(atRow: list.selectedRow, makeIfNecessary: false)
      else { return }
      row.isEmphasized = true
      for view in row.subviews where view is NSVisualEffectView { view.isHidden = true }
      row.addSubview(
        SelectionCapsule(frame: row.bounds.insetBy(dx: 10, dy: 0)), positioned: .below,
        relativeTo: nil)
    }
  }

  private final class SidebarSheet: NSView {
    override func draw(_ dirtyRect: NSRect) {
      SidebarReplica.background(for: effectiveAppearance).setFill()
      bounds.fill()
    }
  }

  private final class SelectionCapsule: NSView {
    override func draw(_ dirtyRect: NSRect) {
      NSColor.controlAccentColor.setFill()
      NSBezierPath(roundedRect: bounds, xRadius: 8, yRadius: 8).fill()
    }
  }

  /// Uma janela fora da tela que se desenha como a ativa: as capturas saem com os botões coloridos e
  /// os controles na cor de destaque, sem ativar o app nem aparecer para quem usa o Mac.
  final class SettingsRenderWindow: SettingsWindow {
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
      frameRect
    }
    override var isKeyWindow: Bool { true }
    override var isMainWindow: Bool { true }
    @objc func hasKeyAppearance() -> Bool { true }
    @objc func _hasKeyAppearance() -> Bool { true }
    @objc func _hasActiveAppearance() -> Bool { true }
    @objc func hasMainAppearance() -> Bool { true }

    func showOffscreen() {
      setFrameOrigin(NSPoint(x: -20_000, y: -20_000))
      orderFrontRegardless()
    }
  }
#endif
