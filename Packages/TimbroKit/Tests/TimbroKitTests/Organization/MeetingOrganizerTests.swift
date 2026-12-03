import Foundation
import Synchronization
import Testing

@testable import TimbroKit

@Suite("Organização da reunião")
struct MeetingOrganizerTests {
  @Test("uma reunião curta vira o Markdown organizado, com horário e nome escritos pelo app")
  func shortMeetingMatchesGolden() async throws {
    let claude = ScriptedClaude(replying: SyntheticMeeting.reply)
    var document = SyntheticMeeting.document()

    let organized = try await MeetingOrganizer(claude: claude).organize(
      document, timeZone: SyntheticMeeting.saoPaulo)
    document.version = 2

    #expect(
      OrganizedMarkdown.render(organized, of: document, timeZone: SyntheticMeeting.saoPaulo)
        == (try golden("organizada")))
    #expect(await claude.requests.count == 1)
  }

  @Test("o Claude recebe as falas numeradas, com horário e nome, e os termos da pessoa")
  func requestCarriesNumberedUtterances() async throws {
    let claude = ScriptedClaude(replying: SyntheticMeeting.reply)

    _ = try await MeetingOrganizer(claude: claude).organize(
      SyntheticMeeting.document(), vocabulary: ["Bernardo Almeida", "Timbro"],
      timeZone: SyntheticMeeting.saoPaulo)

    let request = try #require(await claude.requests.first)
    #expect(
      request.input == """
        Reunião: Revisão de produto
        Data: 01/12/2026, 14:03
        Duração: 00:42:10
        Origem: Google Meet · Firefox
        Falantes: Kauan, Bernardo
        Nomes e termos: Bernardo Almeida, Timbro

        Falas (número | horário | quem fala | texto):
        1 | 00:02:13 | Kauan | vamos revisar o protótipo
        2 | 00:02:18 | Bernardo | envio a primeira versão
        3 | 00:02:21 | Bernardo | amanhã
        4 | 00:02:24 | Kauan | eu reviso assim que receber
        (lacuna de 00:12:03 a 00:12:41: áudio da reunião indisponível)
        5 | 00:12:45 | Kauan | voltou o áudio

        """)
    // O texto da reunião só vai pela entrada padrão: as instruções são sempre as mesmas.
    #expect(!request.instructions.contains("protótipo"))
    #expect(!request.instructions.contains("Bernardo"))
    #expect(request.instructions.contains("<<<FIM>>>"))
  }

  @Test(
    "resposta que não dá para virar o arquivo sem perder nada é recusada",
    arguments: [
      Refused("vazia", "  \n\n", .empty),
      Refused(
        "cortada antes do fim", cut(after: "[2-3] Envio a primeira versão amanhã."), .truncated),
      Refused("sem a seção de tarefas", edit("## Tarefas", "## Pendências"), .missingSections),
      Refused("seções fora de ordem", edit("## Decisões", "## Extra"), .missingSections),
      Refused(
        "seção vazia", edit("- A primeira versão sai amanhã.\n", ""), .missingSections),
      Refused(
        "falta uma fala no meio", edit("[4] Eu reviso assim que receber.\n", ""), .missingUtterances
      ),
      Refused("falta a última fala", edit("[5] Voltou o áudio.\n", ""), .missingUtterances),
      Refused("fala repetida", edit("[4] Eu", "[3] Eu"), .missingUtterances),
      Refused(
        "fala inventada", edit("[5] Voltou o áudio.", "[5] Voltou o áudio.\n[6] Tchau."),
        .missingUtterances),
      Refused(
        "fala sem texto", edit("[4] Eu reviso assim que receber.", "[4]"), .missingUtterances),
      Refused(
        "junta pessoas diferentes", edit("[1] Vamos revisar o protótipo.\n[2-3]", "[1-3]"),
        .mixedSpeakers),
      Refused("fala antes do primeiro assunto", edit("### Protótipo\n", ""), .malformed),
    ])
  func refusesBadReply(_ refused: Refused) async {
    let organizer = MeetingOrganizer(claude: ScriptedClaude(replying: refused.reply))

    await #expect(throws: OrganizationFailure.rejected(refused.rejection)) {
      try await organizer.organize(SyntheticMeeting.document())
    }
  }

  @Test("falas que voltam muito menores, resumidas em vez de limpas, são recusadas")
  func refusesSummarizedTranscript() async {
    let long = String(repeating: "a gente precisa fechar o orçamento antes da sexta. ", count: 8)
    let document = SyntheticMeeting.document(
      utterances: (0..<4).map {
        SyntheticMeeting.utterance(Double($0) * 30, long, by: SyntheticMeeting.kauan)
      })
    let reply = SyntheticMeeting.reply(transcript: "### Orçamento\n[1-4] Fechar o orçamento.")

    await #expect(throws: OrganizationFailure.rejected(.shortened)) {
      try await MeetingOrganizer(claude: ScriptedClaude(replying: reply)).organize(document)
    }
  }

  @Test(
    "cerca de código, comentário antes do primeiro título e fala quebrada em duas linhas passam")
  func toleratesHarmlessVariations() async throws {
    let reply =
      "Claro! Segue:\n```markdown\n"
      + SyntheticMeeting.reply.replacingOccurrences(
        of: "[4] Eu reviso assim que receber.", with: "[ 4 ] Eu reviso\nassim que receber.")
      + "\n```\n"

    let organized = try await MeetingOrganizer(claude: ScriptedClaude(replying: reply)).organize(
      SyntheticMeeting.document())

    #expect(organized.summary.hasPrefix("A equipe revisou"))
    #expect(organized.topics.map(\.title) == ["Protótipo", "Próximos passos"])
    #expect(organized.topics[1].passages.map(\.text).first == "Eu reviso assim que receber.")
  }

  @Test("a falha de quem fala com o Claude chega como veio, sem segunda tentativa")
  func passesRunnerFailureThrough() async {
    let claude = ScriptedClaude { _, _ in throw OrganizationFailure.planLimit }

    await #expect(throws: OrganizationFailure.planLimit) {
      try await MeetingOrganizer(claude: claude).organize(SyntheticMeeting.document())
    }
    #expect(await claude.requests.count == 1)
  }

  @Test("quem organiza é escolhido uma vez por reunião: nenhuma mistura dois")
  func resolvesOncePerMeeting() async throws {
    let first = EchoClaude()
    let second = EchoClaude()
    let chosen = Mutex<[any ClaudeRunning]>([first, second])
    let organizer = MeetingOrganizer(
      resolving: { chosen.withLock { $0.removeFirst() } }, partCharacters: 110)

    _ = try await organizer.organize(SyntheticMeeting.document())

    #expect(await first.requests.count == 4)
    #expect(await second.requests.isEmpty)
  }

  @Test("se nem dá para escolher quem organiza, a falha chega como veio")
  func resolutionFailure() async {
    let organizer = MeetingOrganizer(resolving: { throw OrganizationFailure.api(.missingKey) })

    await #expect(throws: OrganizationFailure.api(.missingKey)) {
      try await organizer.organize(SyntheticMeeting.document())
    }
  }

  @Test("sem nenhuma fala com texto, não há o que organizar")
  func nothingToOrganize() {
    let silent = SyntheticMeeting.document(utterances: [
      SyntheticMeeting.utterance(1, "  ", by: SyntheticMeeting.kauan, flags: [.inaudible])
    ])

    #expect(!MeetingOrganizer.canOrganize(silent))
    #expect(MeetingOrganizer.canOrganize(SyntheticMeeting.document()))
  }

  @Test("reunião longa vai em partes, com o resumo tirado de uma passada sobre a reunião inteira")
  func longMeetingGoesInParts() async throws {
    let claude = EchoClaude()
    let document = SyntheticMeeting.document()

    // Cabem duas falas por parte.
    let organized = try await MeetingOrganizer(claude: claude, partCharacters: 110).organize(
      document)

    let requests = await claude.requests
    #expect(
      requests.map { EchoClaude.numbers(in: $0.input) } == [
        [1, 2, 3, 4, 5], [1, 2], [3, 4], [5],
      ])
    #expect(requests.map(\.effort) == [.medium, .low, .low, .low])
    #expect(requests[0].instructions.contains("## Resumo"))
    #expect(!requests[0].instructions.contains("## Transcrição"))
    #expect(requests.dropFirst().allSatisfy { !$0.instructions.contains("## Resumo") })
    #expect(requests[1].input.contains("Parte 1 de 3 de uma reunião longa."))
    #expect(
      requests[2].input.contains(
        "Parte 2 de 3 de uma reunião longa. O assunto em andamento é: Assunto 1."))
    #expect(organized.summary == "Reunião sintética.")
    // O mesmo assunto que atravessa as partes fica num bloco só.
    #expect(organized.topics.map(\.title) == ["Assunto 1"])
    #expect(
      organized.topics[0].passages.flatMap(\.utteranceIDs)
        == document.utterances.filter { !$0.text.isEmpty }.map(\.id))
  }

  @Test("as instruções das partes pedem a resposta começando no título e num assunto, sem notas")
  func partInstructionsAreFirm() async throws {
    let claude = EchoClaude()

    _ = try await MeetingOrganizer(claude: claude, partCharacters: 110).organize(
      SyntheticMeeting.document())

    let part = try #require(await claude.requests.last?.instructions)
    #expect(part.contains("A resposta começa exatamente com a linha ## Transcrição"))
    #expect(part.contains("A primeira linha depois dela é um título ###"))
    #expect(part.contains("repita o mesmo título"))
    #expect(part.contains("Não escreva notas"))
    #expect(part.contains("lacunas"))
    #expect(!part.contains("## Resumo"))
  }

  @Test("uma reunião de três horas é organizada em partes, sem estourar o limite de resposta")
  func threeHourMeetingFits() async throws {
    let claude = EchoClaude(replyLimit: 40_000)
    let document = SyntheticMeeting.threeHours()

    let organized = try await MeetingOrganizer(claude: claude).organize(document)

    let requests = await claude.requests
    #expect(requests.count >= 6)
    #expect(await claude.longestReply < 40_000)
    // Grande demais para uma visão geral só: ela vai em blocos, juntados numa chamada, e depois vêm
    // as partes. Tanto os blocos quanto as partes cobrem todas as falas, na ordem.
    let all = Array(1...document.utterances.count)
    let blocks = requests.filter {
      $0.instructions.hasPrefix(OrganizationInstructions.blockOverview)
    }
    let parts = requests.filter { $0.instructions == OrganizationInstructions.transcriptPart }
    #expect(blocks.count > 1)
    #expect(blocks.flatMap { EchoClaude.numbers(in: $0.input) } == all)
    #expect(
      requests.filter { $0.instructions == OrganizationInstructions.mergedOverview }.count == 1)
    #expect(parts.flatMap { EchoClaude.numbers(in: $0.input) } == all)
    #expect(
      organized.topics.flatMap(\.passages).flatMap(\.utteranceIDs) == document.utterances.map(\.id))
  }

  @Test("com uma parte sempre recusada, a reunião é recusada e as seguintes nem são pedidas")
  func stopsAtBadPart() async {
    let claude = ScriptedClaude { request, call in
      call == 1
        ? "## Resumo\nR\n\n## Decisões\nD\n\n## Tarefas\nT\n<<<FIM>>>"
        : "## Transcrição\n### A\n[1] cortada"
    }

    await #expect(throws: OrganizationFailure.rejected(.truncated)) {
      try await MeetingOrganizer(claude: claude, partCharacters: 110).organize(
        SyntheticMeeting.document())
    }
    #expect(await claude.requests.count == 4)
  }
}

struct Refused: Sendable, CustomTestStringConvertible {
  let testDescription: String
  let reply: String
  let rejection: OrganizationRejection

  init(_ description: String, _ reply: String, _ rejection: OrganizationRejection) {
    testDescription = description
    self.reply = reply
    self.rejection = rejection
  }
}

/// A resposta boa com um trecho trocado.
private func edit(_ old: String, _ new: String) -> String {
  precondition(SyntheticMeeting.reply.contains(old), "trecho ausente: \(old)")
  return SyntheticMeeting.reply.replacingOccurrences(of: old, with: new)
}

/// A resposta boa cortada logo depois de `text`.
private func cut(after text: String) -> String {
  let reply = SyntheticMeeting.reply
  return String(reply[..<reply.range(of: text)!.upperBound])
}
