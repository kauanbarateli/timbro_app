import SwiftUI
import TimbroKit

/// Configurações › Aparência: o formato do ícone flutuante (pranchas 04 e 05) e o tema.
///
/// À esquerda, os cinco formatos em dois grupos. Tocar num cartão só o marca e muda a prévia;
/// **Usar este formato** é que troca o ícone da tela e guarda a escolha. À direita, a prévia na
/// tela, onde **Simular gravação** mostra o formato gravando com áudio simulado. Só a prévia usa
/// áudio simulado, e o relógio dela para quando a aba sai de vista.
struct AppearanceTab: View {
  @Bindable var model: SettingsModel
  var preview: AppearancePreview

  @Environment(\.colorScheme) private var colorScheme

  var body: some View {
    VStack(alignment: .leading, spacing: 24) {
      HStack(alignment: .top, spacing: 22) {
        StylePicker(model: model)
        PreviewCard(style: model.previewStyle, preview: preview)
      }
      themeSection
    }
  }

  private var themeSection: some View {
    SettingsSection(
      title: "Tema",
      detail:
        "Esta janela segue a aparência do macOS. O painel e o ícone flutuante continuam escuros."
    ) {
      SettingsCard {
        HStack(spacing: 12) {
          Image(systemName: "circle.lefthalf.filled")
            .font(.system(size: 16))
            .foregroundStyle(SettingsStyle.secondaryText)
            .accessibilityHidden(true)
          VStack(alignment: .leading, spacing: 2) {
            Text("Automático")
              .font(.system(size: 12.5, weight: .medium))
              .foregroundStyle(SettingsStyle.ink)
            Text(
              "Agora no \(colorScheme == .dark ? "escuro" : "claro"). Mude em Ajustes do Sistema › Aparência."
            )
            .font(.system(size: 11.5))
            .foregroundStyle(SettingsStyle.secondaryText)
          }
          Spacer(minLength: 8)
          SettingsPill(text: "Ativo", tint: SettingsStyle.good)
        }
      }
    }
  }
}

// MARK: Formatos

private struct StylePicker: View {
  @Bindable var model: SettingsModel

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      VStack(alignment: .leading, spacing: 3) {
        Text("Ícone flutuante")
          .font(.system(size: 13, weight: .semibold))
          .foregroundStyle(SettingsStyle.ink)
        Text("Escolha o formato do ícone flutuante.")
          .font(.system(size: 11.5))
          .foregroundStyle(SettingsStyle.secondaryText)
      }
      group("Formas clássicas", styles: IconStyle.classics)
      group("Ícones animados", styles: IconStyle.animated)
      HStack {
        Spacer(minLength: 0)
        SettingsButton(title: "Usar este formato", kind: .primary) { model.applyPreviewStyle() }
          .disabled(!model.canApplyPreviewStyle)
      }
    }
    .frame(width: 316, alignment: .leading)
  }

  private func group(_ title: String, styles: [IconStyle]) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      Text(title)
        .font(.system(size: 11.5, weight: .medium))
        .foregroundStyle(SettingsStyle.secondaryText)
      HStack(spacing: 8) {
        ForEach(styles) { style in
          StyleCard(
            style: style, isSelected: model.previewStyle == style,
            isApplied: model.iconStyle == style
          ) {
            model.previewStyle = style
          }
        }
      }
    }
  }
}

/// Um formato: o ícone parado, o nome e a marca de escolhido. Um ponto verde diz qual está em uso.
/// No tema escuro o ícone fica sobre um pedaço de tela clara, porque é grafite e sumiria no cartão
/// escuro. No claro ele vai direto no cartão branco, como nas pranchas 04 e 05.
private struct StyleCard: View {
  var style: IconStyle
  var isSelected: Bool
  var isApplied: Bool
  var action: () -> Void

  @State private var isHovering = false
  @Environment(\.colorScheme) private var colorScheme

  var body: some View {
    Button(action: action) {
      VStack(spacing: 7) {
        ZStack(alignment: .topTrailing) {
          RoundedRectangle(cornerRadius: 7, style: .continuous)
            .fill(colorScheme == .dark ? PreviewStage.screen : Color.clear)
          IconComposite(style: style, pose: .idle) {
            StaticGlyph(style: style, input: IconMotionInput(pose: .idle))
          }
          .frame(maxWidth: .infinity, maxHeight: .infinity)
          if isApplied {
            Circle()
              .fill(SettingsStyle.good)
              .frame(width: 7, height: 7)
              .padding(6)
              .accessibilityHidden(true)
          }
        }
        .frame(height: 56)
        HStack(spacing: 4) {
          Text(style.title)
            .font(.system(size: 11.5, weight: .medium))
            .foregroundStyle(SettingsStyle.ink)
          Spacer(minLength: 0)
          if isSelected {
            Image(systemName: "checkmark")
              .font(.system(size: 9.5, weight: .bold))
              .foregroundStyle(SettingsStyle.ink)
              .accessibilityHidden(true)
          } else if isApplied {
            // Não só a cor: o texto diz qual formato está em uso.
            Text("Em uso")
              .font(.system(size: 9.5))
              .foregroundStyle(SettingsStyle.good)
              .accessibilityHidden(true)
          }
        }
        .padding(.horizontal, 2)
      }
      .padding(6)
      .frame(width: 100)
      .background(
        isSelected || isHovering ? SettingsStyle.highlight : SettingsStyle.card,
        in: .rect(cornerRadius: 10)
      )
      .overlay {
        RoundedRectangle(cornerRadius: 10)
          .strokeBorder(
            isSelected ? SettingsStyle.selectionStroke : SettingsStyle.cardStroke,
            lineWidth: selectionWidth)
      }
      .contrastBorder(radius: 10, isWanted: !isSelected)
      .contentShape(.rect)
    }
    .buttonStyle(.plain)
    .onHover { isHovering = $0 }
    .accessibilityLabel(style.title)
    .accessibilityValue(isApplied ? "Em uso" : "")
    .accessibilityAddTraits(isSelected ? .isSelected : [])
  }

  /// Com **Aumentar Contraste**, os outros cartões ganham contorno, e o marcado engrossa para
  /// continuar se destacando deles.
  private var selectionWidth: CGFloat {
    guard isSelected else { return 1 }
    return IncreaseContrast.shared.isOn ? 2 : 1.5
  }
}

// MARK: Prévia

/// As cores e medidas da tela em miniatura, usadas pelos cartões e pela prévia.
enum PreviewStage {
  /// O cinza da tela do quadro (prancha 04).
  static let screen = Color(hex: 0xD9D9D9)
  static let screenHeight: CGFloat = 214
}

private struct PreviewCard: View {
  var style: IconStyle
  var preview: AppearancePreview

  @Environment(\.iconReduceMotion) private var reduceMotion

  private var pose: IconPose { preview.isSimulating ? .recording : .idle }

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack(spacing: 6) {
        Image(systemName: "display")
          .font(.system(size: 11))
          .accessibilityHidden(true)
        Text("Prévia na tela")
          .font(.system(size: 11, weight: .medium))
      }
      .foregroundStyle(SettingsStyle.ink)
      Rectangle().fill(SettingsStyle.hairline).frame(height: 1)
      screen
      caption
      SettingsButton(title: preview.isSimulating ? "Ver repouso" : "Simular gravação") {
        preview.toggleSimulation()
      }
      .frame(maxWidth: .infinity)
    }
    .padding(14)
    .frame(width: 230, alignment: .leading)
    .background(SettingsStyle.card, in: .rect(cornerRadius: 12))
    .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(SettingsStyle.cardStroke) }
    .contrastBorder(radius: 12)
    // A prévia é escura nos dois temas (prancha 04).
    .settingsDarkSurface()
  }

  /// A tela em miniatura: uma janela de reunião e o ícone no canto, como ele fica na tela.
  private var screen: some View {
    ZStack(alignment: .topTrailing) {
      RoundedRectangle(cornerRadius: 8, style: .continuous).fill(PreviewStage.screen)
      MockMeetingWindow()
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .padding(.horizontal, 10)
        .padding(.bottom, 12)
      icon.padding(12)
    }
    .frame(height: PreviewStage.screenHeight)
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

  private var caption: some View {
    VStack(alignment: .leading, spacing: 2) {
      Text(captionText)
        .font(.system(size: 10.5))
        .foregroundStyle(SettingsStyle.secondaryText)
      if showsStyleName {
        Text(style.title)
          .font(.system(size: 11.5, weight: .medium))
          .foregroundStyle(SettingsStyle.ink)
      }
    }
    .frame(maxWidth: .infinity, minHeight: 30, alignment: .leading)
  }

  private var showsStyleName: Bool { !preview.isSimulating && !style.isAnimated }

  private var captionText: String {
    if preview.isSimulating { return "Gravando · áudio simulado" }
    return style.isAnimated ? "Em repouso" : "Visível sobre a reunião"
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
