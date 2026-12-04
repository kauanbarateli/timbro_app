import SwiftUI
import TimbroKit

/// Configurações › Ícone: o formato do ícone flutuante (pranchas 04 e 05).
///
/// Em cima, a prévia na tela; embaixo, os cinco formatos em dois grupos. Tocar num cartão só o
/// marca e muda a prévia; **Usar este formato** é que troca o ícone da tela e guarda a escolha.
/// **Simular gravação** mostra o formato gravando com áudio simulado. Só a prévia usa áudio
/// simulado, e o relógio dela para quando a seção sai de vista.
struct IconPane: View {
  @Bindable var model: SettingsModel
  var preview: AppearancePreview

  var body: some View {
    Form {
      Section {
        PreviewScreen(style: model.previewStyle, preview: preview)
          .frame(maxWidth: 380)
          .frame(maxWidth: .infinity)
        HStack(spacing: 12) {
          SettingsNote(text: caption)
          Button(preview.isSimulating ? "Parar simulação" : "Simular gravação") {
            preview.toggleSimulation()
          }
          .fixedSize()
        }
      } header: {
        Text("Prévia na tela")
      }
      Section {
        styleGroup("Formas clássicas", styles: IconStyle.classics)
        styleGroup("Ícones animados", styles: IconStyle.animated)
        HStack {
          Spacer(minLength: 0)
          Button("Usar este formato") { model.applyPreviewStyle() }
            .buttonStyle(.borderedProminent)
            .disabled(!model.canApplyPreviewStyle)
        }
      } header: {
        Text("Formato do ícone flutuante")
      }
    }
    .formStyle(.grouped)
  }

  private var caption: String {
    preview.isSimulating
      ? "\(model.previewStyle.title), gravando com áudio simulado"
      : "\(model.previewStyle.title), em repouso"
  }

  private func styleGroup(_ title: String, styles: [IconStyle]) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      Text(title)
        .font(.callout)
        .foregroundStyle(.secondary)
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
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}

// MARK: Formatos

/// Um formato: o ícone parado, o nome, a marca de escolhido e, embaixo, **Em uso** no que está na
/// tela, com um ponto verde (não só a cor). No tema escuro o ícone fica sobre um pedaço de tela
/// clara, porque é grafite e sumiria no fundo escuro.
private struct StyleCard: View {
  var style: IconStyle
  var isSelected: Bool
  var isApplied: Bool
  var action: () -> Void

  @State private var isHovering = false
  @Environment(\.colorScheme) private var colorScheme

  var body: some View {
    Button(action: action) {
      VStack(spacing: 5) {
        ZStack {
          RoundedRectangle(cornerRadius: 7, style: .continuous)
            .fill(colorScheme == .dark ? PreviewStage.screen : Color.clear)
          IconComposite(style: style, pose: .idle) {
            StaticGlyph(style: style, input: IconMotionInput(pose: .idle))
          }
        }
        .frame(height: 56)
        HStack(spacing: 4) {
          Text(style.title)
            .font(.callout)
            .lineLimit(1)
          Spacer(minLength: 0)
          if isSelected {
            Image(systemName: "checkmark")
              .font(.caption.weight(.bold))
              .foregroundStyle(Color.accentColor)
              .accessibilityHidden(true)
          }
        }
        .padding(.horizontal, 2)
        HStack(spacing: 4) {
          if isApplied {
            Circle()
              .fill(SettingsStyle.good)
              .frame(width: 6, height: 6)
            Text("Em uso")
              .font(.caption2)
              .foregroundStyle(.secondary)
          }
          Spacer(minLength: 0)
        }
        // A linha existe em todos os cartões, para eles terem a mesma altura.
        .frame(height: 12)
        .padding(.horizontal, 2)
        .accessibilityHidden(true)
      }
      .padding(6)
      .frame(width: 100)
      .background(
        Color.primary.opacity(isSelected || isHovering ? 0.07 : 0),
        in: .rect(cornerRadius: 10)
      )
      .overlay {
        RoundedRectangle(cornerRadius: 10)
          .strokeBorder(
            isSelected ? Color.accentColor : Color(nsColor: .separatorColor),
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
    return IncreaseContrast.shared.isOn ? 3 : 2
  }
}

// MARK: Prévia

/// As cores e medidas da tela em miniatura, usadas pelos cartões e pela prévia.
enum PreviewStage {
  /// O cinza da tela do quadro (prancha 04).
  static let screen = Color(hex: 0xD9D9D9)
  static let screenHeight: CGFloat = 200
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
