import Testing

@testable import TimbroKit

/// O FluidAudio baixa o Parakeet em quatro operações, cada uma com a sua fração de 0 a 1. A barra
/// do app é uma só e nunca recua.
@Suite("Parakeet · a barra do download junta as quatro operações")
struct ParakeetInstallProgressTests {
  /// Uma operação: sobe de 0 a 1 em passos iguais.
  private func operation(steps: Int = 10) -> [Double] {
    (0...steps).map { Double($0) / Double(steps) }
  }

  @Test("com quatro operações seguidas, a barra só cresce e termina em 1")
  func monotonicAcrossOperations() {
    var progress = ParakeetInstallProgress()
    var seen: [Double] = []
    for _ in 0..<4 {
      for raw in operation() { seen.append(progress.advance(rawFraction: raw)) }
    }
    #expect(zip(seen, seen.dropFirst()).allSatisfy { $0 <= $1 })
    #expect(seen.first == 0)
    #expect(abs((seen.last ?? 0) - 1) < 1e-9)
    // O download dos arquivos (a primeira metade da primeira operação) ocupa 40% da barra, e a
    // primeira operação inteira, com a sua compilação, não passa de pouco mais da metade.
    #expect(abs(seen[5] - 0.4) < 1e-9)
    #expect(seen[10] < 0.6)
  }

  @Test("o download pesa mais do que a compilação, e cada operação nova avança a barra")
  func operationsAdvance() {
    var progress = ParakeetInstallProgress()
    for raw in operation() { _ = progress.advance(rawFraction: raw) }
    let afterFirst = progress.advance(rawFraction: 1)
    for raw in operation() { _ = progress.advance(rawFraction: raw) }
    let afterSecond = progress.advance(rawFraction: 1)
    #expect(afterSecond > afterFirst)
    #expect(afterFirst > 0.4)
  }

  @Test("valores fora de 0...1 ou inválidos não quebram a barra")
  func clamps() {
    var progress = ParakeetInstallProgress()
    #expect(progress.advance(rawFraction: -3) == 0)
    #expect(progress.advance(rawFraction: .nan) == 0)
    let high = progress.advance(rawFraction: 7)
    #expect(high >= 0 && high <= 1)
  }

  @Test("uma fração que recua um pouco não faz a barra recuar")
  func smallDipsDoNotMoveTheBar() {
    var progress = ParakeetInstallProgress()
    let high = progress.advance(rawFraction: 0.4)
    #expect(progress.advance(rawFraction: 0.35) == high)
  }
}
