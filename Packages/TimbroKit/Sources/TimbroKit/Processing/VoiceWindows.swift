import Foundation

/// A impressão de uma voz que uma janela da faixa remota achou (ticket 33).
public struct LocalVoice: Equatable, Sendable, Codable {
  /// O grupo dos turnos desta voz. Só vale dentro da janela.
  public var group: String
  /// O vetor que identifica a voz, comparável entre janelas. É o que as liga ao parar.
  public var embedding: [Float]

  public init(group: String, embedding: [Float]) {
    self.group = group
    self.embedding = embedding
  }
}

/// O que um separador achou num pedaço da faixa: os turnos, com o tempo contado do começo do pedaço,
/// e as vozes deles.
public struct WindowVoices: Equatable, Sendable, Codable {
  public var turns: [VoiceTurn]
  public var voices: [LocalVoice]

  public init(turns: [VoiceTurn] = [], voices: [LocalVoice] = []) {
    self.turns = turns
    self.voices = voices
  }
}

/// Separa as vozes de um pedaço da faixa remota, para a separação andar durante a gravação (ticket
/// 33). Como o `Diarizer`, nunca baixa o modelo.
public protocol WindowDiarizer: Sendable {
  /// `samples` é mono, Float32, 16 kHz. Um pedaço sem fala devolve tudo vazio.
  func diarize(window samples: [Float]) async throws -> WindowVoices
}

/// Uma janela da faixa já separada. Os turnos estão no tempo da faixa; os grupos, só dela.
public struct DiarizedWindow: Equatable, Sendable, Codable {
  /// O trecho da faixa que o separador ouviu, em segundos.
  public var start: TimeInterval
  public var end: TimeInterval
  public var turns: [VoiceTurn]
  public var voices: [LocalVoice]

  public init(start: TimeInterval, end: TimeInterval, turns: [VoiceTurn], voices: [LocalVoice]) {
    self.start = start
    self.end = end
    self.turns = turns
    self.voices = voices
  }

  /// A janela que começa em `start`, em quadros da faixa, com o que o separador achou nela.
  init(start: Int, count: Int, found: WindowVoices) {
    let offset = Double(start) / TrackFormat.sampleRate
    self.init(
      start: offset, end: Double(start + count) / TrackFormat.sampleRate,
      turns: found.turns.map {
        VoiceTurn(group: $0.group, start: $0.start + offset, end: $0.end + offset)
      },
      voices: found.voices)
  }
}

/// Como a faixa remota é cortada em janelas, em segundos.
public struct DiarizationWindows: Equatable, Sendable, Codable {
  public var length: TimeInterval
  /// Quanto cada janela repete da anterior. Cada metade da repetição é de um dos lados.
  public var overlap: TimeInterval
  /// A janela do fim, ao parar, ouve pelo menos isto, voltando sobre a anterior: com pouco áudio
  /// uma janela não separa bem as vozes.
  public var minimumLast: TimeInterval

  public init(
    length: TimeInterval = 180, overlap: TimeInterval = 30, minimumLast: TimeInterval = 90
  ) {
    self.length = length
    self.overlap = overlap
    self.minimumLast = minimumLast
  }

  var lengthFrames: Int { Self.frames(length) }
  var stepFrames: Int { max(1, Self.frames(length - overlap)) }
  var minimumLastFrames: Int { min(lengthFrames, Self.frames(minimumLast)) }

  static func frames(_ seconds: TimeInterval) -> Int {
    Int((seconds * TrackFormat.sampleRate).rounded())
  }
}

/// Corta em janelas uma faixa que chega aos pedaços, em ordem e sem buracos, e guarda só o áudio que
/// a próxima janela ainda pode pedir.
struct WindowSlicer {
  struct Slice {
    /// O primeiro quadro, contado do começo da faixa.
    var start: Int
    var samples: [Float]
  }

  /// Menos que isto depois da última janela não pede outra.
  private static let negligible = DiarizationWindows.frames(0.05)

  private let windows: DiarizationWindows
  private var buffer: [Float] = []
  /// O quadro da faixa em que o `buffer` começa.
  private var bufferStart = 0
  private var nextStart = 0
  /// Até onde a última janela entregue ouviu.
  private var coveredEnd = 0

  init(_ windows: DiarizationWindows) {
    self.windows = windows
  }

  /// Continua depois de janelas já separadas, numa faixa de `frames` quadros que está no disco. O
  /// áudio tem de ser entregue a partir de `expectedFrame`.
  init(_ windows: DiarizationWindows, after done: [DiarizedWindow], frames: Int) {
    self.init(windows)
    guard let last = done.last else { return }
    coveredEnd = min(frames, DiarizationWindows.frames(last.end))
    nextStart = DiarizationWindows.frames(last.start) + windows.stepFrames
    bufferStart = max(0, min(nextStart, frames - windows.minimumLastFrames))
  }

  /// O quadro da faixa que o próximo pedaço entregue tem de começar.
  var expectedFrame: Int { bufferStart + buffer.count }

  mutating func append(_ samples: [Float]) {
    buffer += samples
  }

  /// A próxima janela inteira, quando o áudio já chegou ao fim dela.
  mutating func nextWindow() -> Slice? {
    let end = nextStart + windows.lengthFrames
    guard expectedFrame >= end else { return nil }
    let slice = Slice(
      start: nextStart, samples: Array(buffer[(nextStart - bufferStart)..<(end - bufferStart)]))
    coveredEnd = end
    nextStart += windows.stepFrames
    trim()
    return slice
  }

  /// A faixa acabou: a janela do fim, ou `nil` se tudo já foi ouvido.
  mutating func lastWindow() -> Slice? {
    let total = expectedFrame
    guard total > coveredEnd + Self.negligible else { return nil }
    let wanted = coveredEnd == 0 ? 0 : min(nextStart, total - windows.minimumLastFrames)
    let start = max(bufferStart, wanted)
    let slice = Slice(start: start, samples: Array(buffer[(start - bufferStart)...]))
    coveredEnd = total
    return slice
  }

  private mutating func trim() {
    let keep = min(nextStart, expectedFrame - windows.minimumLastFrames)
    guard keep > bufferStart else { return }
    buffer.removeFirst(min(buffer.count, keep - bufferStart))
    bufferStart = keep
  }
}
