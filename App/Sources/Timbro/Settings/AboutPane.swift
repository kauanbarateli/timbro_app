import AppKit
import SwiftUI

/// Configurações › Sobre: a versão e as **Licenças** dos modelos e bibliotecas de terceiros.
struct AboutPane: View {
  var body: some View {
    Form {
      Section {
        HStack(spacing: 14) {
          Image(nsImage: NSApp.applicationIconImage)
            .resizable()
            .frame(width: 48, height: 48)
            .accessibilityHidden(true)
          VStack(alignment: .leading, spacing: 2) {
            Text("Timbro").font(.title2.weight(.semibold))
            Text(versionText).foregroundStyle(.secondary)
          }
        }
        .accessibilityElement(children: .combine)
      }
      Section {
        LicenseRow(
          name: "Parakeet TDT 0.6B v3",
          text:
            "Modelo da NVIDIA, licença [CC-BY-4.0](https://creativecommons.org/licenses/by/4.0/). Alterado: convertido para Core ML pela Fluid Inference. Só é baixado se você escolher o motor Parakeet."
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
      } header: {
        Text("Licenças")
      } footer: {
        Text("Modelos e bibliotecas de terceiros usados na transcrição.")
      }
    }
    .formStyle(.grouped)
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
  var text: LocalizedStringKey

  var body: some View {
    VStack(alignment: .leading, spacing: 2) {
      Text(name)
      Text(text)
        .font(.callout)
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
    }
    .accessibilityElement(children: .combine)
  }
}
