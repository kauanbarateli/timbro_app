import SwiftUI

/// Cores e medidas do quadro "Controles rápidos" (prancha 02, Figma 6-95), medidas na exportação
/// de 1600 px de largura, que está em escala 1:1 com os pontos.
enum Palette {
  /// Fundo do painel.
  static let panel = Color(hex: 0x151515)
  /// Fundo do ícone redondo.
  static let floatingIcon = Color(hex: 0x1A1A1A)
  /// O balão do formato Timbro: o grafite da marca (prancha 05, o ícone sobre a tela clara).
  static let bubble = Color(hex: 0x151515)
  /// Chips e botão de ajustes.
  static let control = Color(hex: 0x222222)
  static let controlHover = Color(hex: 0x2C2C2C)
  /// Linha entre as fontes e as ações.
  static let hairline = Color(hex: 0x242424)
  static let secondaryText = Color(hex: 0xA6A6A6)
  static let primaryButton = Color.white
  static let primaryButtonHover = Color(hex: 0xEDEDED)
  static let primaryButtonText = Color(hex: 0x151515)
  /// Trilho da barra de progresso (prancha 03).
  static let progressTrack = Color(hex: 0x292929)
  /// Onda sonora cinza do painel **Gravando** (prancha 03).
  static let waveformGray = Color(hex: 0xADADAD)
  /// Contorno dos controles cinza com **Aumentar Contraste**: 5,3:1 sobre o painel e 4,6:1 sobre
  /// o controle. Nas Configurações claras, 3,5:1 sobre o branco e 3,1:1 sobre o realce.
  static let contrastBorder = Color(hex: 0x8A8A8A)
  /// Fundo do texto selecionado nos campos de nome: o texto branco fica a 6,5:1 sobre ele, e ele
  /// a 2,5:1 do campo.
  static let textSelection = Color(hex: 0x5E5E5E)
  /// Anel do foco do teclado (ticket 19).
  static let focusRing = Color.white.opacity(0.9)
  /// Ícone em gravação: círculo branco com a onda grafite (prancha 03).
  static let recordingIcon = Color.white
}

extension Color {
  init(hex: UInt32) {
    self.init(
      .sRGB,
      red: Double((hex >> 16) & 0xFF) / 255,
      green: Double((hex >> 8) & 0xFF) / 255,
      blue: Double(hex & 0xFF) / 255
    )
  }
}

enum Metrics {
  enum Icon {
    /// Espaço transparente em volta do ícone para a sombra caber na janela. O tamanho do corpo
    /// depende do formato (`IconStyle.bodySize`).
    static let shadowInset: CGFloat = 14
    /// Quanto o ponteiro precisa andar para o clique virar arraste.
    static let dragThreshold: CGFloat = 3
  }

  enum Panel {
    static let width: CGFloat = 317
    static let height: CGFloat = 182
    static let cornerRadius: CGFloat = 14
    static let padding: CGFloat = 18
    /// Espaço entre o fundo do ícone e o topo do painel.
    static let gapToIcon: CGFloat = 13
    /// Margem entre o painel e a borda da área visível da tela.
    static let screenEdgeInset: CGFloat = 8
    /// Espaço transparente em volta do painel para a sombra caber na janela.
    static let shadowInset: CGFloat = 36
    static let controlRadius: CGFloat = 8
    static let chipHeight: CGFloat = 29
    static let buttonHeight: CGFloat = 34
  }

  /// Painéis da prancha 03 (Gravando, Preparando, Arquivo salvo), medidos nela: o painel mede
  /// 346 pt, contra os 317 pt da prancha 02.
  enum Status {
    static let width: CGFloat = 346
    static let cornerRadius: CGFloat = 15
    static let padding: CGFloat = 19
    /// Altura de **Gravando** e **Pausado**: os 197 pt da prancha mais 10 pt de respiro entre as
    /// legendas e o botão, que ficavam mais juntos do que os blocos de cima entre si.
    static let recordingHeight: CGFloat = 207
  }
}
