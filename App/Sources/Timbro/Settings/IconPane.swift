import SwiftUI
import TimbroKit

/// Configurações › Ícone: o formato do ícone flutuante (pranchas 04 e 05).
///
/// À esquerda, os cinco formatos em dois grupos; à direita, o cartão escuro com a prévia na tela.
/// Tocar num cartão só o marca e muda a prévia; **Usar este formato** é que troca o ícone da tela e
/// guarda a escolha. **Simular gravação** mostra o formato gravando com áudio simulado. Só a prévia
/// usa áudio simulado, e o relógio dela para quando a seção sai de vista.
struct IconPane: View {
  @Bindable var model: SettingsModel
  var preview: AppearancePreview

  var body: some View {
    SettingsPage(.icon, subtitle: "Escolha o formato do ícone flutuante.") {
      styleGroup("Formas clássicas", styles: IconStyle.classics)
      styleGroup("Ícones animados", styles: IconStyle.animated)
      HStack {
        Spacer(minLength: 0)
        Button("Usar este formato") { model.applyPreviewStyle() }
          .buttonStyle(.settingsPrimary)
          .disabled(!model.canApplyPreviewStyle)
      }
    } card: {
      PreviewCard(symbol: "display", title: "Prévia na tela") {
        PreviewScreen(style: model.previewStyle, preview: preview)
        VStack(alignment: .leading, spacing: 2) {
          Text(preview.isSimulating ? "Gravando · áudio simulado" : "Em repouso")
            .font(.system(size: 11))
            .foregroundStyle(SettingsStyle.cardSecondaryText)
          Text(model.previewStyle.title)
            .font(.system(size: 12.5, weight: .medium))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        Button(preview.isSimulating ? "Parar simulação" : "Simular gravação") {
          preview.toggleSimulation()
        }
        .buttonStyle(SettingsButtonStyle(kind: .onCard, fillsWidth: true))
      }
    }
  }

  private func styleGroup(_ title: String, styles: [IconStyle]) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      Text(title)
        .font(.system(size: 12, weight: .medium))
        .accessibilityAddTraits(.isHeader)
      // Três colunas iguais nos dois grupos, para os cartões terem a mesma largura.
      Grid(horizontalSpacing: 8) {
        GridRow {
          ForEach(0..<3, id: \.self) { column in
            if column < styles.count {
              card(styles[column])
            } else {
              Color.clear.gridCellUnsizedAxes(.vertical)
            }
          }
        }
      }
    }
  }

  private func card(_ style: IconStyle) -> some View {
    StyleCard(
      style: style, isSelected: model.previewStyle == style, isApplied: model.iconStyle == style
    ) {
      model.previewStyle = style
    }
  }
}

// MARK: Formatos

/// Um formato: o ícone parado, o nome, a marca de escolhido e, embaixo, **Em uso** no que está na
/// tela. No tema escuro o ícone fica sobre um pedaço de tela clara, porque é grafite e sumiria no
/// fundo escuro.
private struct StyleCard: View {
  var style: IconStyle
  var isSelected: Bool
  var isApplied: Bool
  var action: () -> Void

  @State private var isHovering = false
  @Environment(\.colorScheme) private var colorScheme

  var body: some View {
    Button(action: action) {
      VStack(spacing: 4) {
        ZStack {
          RoundedRectangle(cornerRadius: 7, style: .continuous)
            .fill(colorScheme == .dark ? PreviewStage.screen : Color.clear)
          IconComposite(style: style, pose: .idle) {
            StaticGlyph(style: style, input: IconMotionInput(pose: .idle))
          }
        }
        .frame(height: 54)
        HStack(spacing: 4) {
          Text(style.title)
            .font(.system(size: 12))
            .lineLimit(1)
          Spacer(minLength: 0)
          if isSelected {
            Image(systemName: "checkmark")
              .font(.system(size: 10, weight: .semibold))
              .accessibilityHidden(true)
          }
        }
        .padding(.horizontal, 3)
        // A linha existe em todos os cartões, para eles terem a mesma altura.
        Text(isApplied ? "Em uso" : " ")
          .font(.system(size: 10.5))
          .foregroundStyle(SettingsStyle.secondaryText)
          .frame(maxWidth: .infinity, alignment: .leading)
          .padding(.horizontal, 3)
          .accessibilityHidden(true)
      }
      .padding(7)
      .frame(maxWidth: .infinity)
      .background(
        isSelected || isHovering ? SettingsStyle.selected : SettingsStyle.field,
        in: .rect(cornerRadius: SettingsStyle.choiceRadius)
      )
      .overlay {
        RoundedRectangle(cornerRadius: SettingsStyle.choiceRadius)
          .strokeBorder(
            isSelected ? SettingsStyle.selectionStroke : SettingsStyle.stroke,
            lineWidth: selectionWidth)
      }
      .contrastBorder(radius: SettingsStyle.choiceRadius, isWanted: !isSelected)
      .contentShape(.rect(cornerRadius: SettingsStyle.choiceRadius))
      .contentShape(.focusEffect, .rect(cornerRadius: SettingsStyle.choiceRadius))
    }
    .buttonStyle(RowButtonStyle())
    .onHover { isHovering = $0 }
    .accessibilityLabel(style.title)
    .accessibilityValue(isApplied ? "Em uso" : "")
    .accessibilityAddTraits(isSelected ? .isSelected : [])
  }

  /// Com **Aumentar Contraste**, os outros cartões ganham contorno, e o marcado engrossa para
  /// continuar se destacando deles.
  private var selectionWidth: CGFloat {
    guard isSelected else { return 1 }
    return IncreaseContrast.shared.isOn ? 2.5 : 1.5
  }
}

// MARK: Prévia

/// As cores e medidas da tela em miniatura, usadas pelos cartões e pela prévia.
enum PreviewStage {
  /// O cinza da tela do quadro (prancha 04).
  static let screen = Color(hex: 0xD9D9D9)
  static let screenHeight: CGFloat = 214
}

/// A tela em miniatura: uma janela de reunião e o ícone no canto, como ele fica na tela.
private struct PreviewScreen: View {
  var style: IconStyle
  var preview: AppearancePreview

  @Environment(\.iconReduceMotion) private var reduceMotion

  private var pose: IconPose { preview.isSimulating ? .recording : .idle }

  var body: some View {
    ZStack(alignment: .topTrailing) {
      RoundedRectangle(cornerRadius: 8, style: .continuous).fill(PreviewStage.screen)
      MockMeetingWindow()
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .padding(.horizontal, 10)
        .padding(.bottom, 12)
      icon.padding(12)
    }
    .frame(height: PreviewStage.screenHeight)
    // A tela de exemplo é sempre clara: é a tela de quem usa, não a janela de ajustes.
    .environment(\.colorScheme, .light)
    .contrastBorder(radius: 8)
    .onVisibilityChange { preview.setVisible($0) }
    .accessibilityElement(children: .ignore)
    .accessibilityAddTraits(.isImage)
    .accessibilityLabel(
      "Prévia do formato \(style.title), \(preview.isSimulating ? "gravando, com áudio simulado" : "em repouso")"
    )
  }

  private var icon: some View {
    IconComposite(style: style, pose: pose) {
      LiveGlyph(
        style: style, pose: pose, reduceMotion: reduceMotion, source: preview.source,
        isVisible: preview.isVisible, countsAsPreview: true)
    }
    .id(style)
    .transition(reduceMotion ? .identity : .scale(scale: 0.9).combined(with: .opacity))
    .animation(reduceMotion ? nil : .snappy(duration: 0.22), value: style)
  }
}

/// Uma janela de reunião desenhada com formas, só para o ícone ter o que cobrir.
private struct MockMeetingWindow: View {
  var body: some View {
    VStack(spacing: 6) {
      HStack(spacing: 3) {
        dots
        Spacer(minLength: 0)
      }
      HStack(spacing: 6) {
        tile
        tile
      }
      dots.frame(maxWidth: .infinity)
    }
    .padding(8)
    .background(.white.opacity(0.55), in: .rect(cornerRadius: 6))
    .accessibilityHidden(true)
  }

  private var dots: some View {
    HStack(spacing: 3) {
      ForEach(0..<3, id: \.self) { _ in
        Circle().fill(.black.opacity(0.16)).frame(width: 3.5, height: 3.5)
      }
    }
  }

  private var tile: some View {
    RoundedRectangle(cornerRadius: 4, style: .continuous)
      .fill(.white.opacity(0.7))
      .frame(height: 44)
      .overlay { Circle().fill(.black.opacity(0.26)).frame(width: 10, height: 10) }
  }
}
