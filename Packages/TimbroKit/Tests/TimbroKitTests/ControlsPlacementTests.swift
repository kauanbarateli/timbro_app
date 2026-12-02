import CoreGraphics
import Testing

@testable import TimbroKit

private let screen = CGRect(x: 0, y: 0, width: 1440, height: 875)
private let panel = CGSize(width: 318, height: 183)
private let gap: CGFloat = 13
private let inset: CGFloat = 8

private func place(icon: CGRect, in visible: CGRect = screen) -> ControlsPlacement {
  ControlsPlacement.resolve(
    anchor: icon, panelSize: panel, visibleFrame: visible, gap: gap, edgeInset: inset)
}

@Suite("Posição do painel de controles")
struct ControlsPlacementTests {
  @Test("abre abaixo do ícone, com a borda direita alinhada à dele")
  func opensBelowAlignedToTrailingEdge() {
    // Ícone no canto superior direito, como no quadro.
    let icon = CGRect(x: 1370, y: 805, width: 46, height: 46)

    let placement = place(icon: icon)

    #expect(placement.vertical == .below)
    #expect(placement.horizontal == .trailing)
    #expect(placement.frame.maxX == icon.maxX)
    #expect(placement.frame.maxY == icon.minY - gap)
    #expect(placement.frame.size == panel)
  }

  @Test("ícone junto da borda esquerda: alinha a borda esquerda do painel à do ícone")
  func alignsLeadingEdgeNearLeftScreenEdge() {
    let icon = CGRect(x: 20, y: 700, width: 46, height: 46)

    let placement = place(icon: icon)

    #expect(placement.horizontal == .leading)
    #expect(placement.frame.minX == icon.minX)
    #expect(placement.vertical == .below)
  }

  @Test("sem espaço embaixo, abre acima do ícone")
  func opensAboveWhenThereIsNoRoomBelow() {
    let icon = CGRect(x: 1370, y: 120, width: 46, height: 46)

    let placement = place(icon: icon)

    #expect(placement.vertical == .above)
    #expect(placement.frame.minY == icon.maxY + gap)
    #expect(placement.horizontal == .trailing)
  }

  @Test("canto inferior esquerdo: acima e alinhado à esquerda")
  func bottomLeftCorner() {
    let icon = CGRect(x: 12, y: 10, width: 46, height: 46)

    let placement = place(icon: icon)

    #expect(placement.vertical == .above)
    #expect(placement.horizontal == .leading)
    #expect(placement.frame.minX == icon.minX)
    #expect(placement.frame.minY == icon.maxY + gap)
  }

  @Test("o painel nunca passa da margem da área visível")
  func staysInsideTheVisibleFrame() {
    let icons = [
      CGRect(x: 1394, y: 829, width: 46, height: 46),  // canto superior direito colado
      CGRect(x: 0, y: 829, width: 46, height: 46),  // canto superior esquerdo colado
      CGRect(x: 0, y: 0, width: 46, height: 46),  // canto inferior esquerdo colado
      CGRect(x: 1394, y: 0, width: 46, height: 46),  // canto inferior direito colado
    ]
    let safe = screen.insetBy(dx: inset, dy: inset)

    for icon in icons {
      let frame = place(icon: icon).frame
      #expect(safe.contains(frame), "ícone \(icon) levou o painel para \(frame)")
    }
  }

  @Test("funciona em monitor secundário com origem diferente de zero")
  func worksOnASecondaryScreen() {
    let secondary = CGRect(x: 1440, y: 100, width: 1920, height: 1080)
    let icon = CGRect(x: 3280, y: 1100, width: 46, height: 46)

    let placement = place(icon: icon, in: secondary)

    #expect(placement.frame.maxX == icon.maxX)
    #expect(placement.frame.maxY == icon.minY - gap)
    #expect(secondary.contains(placement.frame))
  }
}
