import Foundation
import Synchronization

/// A conta das chamadas de uma reunião, para o log (ticket 30): cada uma e o total, com tempo, tokens
/// e quantas andavam ao mesmo tempo. Só números, nomes de chamada e de modelo: nada do texto.
final class CallMeter: Sendable {
  /// Uma chamada que saiu.
  struct Flight: Sendable {
    let started: ContinuousClock.Instant
    /// Quantas andavam quando ela saiu, contando ela, e qual era o limite.
    let running: Int
    let limit: Int
  }

  private struct Tally: Sendable {
    var limit: Int
    var running = 0
    var peak = 0
    var calls = 0
    var retries = 0
    var spent = Duration.zero
    var inputTokens = 0
    var cacheCreationTokens = 0
    var cacheReadTokens = 0
    var outputTokens = 0
    var models: Set<String> = []
  }

  private let started = ContinuousClock.now
  private let tally: Mutex<Tally>

  init(limit: Int) {
    tally = Mutex(Tally(limit: limit))
  }

  /// O limite baixou no meio da reunião.
  func lower(to limit: Int) {
    tally.withLock { $0.limit = limit }
  }

  func begin() -> Flight {
    tally.withLock {
      $0.running += 1
      $0.peak = max($0.peak, $0.running)
      return Flight(started: ContinuousClock.now, running: $0.running, limit: $0.limit)
    }
  }

  /// `outcome` é "passou", a categoria da falha ou "cancelada".
  func end(
    _ flight: Flight, _ call: OrganizationCall, attempt: Int, outcome: String, usage: ClaudeUsage?
  ) {
    let took = ContinuousClock.now - flight.started
    tally.withLock {
      $0.running -= 1
      $0.calls += 1
      if attempt > 1 { $0.retries += 1 }
      $0.spent += took
      guard let usage else { return }
      $0.inputTokens += usage.inputTokens
      $0.cacheCreationTokens += usage.cacheCreationTokens
      $0.cacheReadTokens += usage.cacheReadTokens
      $0.outputTokens += usage.outputTokens
      $0.models.formUnion(usage.models)
    }
    let consumption =
      usage.map {
        Self.tokens(
          input: $0.inputTokens, cacheCreation: $0.cacheCreationTokens,
          cacheRead: $0.cacheReadTokens, output: $0.outputTokens, models: $0.models)
      } ?? "tokens não informados"
    let line =
      "Organização: chamada \(call.logName), tentativa \(attempt): \(outcome) em "
      + "\(Self.seconds(took)) s, \(consumption), concorrência \(flight.running) de \(flight.limit)"
    Log.session.notice("\(line, privacy: .public)")
  }

  /// A reunião inteira. O tempo total é o de relógio; a soma, o de cada chamada, uma atrás da outra.
  func logTotals(completed: Bool) {
    let total = ContinuousClock.now - started
    let tally = tally.withLock { $0 }
    let consumption = Self.tokens(
      input: tally.inputTokens, cacheCreation: tally.cacheCreationTokens,
      cacheRead: tally.cacheReadTokens, output: tally.outputTokens, models: tally.models.sorted())
    let line =
      "Organização: \(tally.calls) \(tally.calls == 1 ? "chamada" : "chamadas") "
      + "(\(tally.retries) \(tally.retries == 1 ? "repetida" : "repetidas")) em "
      + "\(Self.seconds(total)) s, soma \(Self.seconds(tally.spent)) s, \(consumption), "
      + "até \(tally.peak) ao mesmo tempo (limite \(tally.limit))"
      + (completed ? "" : ", sem terminar")
    Log.session.notice("\(line, privacy: .public)")
  }

  private static func tokens(
    input: Int, cacheCreation: Int, cacheRead: Int, output: Int, models: [String]
  ) -> String {
    "entrada \(input) (+\(cacheCreation) no cache, \(cacheRead) lidos), saída \(output) tokens, "
      + (models.isEmpty ? "modelo não informado" : models.joined(separator: ", "))
  }

  private static func seconds(_ duration: Duration) -> String {
    String(format: "%.1f", duration / .seconds(1))
  }
}
