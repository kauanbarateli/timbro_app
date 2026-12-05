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
  /// Volta a segurar os pedidos que chegarem.
  func hold() { isReleased = false }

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

/// Um Claude que só responde quando o teste solta a chamada, e que conta quantas andam juntas
/// (ticket 30).
actor GatedClaude: ClaudeRunning {
  private(set) var requests: [ClaudeRequest] = []
  /// Os pedidos cancelados enquanto esperavam.
  private(set) var cancelled: [ClaudeRequest] = []
  private(set) var mostAtOnce = 0
  private var waiting: Set<Int> = []
  private var outcomes: [Int: Result<String, OrganizationFailure>] = [:]

  func reply(to request: ClaudeRequest) async throws -> String {
    let index = requests.count
    requests.append(request)
    waiting.insert(index)
    mostAtOnce = max(mostAtOnce, unanswered.count)
    defer { waiting.remove(index) }
    do {
      while outcomes[index] == nil { try await Task.sleep(for: .milliseconds(2)) }
    } catch {
      cancelled.append(request)
      throw error
    }
    return try outcomes[index]!.get()
  }

  private var unanswered: [Int] { waiting.subtracting(outcomes.keys).sorted() }

  /// Os nomes das chamadas que esperam, na ordem em que chegaram.
  var pending: [String] { unanswered.map { Self.name(requests[$0]) } }

  /// Solta as chamadas que esperam com estes nomes, ou todas: ecoando as falas, ou com a falha.
  func release(_ names: [String]? = nil, failing failure: OrganizationFailure? = nil) {
    for index in unanswered where names?.contains(Self.name(requests[index])) ?? true {
      outcomes[index] =
        failure.map { .failure($0) } ?? .success(EchoClaude.answer(requests[index]))
    }
  }

  /// Que chamada um pedido é, pelas instruções e pela nota do cabeçalho: "visão geral",
  /// "bloco 2", "junção", "parte 3" ou "reunião inteira".
  static func name(_ request: ClaudeRequest) -> String {
    func number(_ label: String) -> String {
      request.input.firstMatch(of: try! Regex("\(label) ([0-9]+) de")).map {
        String($0.output[1].substring!)
      } ?? "?"
    }
    // Pela nota de abertura de cada pedido: o que a pessoa pede a mais entra depois dela.
    let instructions = request.instructions
    if instructions.contains("no lugar das falas, os resumos parciais") { return "junção" }
    if instructions.contains("traz só um trecho de uma reunião muito longa") {
      return "bloco \(number("Bloco"))"
    }
    if instructions.contains("traz só uma parte de uma reunião longa") {
      return "parte \(number("Parte"))"
    }
    return instructions.contains("## Transcrição\nAs falas limpas")
      ? "reunião inteira" : "visão geral"
  }
}

/// Um Claude que demora um pouco a responder, para as chamadas se sobreporem, e anota quantas
/// andavam quando cada uma começou e a ordem em que começaram e terminaram.
actor BusyClaude: ClaudeRunning {
  typealias Reply = @Sendable (ClaudeRequest, Int) throws -> String
  typealias Delay = @Sendable (ClaudeRequest) -> Duration

  private(set) var requests: [ClaudeRequest] = []
  /// Quantas andavam, contando a própria, quando cada pedido de `requests` começou.
  private(set) var atStart: [Int] = []
  private(set) var mostAtOnce = 0
  /// "começa bloco 1", "termina bloco 1": a ordem de verdade.
  private(set) var timeline: [String] = []
  private var running = 0
  private let delay: Delay
  private let script: Reply
  private let usage: ClaudeUsage?

  /// Sem roteiro, ecoa as falas. `script` não tem padrão, para o fecho no fim da chamada ser ele.
  init(
    delay: @escaping Delay = { _ in .milliseconds(10) }, usage: ClaudeUsage? = nil,
    _ script: @escaping Reply
  ) {
    self.delay = delay
    self.usage = usage
    self.script = script
  }

  init() {
    self.init { request, _ in EchoClaude.answer(request) }
  }

  func reply(to request: ClaudeRequest) async throws -> String {
    requests.append(request)
    let call = requests.count
    running += 1
    mostAtOnce = max(mostAtOnce, running)
    atStart.append(running)
    let name = GatedClaude.name(request)
    timeline.append("começa \(name)")
    defer {
      running -= 1
      timeline.append("termina \(name)")
    }
    try await Task.sleep(for: delay(request))
    return try script(request, call)
  }

  func answer(to request: ClaudeRequest) async throws -> ClaudeAnswer {
    ClaudeAnswer(text: try await reply(to: request), usage: usage)
  }
}

/// Espera, em tempo real e por pouco, uma condição que depende de um actor.
func eventually(
  timeout: Duration = .seconds(3), _ condition: @Sendable () async -> Bool
) async -> Bool {
  let deadline = ContinuousClock.now + timeout
  while ContinuousClock.now < deadline {
    if await condition() { return true }
    try? await Task.sleep(for: .milliseconds(5))
  }
  return await condition()
}
