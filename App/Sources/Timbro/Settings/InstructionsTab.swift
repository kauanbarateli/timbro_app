import SwiftUI
import TimbroKit

/// Configurações › Instruções: no modo Local, motor, idioma, nome próprio, nomes e termos preferidos
/// e formato; depois, o que se pede ao Claude que organiza. Cada gravação congela uma cópia no
/// manifesto ao começar.
struct InstructionsTab: View {
  @Bindable var model: SettingsModel

  var body: some View {
    VStack(alignment: .leading, spacing: 20) {
      VStack(alignment: .leading, spacing: 5) {
        HStack(spacing: 8) {
          Text("Modo Local")
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(SettingsStyle.ink)
          SettingsPill(text: "Ativo", tint: SettingsStyle.good)
        }
        Text("A transcrição roda neste Mac. As instruções valem a partir da próxima gravação.")
          .font(.system(size: 11.5))
          .foregroundStyle(SettingsStyle.secondaryText)
      }

      engineSection

      SettingsSection(
        title: "Idioma",
        detail: model.engine.usesLanguage
          ? "O idioma em que as pessoas falam nas reuniões."
          : "Vale só para o motor Apple. O Parakeet reconhece o idioma sozinho."
      ) {
        Picker("Idioma", selection: $model.language) {
          ForEach(model.languages) { language in
            Text(language.name).tag(language.identifier)
          }
        }
        .labelsHidden()
        .pickerStyle(.menu)
        .fixedSize()
      }
      .opacity(model.engine.usesLanguage ? 1 : 0.55)

      SettingsSection(title: "Seu nome", detail: "Como você aparece no Markdown. Vazio usa Você.") {
        SettingsTextField(label: "Seu nome", placeholder: "Você", text: $model.ownName)
      }

      SettingsSection(
        title: "Nomes e termos preferidos",
        detail: model.termsReachEngine
          ? "Um por linha: pessoas, empresas e termos que o motor deve preferir ao reconhecer."
          : "O Parakeet v3 não usa esta lista. Com o Parakeet Ultra, ela vale."
      ) {
        TextEditor(text: $model.termsText)
          .font(.system(size: 12.5))
          .foregroundStyle(SettingsStyle.ink)
          .scrollContentBackground(.hidden)
          .scrollIndicators(.never)
          .padding(.horizontal, 6)
          .padding(.vertical, 6)
          .frame(height: 92)
          .settingsField()
          .accessibilityLabel("Nomes e termos preferidos")
      }
      .opacity(model.termsReachEngine ? 1 : 0.55)

      SettingsSection(title: "Formato") {
        SettingsCard {
          SettingsToggleRow(
            title: "Horário em cada fala",
            detail: "Começa cada fala com o horário da gravação, como 00:02:13 · Você.",
            isOn: $model.timestamps)
        }
      }

      // O que está acima é a transcrição neste Mac; daqui em diante é o texto que vai ao Claude.
      Rectangle().fill(SettingsStyle.hairline).frame(height: 1)

      GuidanceSection(model: model)

      Rectangle().fill(SettingsStyle.hairline).frame(height: 1)

      licensesSection
    }
    .task { await model.loadLanguages() }
  }

  // MARK: Motor de transcrição (ticket 23)

  private var engineSection: some View {
    SettingsSection(
      title: "Motor de transcrição",
      detail: "Como a fala vira texto, neste Mac. A escolha vale a partir da próxima gravação."
    ) {
      SettingsCard(padding: 0) {
        VStack(spacing: 0) {
          EngineRow(
            title: TranscriptionEngine.apple.name,
            detail: "Já vem no Mac. Segue o idioma e os termos preferidos.",
            isSelected: model.engine == .apple, isSelectable: true,
            choose: { model.chooseEngine(.apple) }
          ) {
            // Com o Parakeet escolhido e o modelo sumido, quem transcreve é a Apple.
            if model.engine == .apple || model.engineFallsBackToApple {
              SettingsPill(text: "Em uso", tint: SettingsStyle.good)
            }
          }
          Rectangle().fill(SettingsStyle.cardStroke).frame(height: 1)
          EngineRow(
            title: TranscriptionEngine.parakeet.name,
            // Com o v3 ainda em uso, a linha não promete os termos: o aviso embaixo explica.
            detail:
              "Mais fiel em reuniões com várias vozes. Baixa uma vez e depois roda sem rede. Reconhece o idioma sozinho"
              + (model.parakeetModel.usesPrevious ? "." : " e usa os termos preferidos."),
            isSelected: model.engine == .parakeet,
            isSelectable: model.canChoose(.parakeet),
            unavailableHint: "Baixe o modelo para escolher o Parakeet.",
            choose: { model.chooseEngine(.parakeet) }
          ) {
            if model.parakeetModel.usesPrevious {
              SettingsPill(
                text: model.engine == .parakeet ? "v3 em uso" : "v3 no Mac",
                tint: SettingsStyle.good)
            } else {
              ParakeetDownload(installation: model.parakeetModel)
            }
          }
        }
      }
      // Quem baixou o v3 antes continua com ele até o Ultra chegar.
      if model.parakeetModel.usesPrevious {
        HStack(alignment: .center, spacing: 12) {
          Text(
            "O Parakeet v3, que já está neste Mac, segue em uso até o Ultra chegar. O v3 não usa os termos preferidos."
          )
          .font(.system(size: 11.5))
          .foregroundStyle(SettingsStyle.secondaryText)
          .fixedSize(horizontal: false, vertical: true)
          Spacer(minLength: 0)
          ParakeetDownload(
            installation: model.parakeetModel,
            title: "Baixar o Parakeet Ultra (\(ParakeetModels.downloadMegabytes) MB)")
        }
      }
      if model.engineFallsBackToApple {
        Text(
          "O modelo do Parakeet não está mais neste Mac. As próximas gravações saem pela Apple até você baixá-lo de novo."
        )
        .font(.system(size: 11.5))
        .foregroundStyle(SettingsStyle.warning)
        .fixedSize(horizontal: false, vertical: true)
      }
    }
  }

  // MARK: Licenças

  private var licensesSection: some View {
    SettingsSection(
      title: "Licenças", detail: "Modelos e bibliotecas de terceiros usados pelo modo Local."
    ) {
      SettingsCard {
        VStack(alignment: .leading, spacing: 12) {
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
}

/// Uma linha da escolha de motor: o círculo de seleção, o nome, a explicação e, à direita, o
/// estado (em uso, baixar, baixando).
private struct EngineRow<Trailing: View>: View {
  var title: String
  var detail: String
  var isSelected: Bool
  var isSelectable: Bool
  var unavailableHint: String?
  var choose: () -> Void
  @ViewBuilder var trailing: Trailing

  init(
    title: String, detail: String, isSelected: Bool, isSelectable: Bool,
    unavailableHint: String? = nil, choose: @escaping () -> Void,
    @ViewBuilder trailing: () -> Trailing
  ) {
    self.title = title
    self.detail = detail
    self.isSelected = isSelected
    self.isSelectable = isSelectable
    self.unavailableHint = unavailableHint
    self.choose = choose
    self.trailing = trailing()
  }

  var body: some View {
    HStack(alignment: .center, spacing: 12) {
      Button(action: choose) {
        HStack(alignment: .top, spacing: 12) {
          ZStack {
            Circle().strokeBorder(
              isSelected ? SettingsStyle.ink : SettingsStyle.secondaryText, lineWidth: 1.5)
            if isSelected { Circle().fill(SettingsStyle.ink).padding(4) }
          }
          .frame(width: 16, height: 16)
          .padding(.top, 1)
          // Sem o modelo, só o círculo esmaece: a explicação continua legível para quem vai baixar.
          .opacity(isSelectable ? 1 : 0.45)
          .accessibilityHidden(true)
          VStack(alignment: .leading, spacing: 2) {
            Text(title)
              .font(.system(size: 12.5, weight: .medium))
              .foregroundStyle(SettingsStyle.ink)
            Text(detail)
              .font(.system(size: 11.5))
              .foregroundStyle(SettingsStyle.secondaryText)
              .fixedSize(horizontal: false, vertical: true)
          }
          Spacer(minLength: 0)
        }
        .contentShape(.rect)
      }
      .buttonStyle(SettingsRowButtonStyle())
      .disabled(!isSelectable)
      .accessibilityLabel(title)
      .accessibilityHint(isSelectable ? detail : (unavailableHint ?? detail))
      .accessibilityAddTraits(isSelected ? .isSelected : [])
      trailing
    }
    .padding(14)
  }
}

/// O estado do download do Parakeet Ultra: **Baixar (735 MB)**, o progresso, a falha com **Tentar
/// de novo**, ou "Baixado". Fica ao lado da escolha; com o v3 em uso, embaixo dela.
private struct ParakeetDownload: View {
  var installation: ModelInstallation
  var title = "Baixar (\(ParakeetModels.downloadMegabytes) MB)"

  var body: some View {
    switch installation.state {
    case .missing:
      SettingsButton(title: title, kind: .primary) { installation.install() }
    case .installing(let progress):
      HStack(spacing: 8) {
        ProgressView(value: progress)
          .progressViewStyle(.linear)
          .tint(SettingsStyle.ink)
          .frame(width: 96)
          .accessibilityLabel("Baixando o Parakeet Ultra")
          .accessibilityValue("\(percent(progress)) por cento")
        Text("\(percent(progress)) %")
          .font(.system(size: 11.5).monospacedDigit())
          .foregroundStyle(SettingsStyle.secondaryText)
          .frame(width: 38, alignment: .trailing)
          .accessibilityHidden(true)
      }
    case .failed(let message):
      VStack(alignment: .trailing, spacing: 6) {
        Text(message)
          .font(.system(size: 11))
          .foregroundStyle(SettingsStyle.warning)
          .multilineTextAlignment(.trailing)
          .fixedSize(horizontal: false, vertical: true)
          .frame(maxWidth: 190, alignment: .trailing)
        SettingsButton(title: "Tentar de novo") { installation.install() }
      }
    case .installed:
      SettingsPill(text: "Baixado", tint: SettingsStyle.good)
    }
  }

  private func percent(_ progress: Double) -> Int { Int((progress * 100).rounded(.down)) }
}

private struct LicenseRow: View {
  var name: String
  var text: LocalizedStringKey

  var body: some View {
    VStack(alignment: .leading, spacing: 2) {
      Text(name)
        .font(.system(size: 12.5, weight: .medium))
        .foregroundStyle(SettingsStyle.ink)
      Text(text)
        .font(.system(size: 11.5))
        .foregroundStyle(SettingsStyle.secondaryText)
        .tint(SettingsStyle.ink)
        .fixedSize(horizontal: false, vertical: true)
    }
    .accessibilityElement(children: .combine)
  }
}
