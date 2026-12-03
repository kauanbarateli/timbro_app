#if DEBUG
  import Foundation
  import Synchronization
  import TimbroKit

  /// O Claude do modo falso (ticket 24). A organização só existe no `--fake-session` com
  /// `TIMBRO_FAKE_CLAUDE=<modo>` na abertura, para os roteiros dos outros tickets continuarem
  /// iguais. `ok` responde na hora com um texto inventado; `slow` segura a resposta até
  /// `session claude-ok`; `limit`, `timeout`, `logged-out`, `absent` e `bad` falham como o de
  /// verdade; `session claude-<modo>` troca o modo em tempo real.
  ///
  /// Do ticket 26, e com a escolha na abertura, a transcrição falsa passa a ser uma reunião longa
  /// de `DebugLongMeeting`, que vai em partes. Em `part-once`, `part-refused` e `part-halves` a
  /// parte 2 é recusada, com uma fala a menos: uma vez, sempre, ou enquanto o pedido tiver mais de
  /// 30 falas (só passa dividida). `very-long` é uma reunião de mais de três horas, que responde
  /// bem: o resumo, as decisões e as tarefas saem em blocos.
  ///
  /// Do ticket 30, para medir o tempo, e também na abertura: `TIMBRO_FAKE_CLAUDE_DELAY_MS` troca a
  /// demora de cada resposta (600 ms) por outra, a mesma para toda chamada (`5000`) ou por chamada
  /// (`visão geral:4700,parte 1:6500,2000`; o número solto vale para as outras), e
  /// `TIMBRO_FAKE_SPEECHES` fixa quantas falas tem a reunião longa. Cada resposta informa um consumo
  /// estimado pelo tamanho, do modelo `claude-falso`.
  ///
  /// Do ticket 29, quando as instruções pedem seções extras, a resposta traz cada uma, com um item
  /// inventado.
  ///
  /// `TIMBRO_FAKE_CLAUDE=real` usa o Claude Code do Mac, **que gasta o plano da pessoa**: serve só
  /// para conferir de ponta a ponta com a reunião inventada do modo falso (`session meet-signals`).
  nonisolated final class DebugClaude: ClaudeRunning {
    enum Mode: String, Sendable {
      case ok, slow, limit, timeout, absent, bad, real
      case loggedOut = "logged-out"
      case partOnce = "part-once"
      case partRefused = "part-refused"
      case partHalves = "part-halves"
      case veryLong = "very-long"

      /// Quantas falas tem a reunião inventada que o modo pede, ou `nil` na reunião curta.
      var longMeetingCount: Int? {
        switch self {
        case .partOnce, .partRefused, .partHalves: DebugLongMeeting.count
        case .veryLong: DebugLongMeeting.veryLongCount
        default: nil
        }
      }
    }

    static let shared: DebugClaude? = ProcessInfo.processInfo.environment["TIMBRO_FAKE_CLAUDE"]
      .flatMap(Mode.init(rawValue:)).map(DebugClaude.init(mode:))

    /// O que Configurações mostra no modo falso. Sem Claude falso, aparece como achado.
    @MainActor static let model = ClaudeCodeModel(check: {
      await DebugClaude.shared?.status() ?? .ready
    })

    /// Quanto cada resposta demora.
    private struct Delay {
      var other = 600
      var calls: [(name: String, milliseconds: Int)] = []

      init(_ text: String?) {
        for item in (text ?? "").split(separator: ",") {
          let fields = item.split(separator: ":").map { $0.trimmingCharacters(in: .whitespaces) }
          guard let milliseconds = fields.last.flatMap({ Int($0) }) else { continue }
          if fields.count == 1 {
            other = milliseconds
          } else {
            calls.append((fields[0], milliseconds))
          }
        }
      }

      func duration(of call: String) -> Duration {
        let own = calls.first { call == $0.name || call.hasPrefix("\($0.name) de ") }
        return .milliseconds(own?.milliseconds ?? other)
      }
    }

    private struct State {
      var mode: Mode
      var calls = 0
      var refusedPart = false
      /// Cada chamada: qual, o esforço, se é repetição e como foi respondida. Sem texto.
      var requests: [[String: any Sendable]] = []
    }

    private let state: Mutex<State>
    private let real = ClaudeCLI(model: "opus")
    private let delay = Delay(ProcessInfo.processInfo.environment["TIMBRO_FAKE_CLAUDE_DELAY_MS"])
    /// Quantas falas tem a transcrição falsa, quando é uma reunião longa: vale o modo pedido na
    /// abertura.
    let longMeetingCount: Int?

    init(mode: Mode) {
      state = Mutex(State(mode: mode))
      longMeetingCount =
        ProcessInfo.processInfo.environment["TIMBRO_FAKE_SPEECHES"].flatMap { Int($0) }
        ?? mode.longMeetingCount
    }

    private var mode: Mode { state.withLock { $0.mode } }

    /// `session claude-<modo>`. Devolve `false` se a ação não é do Claude falso.
    func apply(_ action: String) -> Bool {
      guard action.hasPrefix("claude-"),
        let mode = Mode(rawValue: String(action.dropFirst("claude-".count))), mode != .real
      else { return false }
      state.withLock { $0.mode = mode }
      Task { @MainActor in await Self.model.refresh() }
      return true
    }

    var debugInfo: [String: Any] {
      state.withLock { ["mode": $0.mode.rawValue, "calls": $0.calls, "requests": $0.requests] }
    }

    func status() async -> ClaudeStatus {
      switch mode {
      case .real: await real.status()
      case .absent: .notFound
      case .loggedOut: .loggedOut
      case .ok, .slow, .limit, .timeout, .bad, .partOnce, .partRefused, .partHalves, .veryLong:
        .ready
      }
    }

    func reply(to request: ClaudeRequest) async throws -> String {
      try await answer(to: request).text
    }

    func answer(to request: ClaudeRequest) async throws -> ClaudeAnswer {
      let refuses = state.withLock { state -> Bool in
        state.calls += 1
        let speeches = Self.speechCount(request)
        let refuses =
          Self.isSecondPart(request)
          && (state.mode == .partRefused || (state.mode == .partOnce && !state.refusedPart)
            || (state.mode == .partHalves && speeches > 30))
        if refuses { state.refusedPart = true }
        state.requests.append([
          "call": Self.name(of: request), "effort": request.effort.rawValue, "speeches": speeches,
          "retry": request.instructions.contains("resposta anterior a este pedido foi recusada"),
          "answer": refuses ? "refused" : "asked", "model": request.model ?? "",
        ])
        return refuses
      }
      while mode == .slow { try await Task.sleep(for: .milliseconds(100)) }
      // Um instante, como uma resposta de verdade, para o **Organizando** ser visto.
      try await Task.sleep(for: delay.duration(of: Self.name(of: request)))
      if mode == .real { return try await real.answer(to: request) }
      let text = try fakeReply(to: request, refused: refuses)
      return ClaudeAnswer(
        text: text,
        usage: ClaudeUsage(
          models: ["claude-falso"], inputTokens: request.input.count / 4, cacheCreationTokens: 0,
          cacheReadTokens: 0, outputTokens: text.count / 4, apiEquivalentUSD: nil,
          durationSeconds: 0))
    }

    private func fakeReply(to request: ClaudeRequest, refused: Bool) throws -> String {
      switch mode {
      case .limit: throw OrganizationFailure.planLimit
      case .timeout: throw OrganizationFailure.timedOut
      case .loggedOut: throw OrganizationFailure.notLoggedIn
      case .absent: throw OrganizationFailure.claudeNotFound
      case .bad: return "## Resumo\nResposta cortada no meio"
      case .real, .ok, .slow, .veryLong: return Self.answer(to: request)
      case .partOnce, .partRefused, .partHalves:
        return refused ? Self.missingOneSpeech(Self.answer(to: request)) : Self.answer(to: request)
      }
    }

    private static func isSecondPart(_ request: ClaudeRequest) -> Bool {
      request.input.contains("Parte 2 de ")
    }

    /// Quantas falas o pedido leva.
    private static func speechCount(_ request: ClaudeRequest) -> Int {
      request.input.split(separator: "\n").count {
        let fields = $0.components(separatedBy: " | ")
        return fields.count >= 4 && Int(fields[0]) != nil
      }
    }

    /// "visão geral", "visão geral, bloco 2 de 8", "junção da visão geral", "parte 2 de 4" ou
    /// "reunião inteira".
    private static func name(of request: ClaudeRequest) -> String {
      if let part = request.input.firstMatch(of: /Parte (\d+) de (\d+)/) {
        return "parte \(part.1) de \(part.2)"
      }
      if let block = request.input.firstMatch(of: /Bloco (\d+) de (\d+)/) {
        return "visão geral, bloco \(block.1) de \(block.2)"
      }
      if request.input.contains("Resumos parciais, na ordem da reunião") {
        return "junção da visão geral"
      }
      return request.instructions.contains("## Transcrição") ? "reunião inteira" : "visão geral"
    }

    /// A resposta boa sem a segunda fala: a conferência a recusa.
    private static func missingOneSpeech(_ reply: String) -> String {
      var lines = reply.split(separator: "\n", omittingEmptySubsequences: false)
      if let second = lines.indices.filter({ lines[$0].hasPrefix("[") }).dropFirst().first {
        lines.remove(at: second)
      }
      return lines.joined(separator: "\n")
    }

    /// Devolve cada fala com maiúscula e ponto, num assunto só, no formato pedido, com as seções
    /// extras pedidas. A API falsa (`DebugAPI`) responde o mesmo.
    static func answer(to request: ClaudeRequest) -> String {
      var reply = ""
      if request.instructions.contains("## Resumo") {
        reply += """
          ## Resumo
          Resumo inventado pelo Claude falso do modo de teste.

          ## Decisões
          - Decisão de mentira para o roteiro.

          ## Tarefas
          - [ ] **Sem responsável**: tarefa de mentira para o roteiro


          """
        for title in extraSections(in: request.instructions) {
          reply += "## \(title)\n- Item de mentira da seção \(title) para o roteiro.\n\n"
        }
      }
      if request.instructions.contains("## Transcrição") {
        reply += "## Transcrição\n### Assunto do roteiro\n"
        for line in request.input.split(separator: "\n") {
          let fields = line.components(separatedBy: " | ")
          guard fields.count >= 4, Int(fields[0]) != nil else { continue }
          var text = fields[3...].joined(separator: " | ")
          text = text.prefix(1).uppercased() + text.dropFirst()
          if let last = text.last, !".!?…".contains(last) { text += "." }
          reply += "[\(fields[0])] \(text)\n"
        }
      }
      return reply + "<<<FIM>>>"
    }

    /// Os títulos das seções extras pedidas: as linhas `##` logo depois de "nesta ordem:".
    private static func extraSections(in instructions: String) -> [Substring] {
      guard let list = instructions.range(of: "nesta ordem:\n") else { return [] }
      return instructions[list.upperBound...].split(separator: "\n")
        .prefix { $0.hasPrefix("## ") }.map { $0.dropFirst(3) }
    }
  }
#endif
