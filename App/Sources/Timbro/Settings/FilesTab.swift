import SwiftUI
import TimbroKit

/// Configurações › Arquivos: a pasta dos Markdown, **Organizar com o Claude**, **Manter áudio** e a
/// prévia do arquivo, que vai por último para os controles caberem na janela.
struct FilesTab: View {
  @Bindable var model: SettingsModel
  var chooseFolder: () -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: 22) {
      SettingsSection(
        title: "Pasta dos arquivos", detail: "Onde o Timbro salva o Markdown de cada reunião."
      ) {
        SettingsCard {
          HStack(spacing: 12) {
            Image(systemName: "folder.fill")
              .font(.system(size: 18))
              .foregroundStyle(SettingsStyle.secondaryText)
              .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
              Text(model.destinationLabel)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(SettingsStyle.ink)
              Text(pathText)
                .font(.system(size: 11))
                .foregroundStyle(SettingsStyle.secondaryText)
                .lineLimit(1)
                .truncationMode(.middle)
            }
            Spacer(minLength: 8)
            SettingsButton(title: "Usar a padrão") { model.restoreDefaultDestination() }
              .disabled(model.destinationFolder == nil)
            SettingsButton(title: "Escolher…", kind: .primary, action: chooseFolder)
          }
        }
      }

      SettingsSection(title: "Organização") {
        SettingsCard {
          VStack(alignment: .leading, spacing: 12) {
            SettingsToggleRow(
              title: "Organizar com o Claude",
              detail:
                "Depois de salvar, o texto da reunião vai ao Claude Code deste Mac e o arquivo vira a versão organizada: resumo, decisões, tarefas e falas limpas. O áudio não sai do Mac.",
              isOn: $model.organizeWithClaude)
            Rectangle().fill(SettingsStyle.hairline).frame(height: 1)
            StatusRow(label: "Estado", value: model.claudeCode.statusText, tint: claudeTint)
          }
        }
      }

      SettingsSection(title: "Áudio") {
        SettingsCard {
          SettingsToggleRow(
            title: "Manter áudio",
            detail:
              "Guarda o áudio da gravação na pasta da sessão depois de salvar. Desligado, ele é apagado ao salvar.",
            isOn: $model.keepAudio)
        }
      }

      SettingsSection(
        title: "Prévia do Markdown",
        detail: "Assim fica \(MarkdownPreview.fileName), antes de organizar."
      ) {
        // O exemplo de arquivo é escuro nos dois temas (prancha 06).
        SettingsCard(padding: 0) {
          ScrollView {
            Text(model.markdownPreview)
              .font(.system(size: 11, design: .monospaced))
              .foregroundStyle(SettingsStyle.previewText)
              .textSelection(.enabled)
              .frame(maxWidth: .infinity, alignment: .leading)
              .padding(12)
          }
          .frame(height: 200)
          // A última linha some aos poucos: o texto continua abaixo, na rolagem.
          .mask {
            VStack(spacing: 0) {
              Rectangle()
              LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                .frame(height: 22)
            }
          }
        }
        .settingsDarkSurface()
      }
    }
  }

  private var claudeTint: Color {
    switch model.claudeCode.status {
    case .ready: SettingsStyle.good
    case .loggedOut, .unknown: SettingsStyle.warning
    case .notFound: SettingsStyle.bad
    case nil: SettingsStyle.neutral
    }
  }

  /// O caminho como o Finder o abrevia: `~/Documents/Reuniões`.
  private var pathText: String {
    (model.effectiveDestination.path(percentEncoded: false) as NSString).abbreviatingWithTildeInPath
  }
}
