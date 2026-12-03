import Foundation

@testable import TimbroKit

/// Um Claude que responde o que o teste mandar e guarda o que recebeu.
actor ScriptedClaude: ClaudeRunning {
  typealias Reply = @Sendable (ClaudeRequest, Int) throws -> String

  private(set) var requests: [ClaudeRequest] = []
  private let script: Reply

  init(_ script: @escaping Reply) { self.script = script }

  /// A mesma resposta para toda chamada.
  init(replying text: String) {
    script = { _, _ in text }
  }

  func reply(to request: ClaudeRequest) async throws -> String {
    requests.append(request)
    return try script(request, requests.count)
  }
}

/// Um Claude que só responde quando o teste manda, ecoando as falas.
actor HeldClaude: ClaudeRunning {
  private(set) var requests: [ClaudeRequest] = []
  private var isReleased = false

  func release() { isReleased = true }

  func reply(to request: ClaudeRequest) async throws -> String {
    requests.append(request)
    // A espera termina com `CancellationError` se a organização for cancelada.
    while !isReleased { try await Task.sleep(for: .milliseconds(5)) }
    return EchoClaude.answer(request)
  }
}

/// A reunião sintética curta dos testes: quatro falas com texto, uma inaudível e uma lacuna.
enum SyntheticMeeting {
  static let saoPaulo = TimeZone(identifier: "America/Sao_Paulo")!
  /// 2026-12-01 14:03:22 em São Paulo.
  static let startedAt = Date(timeIntervalSince1970: 1_796_144_602)
  static let sessionID = UUID(uuidString: "7F9C2E1A-3B4D-4C5E-9F60-1A2B3C4D5E6F")!
  static let kauan = Speaker.you(name: "Kauan")
  static let bernardo = Speaker(
    id: "voz-1", kind: .voiceGroup(1), provisionalLabel: "Participante 1",
    confirmedName: "Bernardo")

  static func utterance(
    _ start: TimeInterval, _ text: String, by speaker: Speaker,
    flags: Set<Utterance.Flag> = []
  ) -> Utterance {
    Utterance(start: start, end: start + 3, text: text, speakerID: speaker.id, flags: flags)
  }

  static var utterances: [Utterance] {
    [
      utterance(133, "vamos revisar o protótipo", by: kauan),
      utterance(138, "envio a primeira versão", by: bernardo),
      utterance(141, "amanhã", by: bernardo),
      utterance(144, "eu reviso assim que receber", by: kauan),
      utterance(340, "", by: bernardo, flags: [.inaudible]),
      utterance(765, "voltou o áudio", by: kauan, flags: [.overlap]),
    ]
  }

  static func document(utterances: [Utterance] = utterances) -> SessionDocument {
    SessionDocument(
      sessionID: sessionID, title: "Revisão de produto", startedAt: startedAt, duration: 2_530,
      sourceLabel: "Google Meet · Firefox", speakers: [kauan, bernardo], utterances: utterances,
      gaps: [Gap(start: 723, end: 761, reason: .meetingAudioUnavailable)])
  }

  /// O que o Claude devolveria para a reunião curta, escrito à mão.
  static let reply = """
    ## Resumo
    A equipe revisou o protótipo e combinou o envio da primeira versão.

    ## Decisões
    - A primeira versão sai amanhã.

    ## Tarefas
    - [ ] **Bernardo**: enviar a primeira versão (prazo: amanhã)
    - [ ] **Kauan**: revisar a primeira versão

    ## Transcrição

    ### Protótipo
    [1] Vamos revisar o protótipo.
    [2-3] Envio a primeira versão amanhã.

    ### Próximos passos
    [4] Eu reviso assim que receber.
    [5] Voltou o áudio.
    <<<FIM>>>
    """

  /// As três primeiras seções boas com outra transcrição.
  static func reply(transcript: String) -> String {
    reply.components(separatedBy: "## Transcrição")[0]
      + "## Transcrição\n" + transcript + "\n<<<FIM>>>"
  }
}

extension SyntheticMeeting {
  /// Uma reunião inventada, com os defeitos de uma transcrição automática: sem pontuação, com
  /// muletas e palavras erradas, uma fala inaudível e uma lacuna. Tem decisões, tarefas com e sem
  /// prazo e uma pessoa sem nome.
  static var launchSchedule: SessionDocument {
    let marina = Speaker.you(name: "Marina")
    let rafael = Speaker(
      id: "voz-1", kind: .voiceGroup(1), provisionalLabel: "Participante 1",
      confirmedName: "Rafael")
    let unnamed = Speaker(id: "voz-2", kind: .voiceGroup(2), provisionalLabel: "Participante 2")
    func line(
      _ start: TimeInterval, _ speaker: Speaker, _ text: String, flags: Set<Utterance.Flag> = []
    ) -> Utterance {
      utterance(start, text, by: speaker, flags: flags)
    }
    return SessionDocument(
      sessionID: sessionID, title: "Cronograma do lançamento",
      startedAt: startedAt, duration: 100, sourceLabel: "Google Meet · Firefox",
      speakers: [marina, rafael, unnamed],
      utterances: [
        line(4, marina, "então é bom dia pessoal vamos fechar o cronograma do lançamento"),
        line(11, rafael, "é a página nova tá quase pronta falta tipo o formulário de contato"),
        line(16, rafael, "eu eu termino até sexta"),
        line(24, unnamed, "o orçamento de anúncios ficou em dois mil reais por semana né"),
        line(
          33, marina, "a gente decidiu então segurar em dois mil e não subir antes do lançamento"),
        line(41, unnamed, "fechado eu mando a planilha atualizada amanhã de manhã"),
        line(50, marina, "e a data do lançamento fica quinze de desembro certo"),
        line(55, rafael, "certo quinze de dezembro"),
        line(83, marina, "alguém precisa revisar os testos do formulário antes de publicar"),
        line(89, unnamed, "", flags: [.inaudible]),
        line(94, marina, "tá eu mesma faço isso na quinta"),
      ],
      gaps: [Gap(start: 62, end: 80, reason: .meetingAudioUnavailable)])
  }
}

/// Um Claude que devolve cada fala como veio, com ponto final, no formato pedido. Como o de
/// verdade, tem um limite de resposta: passado dele, a resposta sai cortada.
actor EchoClaude: ClaudeRunning {
  private(set) var requests: [ClaudeRequest] = []
  private(set) var longestReply = 0
  private let replyLimit: Int

  init(replyLimit: Int = 40_000) { self.replyLimit = replyLimit }

  func reply(to request: ClaudeRequest) async throws -> String {
    requests.append(request)
    let full = Self.answer(request)
    longestReply = max(longestReply, full.count)
    return String(full.prefix(replyLimit))
  }

  /// Os números das falas que um pedido levou.
  static func numbers(in input: String) -> [Int] {
    input.split(separator: "\n").compactMap { line in
      let fields = line.components(separatedBy: " | ")
      return fields.count >= 4 ? Int(fields[0]) : nil
    }
  }

  static func answer(_ request: ClaudeRequest) -> String {
    var reply = ""
    if request.instructions.contains("## Resumo") {
      reply += "## Resumo\nReunião sintética.\n\n## Decisões\nNenhuma decisão registrada.\n\n"
      reply += "## Tarefas\nNenhuma tarefa registrada.\n\n"
    }
    if request.instructions.contains("## Transcrição") {
      reply += "## Transcrição\n"
      let lines = request.input.split(separator: "\n").map { $0.components(separatedBy: " | ") }
        .filter { $0.count >= 4 && Int($0[0]) != nil }
      for (index, fields) in lines.enumerated() {
        if index == 0 || Int(fields[0])! % 100 == 1 {
          reply += "### Assunto \((Int(fields[0])! - 1) / 100 + 1)\n"
        }
        reply += "[\(fields[0])] \(fields[3...].joined(separator: " | ")).\n"
      }
    }
    return reply + "<<<FIM>>>"
  }
}

extension SyntheticMeeting {
  /// `count` falas curtas inventadas, de duas pessoas alternadas.
  static func talk(_ count: Int) -> SessionDocument {
    let utterances = (0..<count).map { index in
      utterance(
        Double(index * 7), "item \(index + 1): conferir o cronograma e o orçamento antes de sexta",
        by: index % 2 == 0 ? kauan : bernardo)
    }
    return document(utterances: utterances)
  }

  /// Uma reunião de três horas, com três vozes se revezando.
  static func threeHours() -> SessionDocument {
    let ana = Speaker(
      id: "voz-2", kind: .voiceGroup(2), provisionalLabel: "Participante 2", confirmedName: "Ana")
    let voices = [kauan, bernardo, ana]
    let utterances = stride(from: 0, to: 3 * 3600, by: 7).enumerated().map { index, second in
      utterance(
        Double(second),
        "item \(index + 1): a gente revisa o cronograma, o orçamento e o que falta entregar",
        by: voices[(index / 3) % 3])
    }
    return SessionDocument(
      sessionID: sessionID, title: "Planejamento", startedAt: startedAt, duration: 3 * 3600,
      sourceLabel: "Google Meet · Firefox", speakers: voices, utterances: utterances)
  }
}
