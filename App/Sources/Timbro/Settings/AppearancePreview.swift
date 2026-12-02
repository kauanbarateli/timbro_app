import Observation

/// O estado da prévia na aba Aparência: se ela simula uma gravação e se está à vista. A amplitude
/// simulada mora em `source`, fora da observação, e só o glifo a lê a cada quadro.
@MainActor
@Observable
final class AppearancePreview {
  /// **Simular gravação** está ligado: a prévia mostra o ícone gravando, com áudio simulado.
  private(set) var isSimulating = false
  /// A prévia está numa janela visível, na aba Aparência. Fora de vista o relógio dela para.
  private(set) var isVisible = false
  @ObservationIgnored let source = AmplitudeSource()

  init() { source.isSimulated = true }

  func toggleSimulation() { setSimulating(!isSimulating) }

  func setSimulating(_ value: Bool) {
    guard value != isSimulating else { return }
    isSimulating = value
    // A frase simulada recomeça do início a cada vez, e o ícone volta ao repouso sem esperar.
    source.restartClock()
  }

  func setVisible(_ value: Bool) { isVisible = value }
}
