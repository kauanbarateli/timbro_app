import Foundation
import Testing

@testable import TimbroKit

private let saoPaulo = TimeZone(identifier: "America/Sao_Paulo")!
private let sessionID = UUID(uuidString: "7F9C2E1A-3B4D-4C5E-9F60-1A2B3C4D5E6F")!
/// 2026-12-01 14:03:22 em São Paulo.
private let startedAt = Date(timeIntervalSince1970: 1_796_144_602)

/// Lê um arquivo-ouro: o Markdown esperado, escrito à mão a partir da seção 11 da especificação.
func golden(_ name: String) throws -> String {
  let url = try #require(
    Bundle.module.url(forResource: name, withExtension: "md", subdirectory: "Golden"))
  return try String(contentsOf: url, encoding: .utf8)
}

private func document(
  title: String = "Reunião de 01-12-2026 14h03",
  duration: TimeInterval,
  sourceLabel: String = "Microfone",
  speakers: [Speaker] = [.you()],
  utterances: [Utterance],
  gaps: [Gap] = []
) -> SessionDocument {
  SessionDocument(
    sessionID: sessionID, title: title, startedAt: startedAt, duration: duration,
    sourceLabel: sourceLabel, speakers: speakers, utterances: utterances, gaps: gaps)
}

private func utterance(
  _ start: TimeInterval, _ text: String, by speaker: Speaker = .you(),
  flags: Set<Utterance.Flag> = []
) -> Utterance {
  Utterance(
    start: start, end: start + 3, text: text, speakerID: speaker.id, flags: flags)
}

@Suite("Markdown da sessão")
struct MarkdownRendererTests {
  @Test("uma fala do microfone vira Você, com acentos, vírgulas e pontuação intactos")
  func microphoneOnlyMatchesGolden() throws {
    let doc = document(
      duration: 65,
      utterances: [
        utterance(2.9, "Bom dia, vamos começar a reunião."),
        utterance(9, "Preciso falar sobre o orçamento de dezembro, os prazos e a ação de revisão."),
        utterance(41.7, "Pronto, é isso. Obrigado!"),
      ])

    #expect(MarkdownRenderer.render(doc, timeZone: saoPaulo) == (try golden("microfone-simples")))
  }

  @Test("o exemplo da especificação: participantes, inaudível e lacuna")
  func specificationExampleMatchesGolden() throws {
    let kauan = Speaker.you(name: "Kauan")
    let bernardo = Speaker(
      id: "voz-1", kind: .voiceGroup(1), provisionalLabel: "Participante 1",
      confirmedName: "Bernardo")
    let participant2 = Speaker(
      id: "voz-2", kind: .voiceGroup(2), provisionalLabel: "Participante 2")
    let doc = document(
      title: "Revisão de produto", duration: 2_530, sourceLabel: "Google Meet · Firefox",
      speakers: [kauan, bernardo, participant2],
      utterances: [
        utterance(133, "Vamos revisar o protótipo.", by: kauan),
        utterance(138, "Envio a primeira versão amanhã.", by: bernardo),
        utterance(144, "Eu reviso assim que receber.", by: participant2),
        utterance(340, "", by: participant2, flags: [.inaudible]),
      ],
      gaps: [Gap(start: 723, end: 761, reason: .meetingAudioUnavailable)])

    #expect(
      MarkdownRenderer.render(doc, timeZone: saoPaulo)
        == (try golden("reuniao-com-participantes")))
  }

  @Test("sem nenhuma fala, a seção explica em vez de ficar vazia")
  func emptyTranscriptMatchesGolden() throws {
    let doc = document(duration: 12, utterances: [])

    #expect(MarkdownRenderer.render(doc, timeZone: saoPaulo) == (try golden("sem-falas")))
  }

  @Test("UTF-8, quebra de linha LF, uma linha em branco entre falas e uma só quebra no fim")
  func lineBreaksAndSpacing() {
    let doc = document(
      duration: 30, utterances: [utterance(1, "um"), utterance(5, "dois")])

    let text = MarkdownRenderer.render(doc, timeZone: saoPaulo)

    #expect(!text.contains("\r"))
    #expect(text.hasSuffix("**00:00:05 · Você** dois\n"))
    #expect(!text.hasSuffix("\n\n"))
    #expect(text.contains("**00:00:01 · Você** um\n\n**00:00:05 · Você** dois\n"))
    #expect(!text.contains("\n\n\n"))
  }

  @Test("quebras de linha dentro da fala viram espaço, para a fala caber numa linha")
  func collapsesNewlinesInsideText() {
    let doc = document(duration: 30, utterances: [utterance(1, "primeira\n  segunda\r\nterceira ")])

    let text = MarkdownRenderer.render(doc, timeZone: saoPaulo)

    #expect(text.contains("**00:00:01 · Você** primeira segunda terceira\n"))
  }

  @Test("falas e lacunas saem juntas, ordenadas pelo início")
  func interleavesGapsByStart() {
    let doc = document(
      duration: 100,
      utterances: [utterance(50, "depois"), utterance(10, "antes")],
      gaps: [Gap(start: 30, end: 40, reason: .microphoneUnavailable)])

    let text = MarkdownRenderer.render(doc, timeZone: saoPaulo)

    let before = text.range(of: "antes")!.lowerBound
    let gap = text.range(of: "> Lacuna de 00:00:30 a 00:00:40: microfone indisponível.")!.lowerBound
    let after = text.range(of: "depois")!.lowerBound
    #expect(before < gap && gap < after)
  }

  @Test("falas sobrepostas ganham o marcador no fim da linha")
  func overlapMarker() {
    let doc = document(
      duration: 30, utterances: [utterance(1, "ao mesmo tempo", flags: [.overlap])])

    #expect(
      MarkdownRenderer.render(doc, timeZone: saoPaulo)
        .contains("**00:00:01 · Você** ao mesmo tempo [falas sobrepostas]\n"))
  }

  @Test("a revisão e a versão aparecem no front matter")
  func reviewedAndVersion() {
    var doc = document(duration: 30, utterances: [utterance(1, "oi")])
    doc.reviewed = true
    doc.version = 3

    let text = MarkdownRenderer.render(doc, timeZone: saoPaulo)

    #expect(text.contains("\nrevisado: true\nversao: 3\n---\n"))
  }

  @Test("a transcrição limpa no Mac usa o texto limpo e se marca no front matter")
  func cleanedText() {
    var doc = document(
      duration: 30,
      utterances: [utterance(1, "Hum, vamos começar, né."), utterance(9, "Pronto.")])
    doc.utterances[0].cleanedText = "Vamos começar."

    let text = MarkdownRenderer.render(doc, timeZone: saoPaulo)

    #expect(text.contains("\nlimpo: true\n---\n"))
    #expect(text.contains("· Você** Vamos começar.\n"))
    #expect(text.contains("· Você** Pronto.\n"))
    #expect(!text.contains("Hum"))
    #expect(
      !MarkdownRenderer.render(document(duration: 30, utterances: []), timeZone: saoPaulo)
        .contains("limpo"))
  }

  @Test("o instante sai no fuso pedido, com o deslocamento")
  func dateUsesTimeZone() {
    let doc = document(duration: 30, utterances: [])

    #expect(
      MarkdownRenderer.render(doc, timeZone: saoPaulo).contains(
        "\ndata: 2026-12-01T14:03:22-03:00\n"))
    #expect(
      MarkdownRenderer.render(doc, timeZone: .gmt).contains("\ndata: 2026-12-01T17:03:22Z\n"))
  }

  @Test("o título é a linha de cabeçalho, sem quebra de linha")
  func titleHeading() {
    let doc = document(title: "Plano\nsecreto", duration: 30, utterances: [])

    #expect(MarkdownRenderer.render(doc, timeZone: saoPaulo).contains("\n# Plano secreto\n"))
  }
}

@Suite("Valores do front matter")
struct FrontMatterScalarTests {
  @Test(
    "texto simples fica sem aspas, como no exemplo da especificação",
    arguments: [
      "Você", "Kauan", "Participante 2", "Google Meet · Firefox", "Microfone", "WhatsApp",
      "João-Paulo (Silva)",
    ])
  func plain(_ value: String) {
    #expect(FrontMatterScalar.render(value) == value)
  }

  @Test(
    "o que o YAML confundiria ganha aspas",
    arguments: [
      ("Ana: Costa", "\"Ana: Costa\""),
      ("a, b", "\"a, b\""),
      ("#tag", "\"#tag\""),
      ("[x]", "\"[x]\""),
      (" espaço", "\" espaço\""),
      ("", "\"\""),
      ("123", "\"123\""),
      ("true", "\"true\""),
      ("Null", "\"Null\""),
      ("diz \"oi\"", "\"diz \\\"oi\\\"\""),
      ("barra \\", "\"barra \\\\\""),
    ])
  func quoted(value: String, expected: String) {
    #expect(FrontMatterScalar.render(value) == expected)
  }

  @Test("quebras de linha viram espaço antes de decidir as aspas")
  func newlines() {
    #expect(FrontMatterScalar.render("duas\nlinhas") == "duas linhas")
  }
}
