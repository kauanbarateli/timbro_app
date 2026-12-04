import SwiftUI
import TimbroKit

/// Configurações › Arquivos (prancha 06): a pasta dos Markdown, o horário em cada fala e **Manter
/// áudio**; à direita, o cartão escuro com o exemplo do arquivo, sem a organização e organizado.
struct FilesPane: View {
  @Bindable var model: SettingsModel
  var navigation: SettingsNavigation
  var chooseFolder: () -> Void

  /// A pasta mudou nesta visita à seção: o ✓ confirma ao lado dos botões.
  @State private var folderWasChanged = false

  var body: some View {
    SettingsPage(.files, subtitle: "Escolha onde suas transcrições serão salvas neste Mac.") {
      folderGroup
      SettingsDivider()
      SettingsToggle(
        title: "Horário em cada fala",
        detail: "Começa cada fala com o horário da gravação, como 00:02:13 · Você.",
        isOn: $model.timestamps)
      SettingsToggle(
        title: "Manter áudio",
        detail: "Guarda o áudio na pasta da sessão. Desligado, o áudio é apagado depois de salvar.",
        isOn: $model.keepAudio)
      SettingsDivider()
      formatRow
    } card: {
      exampleCard
    }
    .onChange(of: model.effectiveDestination) { folderWasChanged = true }
  }

  // MARK: Pasta

  private var folderGroup: some View {
    SettingsGroup(title: "Pasta de destino") {
      HStack(spacing: 10) {
        Image(systemName: "folder")
          .foregroundStyle(SettingsStyle.secondaryText)
          .accessibilityHidden(true)
        VStack(alignment: .leading, spacing: 1) {
          Text(model.destinationLabel)
            .lineLimit(1)
          Text(pathText)
            .font(.system(size: 11.5))
            .foregroundStyle(SettingsStyle.secondaryText)
            .lineLimit(1)
            .truncationMode(.middle)
        }
      }
      .accessibilityElement(children: .combine)
      .padding(.horizontal, 12)
      .padding(.vertical, 8)
      .frame(maxWidth: .infinity, alignment: .leading)
      .settingsFieldBox(isFocused: false)
      WrappingRow {
        Button("Escolher pasta…", action: chooseFolder)
          .buttonStyle(.settings)
        Button("Usar a padrão") { model.restoreDefaultDestination() }
          .buttonStyle(.settings)
          .disabled(model.destinationFolder == nil)
        if folderWasChanged {
          SettingsConfirmation(text: "Pasta atualizada")
            .frame(height: 32)
        }
      }
    }
  }

  /// O caminho como o Finder o abrevia: `~/Documents/Reuniões`.
  private var pathText: String {
    (model.effectiveDestination.path(percentEncoded: false) as NSString).abbreviatingWithTildeInPath
  }

  private var formatRow: some View {
    HStack(alignment: .firstTextBaseline, spacing: 10) {
      Image(systemName: "doc.text")
        .accessibilityHidden(true)
      VStack(alignment: .leading, spacing: 3) {
        Text("Markdown (.md)").font(.system(size: 13, weight: .medium))
        SettingsNote(text: "Um arquivo por reunião, com a transcrição completa.")
      }
    }
    .accessibilityElement(children: .combine)
  }

  // MARK: Exemplo

  /// Sem escolha, vale o que o arquivo vai ser: organizado se a organização estiver ligada.
  private var exampleKind: FilePreviewKind {
    navigation.filePreview ?? (model.organizeWithClaude ? .organized : .transcript)
  }

  private var exampleCard: some View {
    PreviewCard(symbol: "doc.text", title: "Exemplo do arquivo") {
      Picker(
        "Mostrar", selection: Binding(get: { exampleKind }, set: { navigation.filePreview = $0 })
      ) {
        ForEach(FilePreviewKind.allCases) { kind in
          Text(kind.title).tag(kind)
        }
      }
      .pickerStyle(.segmented)
      .labelsHidden()
      // Sem o azul do sistema: o segmento escolhido é um cinza mais claro que o cartão.
      .tint(SettingsStyle.cardSelectedSegment)
      Text(MarkdownPreview.fileName)
        .font(.system(size: 11.5, weight: .medium))
        .fixedSize(horizontal: false, vertical: true)
      SettingsDivider(color: SettingsStyle.cardHairline)
      Text(Self.highlighted(exampleText))
        .font(.system(size: 10.5, design: .monospaced))
        .lineSpacing(2)
        .textSelection(.enabled)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
      Text(exampleNote)
        .font(.system(size: 11))
        .foregroundStyle(SettingsStyle.cardSecondaryText)
        .fixedSize(horizontal: false, vertical: true)
    }
  }

  private var exampleText: String {
    switch exampleKind {
    case .transcript: Self.withoutFrontMatter(model.markdownPreview)
    case .organized: model.organizedPreview.trimmingCharacters(in: .newlines)
    }
  }

  private var exampleNote: String {
    switch exampleKind {
    case .transcript: "Sem a organização do Claude. O cabeçalho de dados não aparece."
    case .organized: "Depois que o Claude organiza. O cabeçalho de dados não aparece."
    }
  }

  /// O corpo do arquivo, como o da prévia organizada: o cabeçalho de dados entre `---` não cabe no
  /// cartão e não muda com o que se configura aqui, fora o seu nome nos falantes.
  private static func withoutFrontMatter(_ file: String) -> String {
    let body = file.range(of: "\n---\n\n").map { String(file[$0.upperBound...]) } ?? file
    return body.trimmingCharacters(in: .newlines)
  }

  /// O Markdown como no cartão da prancha: os títulos e o que vai entre `**` em branco, o resto em
  /// cinza claro. O texto fica inteiro, com as marcas, porque é um exemplo do arquivo.
  private static func highlighted(_ markdown: String) -> AttributedString {
    var result = AttributedString()
    let lines = markdown.split(separator: "\n", omittingEmptySubsequences: false)
    for (index, line) in lines.enumerated() {
      var piece = AttributedString(String(line))
      if line.hasPrefix("#") {
        piece.foregroundColor = SettingsStyle.cardText
        piece.font = .system(size: 10.5, weight: .semibold, design: .monospaced)
      } else {
        piece.foregroundColor = SettingsStyle.cardSecondaryText
        for match in line.matches(of: /\*\*[^*]+\*\*/) {
          if let range = piece.range(of: String(match.output)) {
            piece[range].foregroundColor = SettingsStyle.cardText
          }
        }
      }
      result += piece
      if index < lines.count - 1 { result += AttributedString("\n") }
    }
    return result
  }
}
