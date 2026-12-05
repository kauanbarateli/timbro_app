#if DEBUG
  import Foundation
  import Synchronization
  import TimbroKit

  /// O modelo falso da limpeza no Mac (ticket 42): sem o Apple Intelligence e sempre igual.
  /// `TIMBRO_FAKE_LOCAL_CLEANUP=ok|slow|unavailable|bad|fail` na abertura (sem a variável, `ok`)
  /// e `session cleanup-<modo>` em tempo real.
  ///
  /// - `ok` tira as hesitações do texto;
  /// - `slow` responde as duas primeiras falas e segura as outras até `session cleanup-ok`;
  /// - `unavailable` é o Apple Intelligence desligado;
  /// - `bad` inventa uma frase, que a conferência recusa;
  /// - `fail` falha em toda chamada.
  nonisolated final class DebugCleanup: CleanupModel {
    enum Mode: String, Sendable { case ok, slow, unavailable, bad, fail }

    struct Failure: Error {}

    /// A variável foi dada na abertura: a transcrição falsa vem com hesitações, para haver o que
    /// limpar.
    static var isRequested: Bool {
      ProcessInfo.processInfo.environment["TIMBRO_FAKE_LOCAL_CLEANUP"] != nil
    }

    static let shared = DebugCleanup(
      mode: ProcessInfo.processInfo.environment["TIMBRO_FAKE_LOCAL_CLEANUP"]
        .flatMap(Mode.init(rawValue:)) ?? .ok)

    private struct State {
      var mode: Mode
      var calls = 0
      var answered = 0
    }

    private let state: Mutex<State>

    init(mode: Mode) {
      state = Mutex(State(mode: mode))
    }

    func availability(for locale: Locale) -> CleanupAvailability {
      if state.withLock({ $0.mode }) == .unavailable { return .intelligenceOff }
      return locale.language.languageCode?.identifier == "pt" ? .available : .languageUnsupported
    }

    func clean(_ text: String) async throws -> String {
      let call = state.withLock { state in
        state.calls += 1
        return state.calls
      }
      // Um respiro, para o painel ser visto limpando.
      try await Task.sleep(for: .milliseconds(150))
      while state.withLock({ $0.mode }) == .slow && call > 2 {
        try await Task.sleep(for: .milliseconds(100))
      }
      switch state.withLock({ $0.mode }) {
      case .ok, .slow:
        state.withLock { $0.answered += 1 }
        return Self.withoutHesitations(text)
      case .bad:
        state.withLock { $0.answered += 1 }
        return "O orçamento inventado de Brasília foi aprovado pela diretoria ontem."
      case .unavailable, .fail:
        throw Failure()
      }
    }

    private static func withoutHesitations(_ text: String) -> String {
      let kept = text.split(whereSeparator: \.isWhitespace).filter { piece in
        !CleanupText.words(String(piece)).allSatisfy(CleanupText.isAlwaysDeletable)
      }
      return CleanupTidy.tidy(kept.joined(separator: " "), of: text)
    }

    /// `session cleanup-ok|slow|unavailable|bad|fail`.
    func apply(_ action: String) -> Bool {
      guard action.hasPrefix("cleanup-"),
        let mode = Mode(rawValue: String(action.dropFirst("cleanup-".count)))
      else { return false }
      state.withLock { $0.mode = mode }
      return true
    }

    /// Quantas chamadas o falso recebeu e respondeu, sem texto.
    var debugInfo: [String: Any] {
      state.withLock {
        ["mode": $0.mode.rawValue, "calls": $0.calls, "answered": $0.answered]
      }
    }
  }
#endif
