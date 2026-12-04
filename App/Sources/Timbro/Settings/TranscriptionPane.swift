import SwiftUI
import TimbroKit

/// Configurações › Transcrição: o motor, o idioma, o nome próprio e os nomes e termos preferidos.
/// Cada gravação congela uma cópia no manifesto ao começar.
struct TranscriptionPane: View {
  @Bindable var model: SettingsModel

  var body: some View {
    Form {
      engineSection
      speechSection
      termsSection
    }
    .formStyle(.grouped)
    .task { await model.loadLanguages() }
  }

  // MARK: Motor de transcrição (ticket 23)

  private var engineSection: some View {
    Section {
      ChoiceRow(
        title: TranscriptionEngine.apple.name,
        detail: "Já vem no Mac. Segue o idioma e os termos preferidos.",
        isSelected: model.engine == .apple,
        choose: { model.chooseEngine(.apple) })
      ChoiceRow(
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
      // Com o Parakeet escolhido e o modelo sumido, quem transcreve é a Apple.
      if model.engineFallsBackToApple {
        SettingsNote(
          text:
            "O modelo do Parakeet não está mais neste Mac. As próximas gravações saem pela Apple até você baixá-lo de novo.",
          kind: .warning)
      }
    } header: {
      Text("Motor de transcrição")
    } footer: {
      Text(
        "A transcrição roda neste Mac, e o áudio não sai dele. As mudanças valem a partir da próxima gravação."
      )
    }
  }

  // MARK: Idioma e nome

  private var speechSection: some View {
    Section {
      Picker(selection: $model.language) {
        ForEach(model.languages) { language in
          Text(language.name).tag(language.identifier)
        }
      } label: {
        Text("Idioma")
        Text(
          model.engine.usesLanguageAndTerms
            ? "O idioma falado nas reuniões."
            : "Vale só para o motor Apple. O Parakeet reconhece o idioma sozinho.")
      }
      .opacity(model.engine.usesLanguageAndTerms ? 1 : 0.55)
      LabeledContent {
        TextField("Seu nome", text: $model.ownName, prompt: SettingsPrompt.text("Você"))
          .settingsField(width: 200)
          .accessibilityLabel("Seu nome")
      } label: {
        Text("Seu nome")
        Text("Como você aparece no arquivo. Vazio usa Você.")
      }
    }
  }

  // MARK: Nomes e termos preferidos

  private var termsSection: some View {
    Section {
      TextEditor(text: $model.termsText)
        .font(.body)
        .lineSpacing(2)
        .scrollContentBackground(.hidden)
        .scrollIndicators(.never)
        .frame(height: 92)
        .accessibilityLabel("Nomes e termos preferidos")
        .opacity(model.engine.usesLanguageAndTerms ? 1 : 0.55)
    } header: {
      Text("Nomes e termos preferidos")
    } footer: {
      Text(
        model.engine.usesLanguageAndTerms
          ? "Um por linha: pessoas, empresas e termos que o motor deve preferir ao reconhecer."
          : "Vale só para o motor Apple. O Parakeet não usa esta lista.")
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
      .fixedSize()
    case .installing(let progress):
      HStack(spacing: 8) {
        ProgressView(value: progress)
          .progressViewStyle(.linear)
          .frame(width: 96)
          .accessibilityLabel("Baixando o Parakeet")
          .accessibilityValue("\(percent(progress)) por cento")
        Text("\(percent(progress)) %")
          .font(.callout.monospacedDigit())
          .foregroundStyle(.secondary)
          .frame(width: 40, alignment: .trailing)
          .accessibilityHidden(true)
      }
    case .failed(let message):
      VStack(alignment: .trailing, spacing: 6) {
        Text(message)
          .font(.callout)
          .foregroundStyle(SettingsStyle.warningText)
          .multilineTextAlignment(.trailing)
          .fixedSize(horizontal: false, vertical: true)
          .frame(maxWidth: 190, alignment: .trailing)
        Button("Tentar de novo") { installation.install() }
      }
    case .installed:
      Text("Baixado").foregroundStyle(.secondary)
    }
  }

  private func percent(_ progress: Double) -> Int { Int((progress * 100).rounded(.down)) }
}
