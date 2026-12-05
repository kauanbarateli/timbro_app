import Foundation

/// Corta as pausas longas de uma cópia da faixa antes do motor (ticket 39), como o `Compact` do
/// VoxtMini: nunca perto da fala, com uma rampa em cada emenda e um mapa que devolve cada instante
/// ao original. Tudo em quadros de 16 kHz.
public enum SilenceCut {
  private static let rate = Int(TrackFormat.sampleRate)
  /// Fica antes do começo da primeira fala e depois do fim da última.
  static let margin = rate * 3 / 10
  /// Uma pausa maior que esta é cortada...
  static let longestPause = rate
  /// ...deixando isto de cada lado.
  static let pauseSide = rate / 5
  /// As partes removidas são múltiplas disto, o quadro de 80 ms do codificador do Parakeet, para o
  /// que vem depois cair na mesma grade de sem corte.
  static let grid = rate * 8 / 100
  /// Menos economia que isto não vale a cópia.
  static let smallestSaving = rate / 2

  public enum Plan: Equatable, Sendable {
    /// Não há fala: a faixa não tem o que ler.
    case silent
    case unchanged
    case cut(TimeMap)
  }

  /// Junta os trechos que se sobrepõem ou se tocam, em ordem.
  public static func merged(_ spans: [Range<Int>]) -> [Range<Int>] {
    var result: [Range<Int>] = []
    for span in spans.sorted(by: { $0.lowerBound < $1.lowerBound }) where !span.isEmpty {
      if let last = result.last, span.lowerBound <= last.upperBound {
        result[result.count - 1] = last.lowerBound..<max(last.upperBound, span.upperBound)
      } else {
        result.append(span)
      }
    }
    return result
  }

  /// O que fazer com uma faixa de `length` quadros que tem fala em `speech`.
  public static func plan(speech: [Range<Int>], length: Int) -> Plan {
    let spans = merged(speech.map { max(0, $0.lowerBound)..<max(0, min(length, $0.upperBound)) })
    guard let first = spans.first, let last = spans.last else { return .silent }

    var removals: [Range<Int>] = []
    /// A parte removida de `range`, na grade. O que sobra fica antes da fala seguinte.
    func remove(_ range: Range<Int>) {
      let count = range.count / grid * grid
      if count > 0 { removals.append(range.lowerBound..<(range.lowerBound + count)) }
    }
    if first.lowerBound > margin { remove(0..<(first.lowerBound - margin)) }
    for (before, after) in zip(spans, spans.dropFirst())
    where after.lowerBound - before.upperBound > longestPause {
      remove((before.upperBound + pauseSide)..<(after.lowerBound - pauseSide))
    }
    // Depois da última fala não vem nada para alinhar.
    if last.upperBound + margin < length { removals.append((last.upperBound + margin)..<length) }
    guard removals.reduce(0, { $0 + $1.count }) >= smallestSaving else { return .unchanged }

    var pieces: [TimeMap.Piece] = []
    var source = 0
    var output = 0
    for removal in removals + [length..<length] {
      if removal.lowerBound > source {
        let count = removal.lowerBound - source
        pieces.append(TimeMap.Piece(output: output, source: source, length: count))
        output += count
      }
      source = removal.upperBound
    }
    return .cut(TimeMap(pieces: pieces, sourceLength: length))
  }
}

/// Os pedaços da faixa que ficaram na cópia cortada, em ordem.
public struct TimeMap: Equatable, Sendable, Codable {
  public struct Piece: Equatable, Sendable, Codable {
    /// Onde o pedaço começa na cópia.
    public var output: Int
    /// Onde ele começa na faixa original.
    public var source: Int
    public var length: Int
  }

  public var pieces: [Piece]
  public var sourceLength: Int

  public var outputLength: Int { pieces.reduce(0) { $0 + $1.length } }
  /// Quanto da faixa não vai ao motor.
  public var removedSeconds: TimeInterval {
    Double(sourceLength - outputLength) / TrackFormat.sampleRate
  }

  /// Folga para o arredondamento de um instante em quadros.
  private static let slack = 0.001

  /// O instante original de um começo (de fala ou de palavra) dado na cópia: na emenda, é do
  /// pedaço seguinte.
  public func sourceStart(_ time: TimeInterval) -> TimeInterval {
    let frame = max(0, time * TrackFormat.sampleRate)
    return restore(frame, in: pieces.last { Double($0.output) <= frame + Self.slack })
  }

  /// O instante original de um fim: na emenda, é do pedaço anterior.
  public func sourceEnd(_ time: TimeInterval) -> TimeInterval {
    let frame = max(0, time * TrackFormat.sampleRate)
    return restore(
      frame, in: pieces.first { Double($0.output + $0.length) >= frame - Self.slack } ?? pieces.last
    )
  }

  /// Depois do fim da cópia (arredondamento do motor), o último pedaço continua.
  private func restore(_ frame: Double, in piece: Piece?) -> TimeInterval {
    guard let piece else { return frame / TrackFormat.sampleRate }
    return (Double(piece.source) + (frame - Double(piece.output))) / TrackFormat.sampleRate
  }

  /// As falas e palavras que o motor leu na cópia, nos instantes da faixa original. Sem a pausa,
  /// o motor junta numa fala o que veio antes e depois dela: com tempo por palavra, ela se divide
  /// outra vez ali, para não cobrir o que o outro disse no meio.
  public func restore(_ segments: [Segment]) -> [Segment] {
    segments.flatMap { segment -> [Segment] in
      guard !segment.words.isEmpty else {
        var restored = segment
        (restored.start, restored.end) = restore(start: segment.start, end: segment.end)
        return [restored]
      }
      var parts: [[Segment.Word]] = []
      var current: Int?
      for word in segment.words {
        let place = home(word.start, word.end)
        var restored = Segment.Word(start: place.start, end: place.end, text: word.text)
        let spoken = word.text.contains { $0.isLetter || $0.isNumber }
        if let previous = parts.last?.last, place.piece == current || !spoken {
          // Uma pontuação solta fica com a palavra anterior, sem esticar a fala até depois do corte.
          if place.piece != current {
            (restored.start, restored.end) = (previous.end, previous.end)
          }
          parts[parts.count - 1].append(restored)
        } else {
          parts.append([restored])
          current = place.piece
        }
      }
      return parts.compactMap { words in
        guard let first = words.first, let last = words.last else { return nil }
        // A fala que não se divide fica com o texto como o motor o escreveu.
        let text =
          parts.count == 1
          ? segment.text
          : words.map(\.text).joined().trimmingCharacters(in: .whitespacesAndNewlines)
        return Segment(
          start: first.start, end: max(first.start, last.end), text: text, words: words)
      }
    }
  }

  /// Um trecho que pode atravessar uma parte cortada (uma fala, uma vez de falante): cada ponta
  /// segue a regra das palavras nos seus primeiros ou últimos 400 ms.
  public func restore(start: TimeInterval, end: TimeInterval) -> (
    start: TimeInterval, end: TimeInterval
  ) {
    let head = home(start, min(end, start + Self.edge))
    let tail = home(max(start, end - Self.edge), end)
    return (head.start, max(head.start, tail.end))
  }

  /// Quanto de cada ponta de um trecho longo decide o pedaço dela.
  private static let edge = 0.4

  /// Um trecho curto lido na cópia (uma palavra), no pedaço em que passa mais tempo, sem atravessar a
  /// parte cortada: os motores costumam puxar o começo para dentro da pausa, ou esticar o fim.
  private func home(_ start: TimeInterval, _ end: TimeInterval) -> (
    start: TimeInterval, end: TimeInterval, piece: Int
  ) {
    let from = max(0, start * TrackFormat.sampleRate)
    let to = max(from, end * TrackFormat.sampleRate)
    var chosen = 0
    var longest = -Double.infinity
    for (index, piece) in pieces.enumerated() {
      let limit = index == pieces.count - 1 ? Double.infinity : Double(piece.output + piece.length)
      let overlap = min(to, limit) - max(from, Double(piece.output))
      if overlap >= longest { (chosen, longest) = (index, overlap) }
    }
    guard pieces.indices.contains(chosen) else { return (start, end, 0) }
    let piece = pieces[chosen]
    let begin = max(from, Double(piece.output))
    var finish = max(to, begin)
    if chosen < pieces.count - 1 { finish = min(finish, Double(piece.output + piece.length)) }
    return (restore(begin, in: piece), restore(finish, in: piece), chosen)
  }
}

/// Escreve a cópia cortada a partir da faixa lida em blocos, em ordem, com rampas de 4 ms nas
/// emendas (não nas pontas da própria faixa).
public struct CutRenderer: Sendable {
  static let ramp = Int(TrackFormat.sampleRate * 4 / 1_000)
  private let map: TimeMap

  public init(map: TimeMap) {
    self.map = map
  }

  /// A parte da cópia que sai de `block`, que começa no quadro `offset` da faixa original.
  public mutating func render(_ block: [Float], at offset: Int) -> [Float] {
    let end = offset + block.count
    var output: [Float] = []
    for piece in map.pieces {
      let from = max(offset, piece.source)
      let to = min(end, piece.source + piece.length)
      guard from < to else { continue }
      let ramp = min(Self.ramp, piece.length / 2)
      let fadesIn = piece.source > 0
      let fadesOut = piece.source + piece.length < map.sourceLength
      for frame in from..<to {
        var sample = block[frame - offset]
        let position = frame - piece.source
        if fadesIn, position < ramp { sample *= Float(position) / Float(ramp) }
        if fadesOut, piece.length - 1 - position < ramp {
          sample *= Float(piece.length - 1 - position) / Float(ramp)
        }
        output.append(sample)
      }
    }
    return output
  }
}
