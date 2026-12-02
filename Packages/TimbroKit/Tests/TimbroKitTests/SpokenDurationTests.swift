import Foundation
import Testing

@testable import TimbroKit

@Suite("Duração falada para o VoiceOver")
struct SpokenDurationTests {
  @Test(
    "o contador do painel diz horas, minutos e segundos, sem zeros à toa",
    arguments: [
      (0.0, "0 segundos"), (1, "1 segundo"), (59, "59 segundos"), (60, "1 minuto"),
      (61, "1 minuto e 1 segundo"), (768, "12 minutos e 48 segundos"), (3600, "1 hora"),
      (3661, "1 hora, 1 minuto e 1 segundo"), (7380, "2 horas e 3 minutos"),
    ])
  func precise(seconds: TimeInterval, expected: String) {
    #expect(SpokenDuration.precise(seconds) == expected)
  }

  @Test(
    "o ícone arredonda para baixo, em minutos: 'gravando, 12 minutos'",
    arguments: [
      (0.0, "menos de 1 minuto"), (59.9, "menos de 1 minuto"), (60, "1 minuto"),
      (768, "12 minutos"), (3599, "59 minutos"), (3600, "1 hora"), (3900, "1 hora e 5 minutos"),
      (7200, "2 horas"), (7260, "2 horas e 1 minuto"),
    ])
  func approximate(seconds: TimeInterval, expected: String) {
    #expect(SpokenDuration.approximate(seconds) == expected)
  }

  @Test("tempo negativo, infinito ou NaN vira zero, em vez de quebrar a fala")
  func invalidInputsReadAsZero() {
    for seconds in [-5, .infinity, .nan] as [TimeInterval] {
      #expect(SpokenDuration.precise(seconds) == "0 segundos")
      #expect(SpokenDuration.approximate(seconds) == "menos de 1 minuto")
    }
  }
}
