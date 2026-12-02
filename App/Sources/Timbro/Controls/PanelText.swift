import AppKit

/// O tamanho de um texto do painel, contado pelo AppKit com a mesma fonte, a mesma largura e o
/// mesmo espaço entre linhas que o SwiftUI usa: a janela precisa do tamanho antes de o SwiftUI
/// desenhar. Se a conta errar uma quebra, só o vão antes dos botões muda.
enum PanelText {
  /// Quantas linhas o texto ocupa, de uma até `limit`, e a altura delas.
  static func measure(
    _ text: String, fontSize: CGFloat, lineSpacing: CGFloat, width: CGFloat, limit: Int
  ) -> (lines: Int, height: CGFloat) {
    let font = NSFont.systemFont(ofSize: fontSize)
    let paragraph = NSMutableParagraphStyle()
    paragraph.lineSpacing = lineSpacing
    let bounds = NSAttributedString(
      string: text, attributes: [.font: font, .paragraphStyle: paragraph]
    ).boundingRect(
      with: CGSize(width: width, height: .greatestFiniteMagnitude),
      options: [.usesLineFragmentOrigin, .usesFontLeading])
    let lineHeight = NSLayoutManager().defaultLineHeight(for: font)
    let lines = min(max(Int((bounds.height / (lineHeight + lineSpacing)).rounded()), 1), limit)
    return (lines, CGFloat(lines) * lineHeight + CGFloat(lines - 1) * lineSpacing)
  }
}
