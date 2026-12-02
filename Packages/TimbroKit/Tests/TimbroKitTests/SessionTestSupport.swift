import Foundation
import Synchronization

@testable import TimbroKit

/// Relógio que só avança quando o teste manda.
final class ManualClock: SessionClock {
  private struct Now {
    var wall: Date
    var host: TimeInterval
  }
  private let current: Mutex<Now>

  /// 2026-12-01 14:03:22 em São Paulo.
  init(wall: Date = Date(timeIntervalSince1970: 1_796_144_602), host: TimeInterval = 5_000) {
    current = Mutex(Now(wall: wall, host: host))
  }

  func advance(_ seconds: TimeInterval) {
    current.withLock {
      $0.wall.addTimeInterval(seconds)
      $0.host += seconds
    }
  }

  func now() -> Date { current.withLock { $0.wall } }
  func hostTime() -> TimeInterval { current.withLock { $0.host } }
}

/// Permissões que o teste controla.
final class FakePermissions: PermissionProvider {
  private struct State {
    var status: PermissionStatus
    var answerToRequest: Bool
    var requests = 0
  }
  private let state: Mutex<State>

  init(status: PermissionStatus, answerToRequest: Bool = true) {
    state = Mutex(State(status: status, answerToRequest: answerToRequest))
  }

  var requestCount: Int { state.withLock { $0.requests } }
  func set(_ status: PermissionStatus) { state.withLock { $0.status = status } }

  func status(for permission: Permission) -> PermissionStatus { state.withLock { $0.status } }

  func request(_ permission: Permission) async -> Bool {
    state.withLock {
      $0.requests += 1
      if $0.answerToRequest { $0.status = .granted } else { $0.status = .denied }
      return $0.answerToRequest
    }
  }
}

struct ScriptedSourceError: Error, LocalizedError {
  let message: String
  var errorDescription: String? { message }
}

/// Fonte de áudio falsa: escreve silêncio na faixa e avisa os níveis combinados.
final class ScriptedSource: AudioSource {
  private struct Counters {
    var starts = 0
    var stops = 0
    var deviceUID: String?
  }
  private let counters = Mutex(Counters())
  let seconds: Double
  let levels: [Float]
  let startError: String?

  init(seconds: Double = 2, levels: [Float] = [], startError: String? = nil) {
    self.seconds = seconds
    self.levels = levels
    self.startError = startError
  }

  var starts: Int { counters.withLock { $0.starts } }
  var stops: Int { counters.withLock { $0.stops } }

  func start(
    writer: TrackWriter, clock: any SessionClock, onLevel: @escaping @Sendable (Float) -> Void
  ) async throws {
    if let startError { throw ScriptedSourceError(message: startError) }
    counters.withLock { $0.starts += 1 }
    try writer.append(samples: [Float](repeating: 0, count: Int(16_000 * seconds)))
    for level in levels { onLevel(level) }
  }

  func stop() async { counters.withLock { $0.stops += 1 } }
}

/// Transcritor falso: devolve o que o teste combinou, na ordem, e repete o último resultado.
final class ScriptedTranscriber: Transcriber {
  enum Outcome {
    case segments([Segment])
    case failure(TranscriptionError)
  }
  private struct State {
    var outcomes: [Outcome]
    var tracks: [URL] = []
    var languages: [String] = []
  }
  private let state: Mutex<State>
  let progressSteps: [Double]

  init(_ outcomes: [Outcome], progressSteps: [Double] = [0.25, 0.5, 1]) {
    state = Mutex(State(outcomes: outcomes))
    self.progressSteps = progressSteps
  }

  convenience init(segments: [Segment]) { self.init([.segments(segments)]) }

  var receivedTracks: [URL] { state.withLock { $0.tracks } }
  var receivedLanguages: [String] { state.withLock { $0.languages } }

  func transcribe(
    track: URL, language: Locale, vocabulary: [String],
    progress: @escaping @Sendable (Double) -> Void
  ) async throws -> [Segment] {
    let outcome = state.withLock { state -> Outcome in
      state.tracks.append(track)
      state.languages.append(language.identifier(.bcp47))
      return state.outcomes.count > 1 ? state.outcomes.removeFirst() : state.outcomes[0]
    }
    for step in progressSteps { progress(step) }
    switch outcome {
    case .segments(let segments): return segments
    case .failure(let error): throw error
    }
  }
}
