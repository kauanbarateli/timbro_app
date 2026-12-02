import SwiftUI

/// Configurações › Aparência. Nesta versão o Timbro tem uma só aparência, a escura do painel, e a
/// aba existe para as quatro das pranchas ficarem no lugar. As opções de movimento e de tema
/// entram aqui quando existirem; este arquivo é o ponto de entrada delas.
struct AppearanceTab: View {
  var body: some View {
    VStack(alignment: .leading, spacing: 22) {
      SettingsSection(
        title: "Tema",
        detail: "O Timbro usa o tema escuro do painel, com qualquer aparência do Mac."
      ) {
        SettingsCard {
          HStack(spacing: 12) {
            Image(systemName: "moon.fill")
              .font(.system(size: 16))
              .foregroundStyle(Palette.secondaryText)
              .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
              Text("Escuro")
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(.white)
              Text("Mais opções de aparência chegam depois.")
                .font(.system(size: 11.5))
                .foregroundStyle(Palette.secondaryText)
            }
            Spacer(minLength: 8)
            SettingsPill(text: "Ativo", tint: SettingsStyle.good)
          }
        }
      }
    }
  }
}
