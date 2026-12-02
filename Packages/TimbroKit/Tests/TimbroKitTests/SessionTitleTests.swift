import Foundation
import Testing

@testable import TimbroKit

@Suite("Título da sessão")
struct SessionTitleTests {
  private let saoPaulo = TimeZone(identifier: "America/Sao_Paulo")!
  /// 2026-12-01 14:03:22 em São Paulo (UTC-3).
  private let startedAt = Date(timeIntervalSince1970: 1_796_144_602)

  @Test("sem título do vínculo, o nome é Reunião de DD-MM-AAAA HHhMM no fuso local")
  func defaultTitle() {
    let title = SessionTitle.make(meetingTitle: nil, startedAt: startedAt, timeZone: saoPaulo)

    #expect(title == "Reunião de 01-12-2026 14h03")
  }

  @Test("o mesmo instante muda de hora com o fuso")
  func defaultTitleFollowsTimeZone() {
    let utc = SessionTitle.make(meetingTitle: nil, startedAt: startedAt, timeZone: .gmt)

    #expect(utc == "Reunião de 01-12-2026 17h03")
  }

  @Test("barras e dois-pontos viram hífen")
  func replacesSlashesAndColons() {
    let title = SessionTitle.make(
      meetingTitle: "Revisão: produto/Q4", startedAt: startedAt, timeZone: saoPaulo)

    #expect(title == "Revisão- produto-Q4")
  }

  @Test(
    "título vazio ou só de espaços volta ao padrão",
    arguments: ["", "   ", "\n\t "])
  func blankFallsBack(raw: String) {
    let title = SessionTitle.make(meetingTitle: raw, startedAt: startedAt, timeZone: saoPaulo)

    #expect(title == "Reunião de 01-12-2026 14h03")
  }

  @Test("espaços e quebras de linha são aparados e juntados")
  func normalizesWhitespace() {
    let title = SessionTitle.make(
      meetingTitle: "  Plano \n  de   lançamento ", startedAt: startedAt, timeZone: saoPaulo)

    #expect(title == "Plano de lançamento")
  }

  @Test("caracteres de controle somem e ponto no começo não esconde o arquivo")
  func removesControlCharactersAndLeadingDots() {
    let title = SessionTitle.make(
      meetingTitle: "\u{0}..oculto\u{7}", startedAt: startedAt, timeZone: saoPaulo)

    #expect(title == "oculto")
  }

  @Test("título muito longo é cortado sem partir um caractere")
  func truncates() {
    let long = String(repeating: "é", count: 300)

    let title = SessionTitle.make(meetingTitle: long, startedAt: startedAt, timeZone: saoPaulo)

    #expect(title.count == SessionTitle.maximumLength)
    #expect(title.allSatisfy { $0 == "é" })
  }
}
