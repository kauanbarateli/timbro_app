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
  /// `TIMBRO_FAKE_CLAUDE=real` usa o Claude Code do Mac, **que gasta o plano da pessoa**: serve só
  /// para conferir de ponta a ponta com a reunião inventada do modo falso (`session meet-signals`).
  nonisolated final class DebugClaude: ClaudeRunning {
    enum Mode: String, Sendable {
      case ok, slow, limit, timeout, absent, bad, real
      case loggedOut = "logged-out"
    }

    static let shared: DebugClaude? = ProcessInfo.processInfo.environment["TIMBRO_FAKE_CLAUDE"]
      .flatMap(Mode.init(rawValue:)).map(DebugClaude.init(mode:))

    /// O que Configurações mostra no modo falso. Sem Claude falso, aparece como achado.
    @MainActor static let model = ClaudeCodeModel(check: {
      await DebugClaude.shared?.status() ?? .ready
    })

    private struct State {
      var mode: Mode
      var calls = 0
    }

    private let state: Mutex<State>
    private let real = ClaudeCLI(model: "opus")

    init(mode: Mode) { state = Mutex(State(mode: mode)) }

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
      state.withLock { ["mode": $0.mode.rawValue, "calls": $0.calls] }
    }

    func status() async -> ClaudeStatus {
      switch mode {
      case .real: await real.status()
      case .absent: .notFound
      case .loggedOut: .loggedOut
      case .ok, .slow, .limit, .timeout, .bad: .ready
      }
    }

    func reply(to request: ClaudeRequest) async throws -> String {
      state.withLock { $0.calls += 1 }
      while mode == .slow { try await Task.sleep(for: .milliseconds(100)) }
      // Um instante, como uma resposta de verdade, para o **Organizando** ser visto.
      try await Task.sleep(for: .milliseconds(600))
      switch mode {
      case .real: return try await real.reply(to: request)
      case .limit: throw OrganizationFailure.planLimit
      case .timeout: throw OrganizationFailure.timedOut
      case .loggedOut: throw OrganizationFailure.notLoggedIn
      case .absent: throw OrganizationFailure.claudeNotFound
      case .bad: return "## Resumo\nResposta cortada no meio"
      case .ok, .slow: return Self.answer(to: request)
      }
    }

    /// Devolve cada fala com maiúscula e ponto, num assunto só, no formato pedido. A API falsa
    /// (`DebugAPI`) responde o mesmo.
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
  }
#endif
