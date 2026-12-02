import SwiftUI
import TimbroKit

/// Configurações › Geral: **Abrir ao iniciar sessão** (decisão do Kauan, 02/12).
struct GeneralTab: View {
  var loginItem: LoginItemSetting

  var body: some View {
    SettingsSection(
      title: "Início de sessão",
      detail: "Para o Timbro já estar na tela quando a primeira reunião começar."
    ) {
      SettingsCard {
        VStack(alignment: .leading, spacing: 12) {
          SettingsToggleRow(
            title: "Abrir ao iniciar sessão",
            detail: "Abre o Timbro quando você entra na sua conta do Mac.",
            isOn: Binding(get: { loginItem.isOn }, set: { loginItem.setOpenAtLogin($0) })
          )
          .disabled(!loginItem.canChange)
          .opacity(loginItem.canChange ? 1 : 0.55)
          if let notice = loginItem.notice {
            Divider().overlay(SettingsStyle.hairline)
            LoginItemNotice(notice: notice, openSystemSettings: loginItem.openSystemSettings)
          }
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
    HStack(alignment: .center, spacing: 12) {
      HStack(alignment: .firstTextBaseline, spacing: 8) {
        Image(systemName: symbol)
          .font(.system(size: 11.5))
          .foregroundStyle(tint)
          .accessibilityHidden(true)
        Text(text)
          .font(.system(size: 11.5))
          .foregroundStyle(SettingsStyle.secondaryText)
          .fixedSize(horizontal: false, vertical: true)
      }
      Spacer(minLength: 0)
      if notice == .requiresApproval {
        SettingsButton(title: "Abrir Ajustes do Mac", action: openSystemSettings)
      }
    }
  }

  private var symbol: String {
    switch notice {
    case .developmentBuild: "hammer"
    case .requiresApproval: "exclamationmark.triangle.fill"
    case .failed: "xmark.circle.fill"
    }
  }

  private var tint: Color {
    switch notice {
    case .developmentBuild: SettingsStyle.secondaryText
    case .requiresApproval: SettingsStyle.warning
    case .failed: SettingsStyle.bad
    }
  }

  private var text: String {
    switch notice {
    case .developmentBuild:
      "Este é um Timbro de desenvolvimento, fora de Aplicativos, e não se registra. O interruptor vale no instalado com make install."
    case .requiresApproval:
      "O macOS está bloqueando. Permita o Timbro em Ajustes do Sistema, nos itens de início de sessão."
    case .failed(let message):
      "O macOS não deixou mudar: \(message)"
    }
  }
}
