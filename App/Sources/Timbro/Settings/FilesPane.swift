import SwiftUI
import TimbroKit

/// Configurações › Arquivos: a pasta dos Markdown, o horário em cada fala, **Manter áudio** e o
/// exemplo do arquivo, sem a organização e organizado.
struct FilesPane: View {
  @Bindable var model: SettingsModel
  var navigation: SettingsNavigation
  var chooseFolder: () -> Void

  var body: some View {
    Form {
      folderSection
      Section {
        SettingsToggle(
          title: "Horário em cada fala",
          detail: "Começa cada fala com o horário da gravação, como 00:02:13 · Você.",
          isOn: $model.timestamps)
        SettingsToggle(
          title: "Manter áudio",
          detail:
            "Guarda o áudio na pasta da sessão. Desligado, o áudio é apagado depois de salvar.",
          isOn: $model.keepAudio)
      }
      exampleSection
    }
    .formStyle(.grouped)
  }

  // MARK: Pasta

  private var folderSection: some View {
    Section {
      HStack(spacing: 10) {
        Image(systemName: "folder")
          .foregroundStyle(.secondary)
          .accessibilityHidden(true)
        VStack(alignment: .leading, spacing: 2) {
          Text(model.destinationLabel)
          Text(pathText)
            .font(.callout)
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .truncationMode(.middle)
        }
        .accessibilityElement(children: .combine)
        Spacer(minLength: 8)
        Button("Usar a padrão") { model.restoreDefaultDestination() }
          .disabled(model.destinationFolder == nil)
          .fixedSize()
        Button("Escolher…", action: chooseFolder)
          .fixedSize()
      }
    } header: {
      Text("Pasta dos arquivos")
    } footer: {
      Text("O Timbro salva aqui o Markdown de cada reunião.")
    }
  }

  /// O caminho como o Finder o abrevia: `~/Documents/Reuniões`.
  private var pathText: String {
    (model.effectiveDestination.path(percentEncoded: false) as NSString).abbreviatingWithTildeInPath
  }

  // MARK: Exemplo

  /// Sem escolha, vale o que o arquivo vai ser: organizado se a organização estiver ligada.
  private var exampleKind: FilePreviewKind {
    navigation.filePreview ?? (model.organizeWithClaude ? .organized : .transcript)
  }

  private var exampleSection: some View {
    Section {
      Picker(
        "Mostrar", selection: Binding(get: { exampleKind }, set: { navigation.filePreview = $0 })
      ) {
        ForEach(FilePreviewKind.allCases) { kind in
          Text(kind.title).tag(kind)
        }
      }
      .pickerStyle(.segmented)
      Text(exampleText)
        .font(.system(.callout, design: .monospaced))
        .textSelection(.enabled)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    } header: {
      Text("Exemplo do arquivo")
    } footer: {
      Text(exampleNote)
    }
  }

  private var exampleText: String {
    switch exampleKind {
    case .transcript: model.markdownPreview.trimmingCharacters(in: .newlines)
    case .organized: model.organizedPreview.trimmingCharacters(in: .newlines)
    }
  }

  private var exampleNote: String {
    switch exampleKind {
    case .transcript: "Como fica \(MarkdownPreview.fileName) sem a organização."
    case .organized: "Como fica o arquivo depois que o Claude organiza, sem o cabeçalho."
    }
  }
}
