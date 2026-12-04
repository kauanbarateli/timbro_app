import SwiftUI
import TimbroKit

/// Configurações › Transcrição: o motor, o idioma, o nome próprio e os nomes e termos preferidos.
/// Cada gravação congela uma cópia no manifesto ao começar.
struct TranscriptionPane: View {
  @Bindable var model: SettingsModel

  var body: some View {
    SettingsPage(.transcription, subtitle: "Como o áudio vira texto neste Mac.") {
      engineGroup
      SettingsDivider()
      HStack(alignment: .top, spacing: 20) {
        languageGroup
        nameGroup
      }
      SettingsDivider()
      termsGroup
    }
    .task { await model.loadLanguages() }
  }

  // MARK: Motor de transcrição (ticket 23)

  private var engineGroup: some View {
    SettingsGroup(
      title: "Motor de transcrição",
      note:
        "A transcrição roda neste Mac, e o áudio não sai dele. As mudanças valem a partir da próxima gravação."
    ) {
      VStack(spacing: 8) {
        ChoiceCard(
          title: TranscriptionEngine.apple.name,
          detail: "Já vem no Mac. Segue o idioma e os termos preferidos.",
          isSelected: model.engine == .apple,
          choose: { model.chooseEngine(.apple) })
        ChoiceCard(
          title: TranscriptionEngine.parakeet.name,
          detail:
            "Mais fiel em reuniões com várias vozes. Baixa uma vez e depois roda sem rede. Não usa o idioma nem os termos preferidos.",
          isSelected: model.engine == .parakeet,
          isSelectable: model.canChoose(.parakeet),
          unavailableHint: "Baixe o modelo para escolher o Parakeet.",
          choose: { model.chooseEngine(.parakeet) }
        ) {
          ParakeetDownload(installation: model.parakeetModel)
        }
      }
      // Com o Parakeet escolhido e o modelo sumido, quem transcreve é a Apple.
      if model.engineFallsBackToApple {
        SettingsNote(
          text:
            "O modelo do Parakeet não está mais neste Mac. As próximas gravações saem pela Apple até você baixá-lo de novo.",
          kind: .warning)
      }
    }
  }

  // MARK: Idioma e nome

  private var languageGroup: some View {
    SettingsGroup(
      title: "Idioma",
      note: model.engine.usesLanguageAndTerms
        ? "O idioma falado nas reuniões."
        : "Vale só para o motor Apple. O Parakeet reconhece o idioma sozinho."
    ) {
      Picker("Idioma", selection: $model.language) {
        ForEach(model.languages) { language in
          Text(language.name).tag(language.identifier)
        }
      }
      .labelsHidden()
      // O menu do sistema, sem a pílula dele, dentro de um campo como os outros.
      .buttonStyle(.borderless)
      .tint(SettingsStyle.ink)
      .padding(.horizontal, 5)
      .frame(maxWidth: .infinity, minHeight: SettingsStyle.fieldHeight, alignment: .leading)
      .settingsFieldBox(isFocused: false)
      .opacity(model.engine.usesLanguageAndTerms ? 1 : 0.55)
    }
  }

  private var nameGroup: some View {
    SettingsGroup(title: "Seu nome", note: "Como você aparece no arquivo. Vazio usa Você.") {
      SettingsTextField(label: "Seu nome", prompt: "Você", text: $model.ownName)
    }
  }

  // MARK: Nomes e termos preferidos

  private var termsGroup: some View {
    SettingsGroup(
      title: "Nomes e termos preferidos",
      note: model.engine.usesLanguageAndTerms
        ? "Um por linha: pessoas, empresas e termos que o motor deve preferir ao reconhecer."
        : "Vale só para o motor Apple. O Parakeet não usa esta lista."
    ) {
      SettingsTextArea(
        label: "Nomes e termos preferidos", text: $model.termsText, height: 108,
        showsScrollIndicators: false
      )
      .opacity(model.engine.usesLanguageAndTerms ? 1 : 0.55)
    }
  }
}

/// O estado do modelo do Parakeet ao lado da escolha: **Baixar (469 MB)**, o progresso, a falha
/// com **Tentar de novo**, ou "Baixado".
private struct ParakeetDownload: View {
  var installation: ModelInstallation

  var body: some View {
    switch installation.state {
    case .missing:
      Button("Baixar (\(ParakeetModels.approximateDownloadMegabytes) MB)") {
        installation.install()
      }
      .buttonStyle(.settings)
      .fixedSize()
    case .installing(let progress):
      HStack(spacing: 8) {
        ProgressView(value: progress)
          .progressViewStyle(.linear)
          .tint(SettingsStyle.ink)
          .frame(width: 96)
          .accessibilityLabel("Baixando o Parakeet")
          .accessibilityValue("\(percent(progress)) por cento")
        Text("\(percent(progress)) %")
          .font(.system(size: 12).monospacedDigit())
          .foregroundStyle(SettingsStyle.secondaryText)
          .frame(width: 40, alignment: .trailing)
          .accessibilityHidden(true)
      }
    case .failed(let message):
      VStack(alignment: .trailing, spacing: 6) {
        Text(message)
          .font(.system(size: 12))
          .foregroundStyle(SettingsStyle.warningText)
          .multilineTextAlignment(.trailing)
          .fixedSize(horizontal: false, vertical: true)
          .frame(maxWidth: 170, alignment: .trailing)
        Button("Tentar de novo") { installation.install() }
          .buttonStyle(.settingsSmall)
      }
    case .installed:
      SettingsConfirmation(text: "Baixado")
        .foregroundStyle(SettingsStyle.secondaryText)
        .fixedSize()
    }
  }

  private func percent(_ progress: Double) -> Int { Int((progress * 100).rounded(.down)) }
}
