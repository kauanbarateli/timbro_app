import SwiftUI
import TimbroKit

/// Configurações › Geral: **Abrir ao iniciar sessão** (decisão do Kauan, 02/12). O tema não tem
/// controle aqui: a janela segue a aparência do macOS.
struct GeneralPane: View {
  var loginItem: LoginItemSetting

  var body: some View {
    SettingsPage(.general, subtitle: "Como o Timbro se comporta no seu Mac.") {
      VStack(alignment: .leading, spacing: 14) {
        SettingsToggle(
          title: "Abrir ao iniciar sessão",
          detail: "O Timbro abre quando você entra na sua conta do Mac.",
          isOn: Binding(get: { loginItem.isOn }, set: { loginItem.setOpenAtLogin($0) })
        )
        .disabled(!loginItem.canChange)
        if let notice = loginItem.notice {
          LoginItemNotice(notice: notice, openSystemSettings: loginItem.openSystemSettings)
        }
      }
    }
    .onAppear { loginItem.refresh() }
  }
}

/// Por que o interruptor está parado, bloqueado ou não pegou.
private struct LoginItemNotice: View {
  var notice: LoginItemSetting.Notice
  var openSystemSettings: () -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack(alignment: .firstTextBaseline, spacing: 8) {
        StatusMark(tone: tone)
        SettingsNote(text: text)
      }
      .accessibilityElement(children: .combine)
      if notice == .requiresApproval {
        Button("Abrir Ajustes do Sistema", action: openSystemSettings)
          .buttonStyle(.settings)
          .padding(.leading, 21)
      }
    }
  }

  private var tone: StatusTone {
    switch notice {
    case .developmentBuild: .neutral
    case .requiresApproval: .warning
    case .failed: .bad
    }
  }

  private var text: String {
    switch notice {
    case .developmentBuild:
      "Para ligar esta opção, mova o Timbro para a pasta Aplicativos e abra o app de lá."
    case .requiresApproval:
      "O macOS está bloqueando. Permita o Timbro em Ajustes do Sistema, nos itens de início de sessão."
    case .failed(let message):
      "Não foi possível mudar: \(message)"
    }
  }
}
