import AppKit
import SwiftUI

/// Configurações › Sobre: a versão e as **Licenças** dos modelos e bibliotecas de terceiros.
struct AboutPane: View {
  var body: some View {
    SettingsPage(.about, subtitle: "A versão e as licenças do que o Timbro usa.") {
      HStack(spacing: 14) {
        Image(nsImage: NSApp.applicationIconImage)
          .resizable()
          .frame(width: 48, height: 48)
          .accessibilityHidden(true)
        VStack(alignment: .leading, spacing: 2) {
          Text("Timbro").font(.system(size: 20, weight: .semibold)).tracking(-0.4)
          Text(versionText).foregroundStyle(SettingsStyle.secondaryText)
        }
      }
      .accessibilityElement(children: .combine)
      SettingsDivider()
      SettingsGroup(
        title: "Licenças", detail: "Modelos e bibliotecas de terceiros usados na transcrição."
      ) {
        SettingsList {
          LicenseRow(
            name: "Parakeet Ultra",
            text:
              "Modelo da Moondream, um novo treino do Parakeet TDT 0.6B v3 da NVIDIA, licença [CC-BY-4.0](https://creativecommons.org/licenses/by/4.0/). Alterado: convertido para Core ML pela Fluid Inference, com o codificador em 8 bits. Só é baixado pelo botão do motor Parakeet."
          )
          LicenseRow(
            name: "Parakeet CTC 110M",
            text:
              "Modelo da NVIDIA, licença [CC-BY-4.0](https://creativecommons.org/licenses/by/4.0/). Alterado: convertido para Core ML pela Fluid Inference. Baixa junto com o Parakeet Ultra e reforça os termos preferidos."
          )
          LicenseRow(
            name: "Parakeet TDT 0.6B v3",
            text:
              "Modelo da NVIDIA, licença [CC-BY-4.0](https://creativecommons.org/licenses/by/4.0/). Alterado: convertido para Core ML pela Fluid Inference. O Timbro não o baixa mais: segue em uso em quem já o tinha, até o Ultra chegar."
          )
          LicenseRow(
            name: "Separação de vozes (pyannote Community-1)",
            text:
              "Segmentação do pyannote (Plaquet e Bredin, 2023), embeddings do WeSpeaker ResNet34 (Wang et al., 2023) e parâmetros PLDA do VBx, da BUT Speech@FIT (Landini et al., 2022). Licença [CC-BY-4.0](https://creativecommons.org/licenses/by/4.0/). Alterados: convertidos para Core ML pela Fluid Inference. Só são baixados pelo botão **Baixar (21 MB)** do modelo de vozes."
          )
          LicenseRow(
            name: "FluidAudio",
            text:
              "Biblioteca da Fluid Inference, licença [Apache-2.0](https://www.apache.org/licenses/LICENSE-2.0). Roda o Parakeet e separa as vozes da reunião. Inclui o fastcluster (© 2011 Daniel Müllner, © Google Inc.), licença [BSD de 2 cláusulas](https://opensource.org/license/bsd-2-clause)."
          )
        }
      }
    }
  }

  private var versionText: String {
    let info = Bundle.main.infoDictionary
    let version = info?["CFBundleShortVersionString"] as? String ?? "0"
    let build = info?["CFBundleVersion"] as? String ?? "0"
    return "Versão \(version) (\(build))"
  }
}

private struct LicenseRow: View {
  var name: String
  var text: String

  var body: some View {
    VStack(alignment: .leading, spacing: 3) {
      Text(name).font(.system(size: 13, weight: .medium))
      Text(Self.underliningLinks(text))
        .font(.system(size: 12))
        .foregroundStyle(SettingsStyle.secondaryText)
        // Os links saem na tinta, sublinhados: o azul seria a única cor da janela.
        .tint(SettingsStyle.ink)
        .lineSpacing(1.5)
        .fixedSize(horizontal: false, vertical: true)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(.vertical, 10)
    .accessibilityElement(children: .combine)
  }

  private static func underliningLinks(_ markdown: String) -> AttributedString {
    guard var text = try? AttributedString(markdown: markdown) else {
      return AttributedString(markdown)
    }
    for run in text.runs where run.link != nil {
      text[run.range].underlineStyle = Text.LineStyle.single
    }
    return text
  }
}
