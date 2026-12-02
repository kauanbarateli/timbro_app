import Foundation
import Testing

@testable import TimbroKit

@Suite("Idioma da transcrição")
struct LocaleMatchingTests {
  private let supported = ["en-US", "pt_BR", "pt-PT", "es_ES"].map(Locale.init(identifier:))

  @Test("compara por BCP 47: pt-BR casa com pt_BR, sem diferença de maiúsculas")
  func matchesByBCP47() {
    #expect(
      LocaleMatching.firstMatch(for: Locale(identifier: "pt-BR"), in: supported)?.identifier
        == "pt_BR")
    #expect(
      LocaleMatching.firstMatch(for: Locale(identifier: "PT_br"), in: supported)?.identifier
        == "pt_BR")
  }

  @Test("outra região do mesmo idioma não vale: pt-PT não serve para pt-BR")
  func regionMustMatch() {
    let onlyPortugal = [Locale(identifier: "pt-PT")]

    #expect(LocaleMatching.firstMatch(for: Locale(identifier: "pt-BR"), in: onlyPortugal) == nil)
  }

  @Test("sem nenhum idioma suportado, não há correspondência")
  func empty() {
    #expect(LocaleMatching.firstMatch(for: Locale(identifier: "pt-BR"), in: []) == nil)
  }
}

@Suite("Progresso da transcrição")
struct TranscriptionProgressTests {
  @Test(
    "fração do áudio já transcrito, entre 0 e 1",
    arguments: [
      (processed: 0.0, total: 60.0, expected: 0.0),
      (processed: 15.0, total: 60.0, expected: 0.25),
      (processed: 60.0, total: 60.0, expected: 1.0),
      // Resultados que passam do fim, por arredondamento, não estouram a barra.
      (processed: 61.0, total: 60.0, expected: 1.0),
      (processed: -2.0, total: 60.0, expected: 0.0),
      // Áudio sem duração: nada a medir.
      (processed: 5.0, total: 0.0, expected: 0.0),
    ])
  func fraction(processed: TimeInterval, total: TimeInterval, expected: Double) {
    #expect(TranscriptionProgress.fraction(processed: processed, total: total) == expected)
  }
}
