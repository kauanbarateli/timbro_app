import AVFoundation
import Foundation
import Synchronization

@testable import TimbroKit

/// Motores falsos que "transcrevem" bipes. Cada bipe vira um trecho com a frequência no texto, e o
/// mesmo detector serve ao caminho por arquivo e ao ao vivo: se o áudio que o gravador entrega ao
/// vivo for o que ele escreve no CAF, os tempos batem.
enum Beeps {
  static let threshold: Float = 0.1
  /// Calma que separa dois bipes: 50 ms.
  static let quiet = 800

  struct Burst: Equatable {
    var start: Int
    var end: Int
    var crossings: Int

    var segment: Segment {
      let from = Double(start) / 16_000
      let to = Double(end) / 16_000
      // Frequência pelos cruzamentos do zero, arredondada à centena: identifica o bipe, não importa
      // de onde a transcrição começou.
      let frequency = Int((Double(crossings) / (2 * max(to - from, 0.001)) / 100).rounded()) * 100
      let text = "bip \(frequency)"
      return Segment(
        start: from, end: to, text: text,
        words: [Segment.Word(start: from, end: to, text: text)])
    }
  }

  struct Detector {
    private(set) var position = 0
    private(set) var open: Burst?
    private var calm = 0
    private var previous: Float = 0

    /// Os bipes que terminaram dentro deste pedaço (ou depois da calma que os segue).
    mutating func feed(_ samples: [Float]) -> [Burst] {
      var done: [Burst] = []
      for sample in samples {
        if abs(sample) > Beeps.threshold {
          if open == nil { open = Burst(start: position, end: position + 1, crossings: 0) }
          open!.end = position + 1
          calm = 0
        } else if open != nil {
          calm += 1
          if calm > Beeps.quiet {
            done.append(open!)
            open = nil
          }
        }
        if open != nil, (previous < 0) != (sample < 0) { open!.crossings += 1 }
        previous = sample
        position += 1
      }
      return done
    }

    mutating func finish() -> [Burst] {
      defer { open = nil }
      return open.map { [$0] } ?? []
    }
  }

  static func segments(in url: URL) throws -> [Segment] {
    let file = try AVAudioFile(forReading: url)
    let buffer = AVAudioPCMBuffer(
      pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length))!
    try file.read(into: buffer)
    var detector = Detector()
    var bursts = detector.feed(
      Array(UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength)))
    )
    bursts += detector.finish()
    return bursts.map(\.segment)
  }
}

/// O caminho de hoje: lê a faixa inteira do disco. Lembra que arquivos recebeu e quanto cada um
/// durava na hora (o trecho que a recuperação recorta some logo depois).
final class BeepFileTranscriber: Transcriber {
  struct Request: Equatable {
    var name: String
    var duration: TimeInterval
  }

  private let log = Mutex<[Request]>([])
  /// Falha quando o nome do arquivo contém este texto.
  let failing: String?

  init(failing: String? = nil) { self.failing = failing }

  var requests: [Request] { log.withLock { $0 } }

  func transcribe(
    track: URL, language: Locale, vocabulary: [String],
    progress: @escaping @Sendable (Double) -> Void
  ) async throws -> [Segment] {
    let duration = TrackFileProbe.duration(of: track)
    log.withLock { $0.append(Request(name: track.lastPathComponent, duration: duration)) }
    if let failing, track.lastPathComponent.contains(failing) {
      throw TranscriptionError.failed("roteiro")
    }
    let segments = try Beeps.segments(in: track)
    progress(1)
    return segments
  }
}

/// O caminho ao vivo. Como o motor de verdade, só finaliza um bipe depois de ouvir um pouco mais
/// (`holdBack`), e diz até onde cobre.
final class BeepLiveTranscriber: StreamingTranscriber {
  enum Behaviour: Sendable {
    case follows
    /// Nunca lê a entrada, como um motor travado: a fila enche e descarta.
    case stalls
    /// Falha logo.
    case fails(TranscriptionError)
    /// Lê tudo, mas nunca termina depois do fim da entrada.
    case hangsAtTheEnd
  }

  private struct State {
    var starts = 0
    var consumed: [Double] = []
    var languages: [String] = []
  }

  private let state = Mutex(State())
  let behaviour: Behaviour
  let holdBack: TimeInterval

  init(_ behaviour: Behaviour = .follows, holdBack: TimeInterval = 0) {
    self.behaviour = behaviour
    self.holdBack = holdBack
  }

  var starts: Int { state.withLock { $0.starts } }
  var languages: [String] { state.withLock { $0.languages } }
  /// Segundos que cada transcrição ao vivo já ouviu.
  var consumed: [Double] { state.withLock { $0.consumed } }

  func transcribe(
    live audio: LiveAudio, language: Locale, vocabulary: [String],
    finalized: @escaping @Sendable (_ segments: [Segment], _ through: TimeInterval) async -> Void
  ) async throws {
    let index = state.withLock { state -> Int in
      state.starts += 1
      state.consumed.append(0)
      state.languages.append(language.identifier(.bcp47))
      return state.consumed.count - 1
    }
    switch behaviour {
    case .stalls:
      try await Task.sleep(for: .seconds(3_600))
      return
    case .fails(let error):
      throw error
    case .follows, .hangsAtTheEnd:
      break
    }

    var detector = Beeps.Detector()
    var waiting: [Beeps.Burst] = []
    var through = 0.0
    for await samples in audio {
      waiting += detector.feed(samples)
      let heard = Double(detector.position) / 16_000
      state.withLock { $0.consumed[index] = heard }
      var mark = max(0, heard - holdBack)
      // A marca não entra num bipe que ainda não acabou.
      if let open = detector.open { mark = min(mark, Double(open.start) / 16_000) }
      if let pending = waiting.first(where: { Double($0.end) / 16_000 > mark }) {
        mark = min(mark, Double(pending.start) / 16_000)
      }
      let ready = waiting.prefix { Double($0.end) / 16_000 <= mark }
      guard !ready.isEmpty || mark >= through + 1 else { continue }
      waiting.removeFirst(ready.count)
      through = mark
      await finalized(ready.map(\.segment), mark)
    }
    if case .hangsAtTheEnd = behaviour { try await Task.sleep(for: .seconds(3_600)) }
    waiting += detector.finish()
    await finalized(waiting.map(\.segment), Double(detector.position) / 16_000)
  }
}

/// Os limites dos testes: pontos de salvamento conferidos a cada 5 ms.
func quickLimits(
  queueBlocks: Int = 10_000, checkpointEvery: TimeInterval = 15,
  finishTimeout: Duration = .seconds(5)
) -> LiveTranscriptionLimits {
  var limits = LiveTranscriptionLimits()
  limits.queueBlocks = queueBlocks
  limits.checkpointEvery = checkpointEvery
  limits.checkpointPoll = .milliseconds(5)
  limits.finishTimeout = finishTimeout
  return limits
}

/// Os bipes de uma faixa falsa: cada um dura 400 ms, com silêncio no resto. `nil` na lista é um
/// trecho que a fonte não entrega (queda).
func beepPieces(
  _ beeps: [(at: Double, frequency: Double)], dropped: ClosedRange<Double>? = nil
) -> [ScriptedSource.Piece] {
  var pieces: [ScriptedSource.Piece] = []
  var cursor = 0.0
  func silence(to end: Double) {
    guard end > cursor else { return }
    if let dropped, cursor < dropped.upperBound, end > dropped.lowerBound {
      if dropped.lowerBound > cursor {
        pieces.append(.silence(from: cursor, to: dropped.lowerBound))
      }
      if end > dropped.upperBound { pieces.append(.silence(from: dropped.upperBound, to: end)) }
    } else {
      pieces.append(.silence(from: cursor, to: end))
    }
    cursor = end
  }
  for beep in beeps {
    silence(to: beep.at)
    pieces.append(.tone(from: beep.at, to: beep.at + 0.4, frequency: beep.frequency))
    cursor = beep.at + 0.4
  }
  silence(to: .infinity)
  return pieces
}

extension ManualClock {
  /// Anda `seconds` de um em um, como o áudio chega: aos poucos.
  func tick(_ seconds: Int) {
    for _ in 0..<seconds { advance(1) }
  }
}
