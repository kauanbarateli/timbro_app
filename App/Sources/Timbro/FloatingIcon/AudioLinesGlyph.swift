import SwiftUI

/// As seis barras do ícone Redondo, medidas no quadro: 2 pt de largura, passo de 3,6 pt.
struct AudioLinesGlyph: View {
  static let barHeights: [CGFloat] = [5, 12, 18, 8, 13.5, 5]
  static let barWidth: CGFloat = 2
  static let pitch: CGFloat = 3.6

  var color: Color = .white

  var body: some View {
    HStack(spacing: Self.pitch - Self.barWidth) {
      ForEach(Array(Self.barHeights.enumerated()), id: \.offset) { _, height in
        Capsule()
          .fill(color)
          .frame(width: Self.barWidth, height: height)
      }
    }
    .accessibilityHidden(true)
  }
}
