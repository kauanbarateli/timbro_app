import Foundation
import Testing

@testable import TimbroKit

/// O que a conferência tolera e o que ela continua recusando (ticket 26). Com duas falas por parte,
/// a reunião curta vai em três partes: 1 e 2, 3 e 4, e 5.
@Suite("Conferência da organização: o inofensivo passa, o que perde fala não")
struct OrganizationToleranceTests {
  private static let gapNote = "(lacuna de 00:12:03 a 00:12:41: áudio da reunião indisponível)"

  /// Organiza a reunião curta em partes, com a resposta da parte `number` trocada por `reply`.
  private static func organize(part number: Int, replying reply: String) async throws
    -> OrganizedMeeting
  {
    let claude = ScriptedClaude { request, _ in
      request.input.contains("Parte \(number) de 3") ? reply : EchoClaude.answer(request)
    }
    return try await MeetingOrganizer(claude: claude, partCharacters: 110).organize(
      SyntheticMeeting.document())
  }

  private static let secondPart = "[3] Amanhã.\n[4] Eu reviso."

  struct Tolerated: Sendable, CustomTestStringConvertible {
    let testDescription: String
    let reply: String

    init(_ description: String, _ reply: String) {
      testDescription = description
      self.reply = reply + "\n<<<FIM>>>"
    }
  }

  @Test(
    "numa parte, o inofensivo passa e nada vai grudado na fala",
    arguments: [
      Tolerated(
        "título com complemento", "## Transcrição (parte 2 de 3)\n### Assunto 1\n\(secondPart)"),
      Tolerated("título com travessão", "## Transcrição — parte 2\n### Assunto 1\n\(secondPart)"),
      Tolerated("sem o título, começando num assunto", "### Assunto 1\n\(secondPart)"),
      Tolerated("sem o título, começando numa fala", secondPart),
      Tolerated(
        "sem o título, dentro de cerca de código", "```markdown\n### Assunto 1\n\(secondPart)"),
      Tolerated("fala antes do primeiro assunto", "## Transcrição\n\(secondPart)"),
      Tolerated(
        "réguas", "## Transcrição\n---\n### Assunto 1\n[3] Amanhã.\n***\n[4] Eu reviso.\n* * *"),
      Tolerated(
        "nota de lacuna repetida",
        "## Transcrição\n### Assunto 1\n[3] Amanhã.\n"
          + "\(gapNote)\n[4] Eu reviso.\n\(gapNote)"),
      Tolerated(
        "nota de fim de gravação repetida",
        "## Transcrição\n### Assunto 1\n\(secondPart)\n"
          + "(gravação encerrada em 00:42:10: pouco espaço livre no disco)"),
      Tolerated(
        "título repetido no meio",
        "## Transcrição\n### Assunto 1\n[3] Amanhã.\n## Transcrição (continuação)\n[4] Eu reviso."),
      Tolerated(
        "notas entre parênteses e em itálico",
        "## Transcrição\n(continua)\n### Assunto 1\n[3] Amanhã.\n_Parte 2 de 3_\n[4] Eu reviso.\n"
          + "*(continua)*\n_(continua)_\n> (continua)\n(fim da parte (2 de 3))"),
    ])
  func toleratesInPart(_ tolerated: Tolerated) async throws {
    let organized = try await Self.organize(part: 2, replying: tolerated.reply)

    #expect(organized.topics.map(\.title) == ["Assunto 1"])
    #expect(
      organized.topics[0].passages.map(\.text) == [
        "vamos revisar o protótipo.", "envio a primeira versão.", "Amanhã.", "Eu reviso.",
        "voltou o áudio.",
      ])
  }

  @Test(
    "numa parte, o que perderia fala ou o formato continua recusado",
    arguments: [
      Refused(
        "falta uma fala", "## Transcrição\n### A\n[3] Amanhã.\n<<<FIM>>>", .missingUtterances),
      Refused(
        "fala repetida", "## Transcrição\n### A\n[3] Amanhã.\n[3] Amanhã.\n<<<FIM>>>",
        .missingUtterances),
      Refused(
        "falas fora de ordem", "## Transcrição\n### A\n[4] Eu reviso.\n[3] Amanhã.\n<<<FIM>>>",
        .missingUtterances),
      Refused(
        "falas de pessoas diferentes juntas",
        "## Transcrição\n### A\n[3-4] Amanhã eu reviso.\n<<<FIM>>>", .mixedSpeakers),
      Refused("sem a marca do fim", "## Transcrição\n### A\n[3] Amanhã.\n[4] Eu.", .truncated),
      Refused("vazia", "\n```\n", .empty),
      Refused(
        "comentário no lugar do título", "Segue a parte:\n### A\n[3] Amanhã.\n[4] Eu.\n<<<FIM>>>",
        .missingSections),
      Refused("só a marca do fim", "<<<FIM>>>", .missingSections),
      Refused(
        "título parecido", "## Transcrições\n### A\n[3] Amanhã.\n[4] Eu.\n<<<FIM>>>",
        .missingSections),
      Refused(
        "outro título no meio", "## Transcrição\n### A\n[3] Amanhã.\n## Notas\n[4] Eu.\n<<<FIM>>>",
        .malformed),
    ])
  func stillRefusesInPart(_ refused: Refused) async {
    await #expect(throws: OrganizationFailure.rejected(refused.rejection)) {
      try await Self.organize(part: 2, replying: refused.reply)
    }
  }

  @Test("na primeira parte não há assunto em andamento: fala antes do ### é recusada")
  func refusesLooseSpeechInFirstPart() async {
    await #expect(throws: OrganizationFailure.rejected(.malformed)) {
      try await Self.organize(
        part: 1, replying: "## Transcrição\n[1] Vamos revisar.\n[2] Envio.\n<<<FIM>>>")
    }
  }

  @Test("a fala antes do primeiro assunto fica no assunto em andamento, e o seguinte abre outro")
  func looseSpeechContinuesTheTopic() async throws {
    let organized = try await Self.organize(
      part: 2, replying: "## Transcrição\n[3] Amanhã.\n### Entrega\n[4] Eu reviso.\n<<<FIM>>>")

    // A parte 3 ecoa o seu próprio assunto, "Assunto 1".
    #expect(organized.topics.map(\.title) == ["Assunto 1", "Entrega", "Assunto 1"])
    #expect(
      organized.topics[0].passages.map(\.text) == [
        "vamos revisar o protótipo.", "envio a primeira versão.", "Amanhã.",
      ])
  }

  @Test(
    "o número em lista, em negrito ou com intervalo de travessão passa",
    arguments: [
      "- [4] Eu reviso assim que receber.", "* [4] Eu reviso assim que receber.",
      "**[4]** Eu reviso assim que receber.", "- **[4]** Eu reviso assim que receber.",
    ])
  func toleratesNumberStyles(_ line: String) async throws {
    let reply = SyntheticMeeting.reply
      .replacingOccurrences(of: "[4] Eu reviso assim que receber.", with: line)
      .replacingOccurrences(of: "[2-3]", with: "[2—3]")

    let organized = try await MeetingOrganizer(claude: ScriptedClaude(replying: reply)).organize(
      SyntheticMeeting.document())

    #expect(
      organized.topics.flatMap(\.passages).map(\.text) == [
        "Vamos revisar o protótipo.", "Envio a primeira versão amanhã.",
        "Eu reviso assim que receber.", "Voltou o áudio.",
      ])
    #expect(organized.topics[0].passages[1].utteranceIDs.count == 2)
  }

  @Test("régua e nota depois de uma fala não vão grudadas no texto dela")
  func notesAreNotGluedToSpeech() async throws {
    let reply = SyntheticMeeting.reply.replacingOccurrences(
      of: "[4] Eu reviso assim que receber.",
      with: "[4] Eu reviso assim que receber.\n(continua)\n---\n\(Self.gapNote)\n***")

    let organized = try await MeetingOrganizer(claude: ScriptedClaude(replying: reply)).organize(
      SyntheticMeeting.document())

    #expect(
      organized.topics.flatMap(\.passages).map(\.text)[2] == "Eu reviso assim que receber.")
  }

  @Test("uma continuação que só tem parênteses no meio continua sendo parte da fala")
  func partialParenthesesAreSpeech() async throws {
    let reply = SyntheticMeeting.reply.replacingOccurrences(
      of: "[4] Eu reviso assim que receber.", with: "[4] Eu reviso\n(a) assim que (b)")

    let organized = try await MeetingOrganizer(claude: ScriptedClaude(replying: reply)).organize(
      SyntheticMeeting.document())

    #expect(organized.topics.flatMap(\.passages).map(\.text)[2] == "Eu reviso (a) assim que (b)")
  }
}
