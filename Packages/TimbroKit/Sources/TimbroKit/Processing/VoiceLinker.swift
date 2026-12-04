import Accelerate
import Foundation

/// Liga as vozes das janelas e devolve os turnos da faixa inteira, como o diarizador do arquivo
/// (ticket 33). É conta pura: não toca no modelo nem no áudio.
///
/// - Cada janela fica com a sua parte da faixa: onde duas se repetem, a divisa é o meio.
/// - As vozes de janelas diferentes são a mesma pessoa quando as impressões se parecem
///   (agrupamento hierárquico pela distância entre os centros, como o do próprio separador).
/// - Uma voz que falou pouco numa janela não funda uma pessoa: entra na mais parecida.
public enum VoiceLinker {
  public struct Rules: Equatable, Sendable {
    /// Duas vozes são a mesma pessoa se a distância entre as impressões, normalizadas, fica até
    /// aqui. Vai de 0 (iguais) a 2 (opostas).
    public var threshold: Double = 0.7
    /// O mesmo, para juntar duas vozes que uma janela já separou entre si: pede muito mais
    /// semelhança.
    public var sameWindowThreshold: Double = 0.5
    /// Uma voz que fala menos que isto numa janela, em segundos, é incerta.
    public var minimumSpeech: TimeInterval = 8
    /// Uma voz incerta entra na pessoa mais parecida até esta distância; além dela, é outra pessoa.
    public var strayThreshold: Double = 1.0

    public init() {}
  }

  /// Os turnos da faixa, com os grupos numerados (`S1`, `S2`…) pela ordem da primeira fala.
  /// `windows` vem em ordem.
  public static func turns(from windows: [DiarizedWindow], rules: Rules = Rules()) -> [VoiceTurn] {
    let voices = collect(windows)
    let person = cluster(voices, rules: rules)
    var spoken: [Int: [(start: TimeInterval, end: TimeInterval)]] = [:]
    for (index, window) in windows.enumerated() {
      let from =
        index == 0 ? -TimeInterval.infinity : (window.start + windows[index - 1].end) / 2
      let to =
        index == windows.count - 1
        ? TimeInterval.infinity : (windows[index + 1].start + window.end) / 2
      for turn in window.turns {
        let start = max(turn.start, from)
        let end = min(turn.end, to)
        guard end - start > Self.sliver, let voice = voices.index[Key(index, turn.group)] else {
          continue
        }
        spoken[person[voice], default: []].append((start, end))
      }
    }
    return assemble(spoken)
  }

  /// Um resto de turno menor que isto, cortado pela divisa, não conta.
  private static let sliver: TimeInterval = 0.02
  /// Dois pedaços da mesma pessoa separados por menos que isto são um turno só.
  private static let seam: TimeInterval = 0.1

  private struct Key: Hashable {
    var window: Int
    var group: String
    init(_ window: Int, _ group: String) {
      self.window = window
      self.group = group
    }
  }

  private struct Voice {
    var window: Int
    /// Normalizada. Vazia quando o separador não deu impressão: a voz fica sozinha.
    var print: [Float]
    var speech: TimeInterval
  }

  private struct Voices {
    var all: [Voice] = []
    var index: [Key: Int] = [:]
  }

  private static func collect(_ windows: [DiarizedWindow]) -> Voices {
    var voices = Voices()
    for (index, window) in windows.enumerated() {
      var speech: [String: TimeInterval] = [:]
      var order: [String] = []
      for turn in window.turns {
        if speech[turn.group] == nil { order.append(turn.group) }
        speech[turn.group, default: 0] += max(0, turn.end - turn.start)
      }
      for group in order {
        let print = window.voices.first { $0.group == group }?.embedding ?? []
        voices.index[Key(index, group)] = voices.all.count
        voices.all.append(
          Voice(window: index, print: normalized(print), speech: speech[group] ?? 0))
      }
    }
    return voices
  }

  private struct Cluster {
    var members: [Int]
    var windows: Set<Int>
    /// A soma das impressões, pesada pela fala; a distância usa a direção dela.
    var sum: [Float]
    var center: [Float]

    init(_ index: Int, _ voice: Voice) {
      members = [index]
      windows = [voice.window]
      sum = scaled(voice.print, by: Float(max(voice.speech, 0.001)))
      center = voice.print
    }

    mutating func absorb(_ other: Cluster) {
      members += other.members
      windows.formUnion(other.windows)
      if sum.count == other.sum.count { sum = vDSP.add(sum, other.sum) }
      center = normalized(sum)
    }
  }

  /// A pessoa de cada voz.
  private static func cluster(_ voices: Voices, rules: Rules) -> [Int] {
    let all = voices.all
    let comparable = all.indices.filter { !all[$0].print.isEmpty }
    var sure = comparable.filter { all[$0].speech >= rules.minimumSpeech }
    if sure.isEmpty { sure = comparable }
    var clusters = agglomerate(sure.map { Cluster($0, all[$0]) }, rules: rules)

    // As incertas, da que mais falou para a que menos falou.
    let strays = comparable.filter { !sure.contains($0) }.sorted { all[$0].speech > all[$1].speech }
    for index in strays {
      let voice = Cluster(index, all[index])
      let nearest = clusters.indices.map { ($0, distance(clusters[$0].center, voice.center)) }
        .min { $0.1 < $1.1 }
      if let (found, apart) = nearest, apart <= rules.strayThreshold {
        clusters[found].members.append(index)
      } else {
        clusters.append(voice)
      }
    }

    var person = [Int](repeating: -1, count: all.count)
    for (number, cluster) in clusters.enumerated() {
      for member in cluster.members { person[member] = number }
    }
    var next = clusters.count
    for index in all.indices where person[index] < 0 {
      person[index] = next
      next += 1
    }
    return person
  }

  /// Junta, uma vez por vez, o par mais parecido que ainda pode ser a mesma pessoa.
  private static func agglomerate(_ start: [Cluster], rules: Rules) -> [Cluster] {
    var clusters: [Cluster?] = start
    var distances = [[Double]](
      repeating: [Double](repeating: .infinity, count: start.count), count: start.count)
    func measure(_ a: Int, _ b: Int) -> Double {
      guard let left = clusters[a], let right = clusters[b] else { return .infinity }
      let apart = distance(left.center, right.center)
      let limit =
        left.windows.isDisjoint(with: right.windows) ? rules.threshold : rules.sameWindowThreshold
      return apart <= limit ? apart : .infinity
    }
    for a in start.indices {
      for b in start.indices where b > a { distances[a][b] = measure(a, b) }
    }
    while true {
      var best: (Int, Int, Double)?
      for a in start.indices where clusters[a] != nil {
        for b in start.indices where b > a && distances[a][b] < (best?.2 ?? .infinity) {
          if clusters[b] != nil { best = (a, b, distances[a][b]) }
        }
      }
      guard let (a, b, _) = best, let other = clusters[b] else { break }
      clusters[a]?.absorb(other)
      clusters[b] = nil
      for c in start.indices where c != a {
        let (low, high) = (min(a, c), max(a, c))
        distances[low][high] = measure(low, high)
      }
    }
    return clusters.compactMap { $0 }
  }

  /// Os turnos de cada pessoa, com os pedaços encostados juntos, numerados pela primeira fala.
  private static func assemble(_ spoken: [Int: [(start: TimeInterval, end: TimeInterval)]])
    -> [VoiceTurn]
  {
    var people: [[(start: TimeInterval, end: TimeInterval)]] = spoken.values.map { pieces in
      var merged: [(start: TimeInterval, end: TimeInterval)] = []
      for piece in pieces.sorted(by: { ($0.start, $0.end) < ($1.start, $1.end) }) {
        if let last = merged.last, piece.start <= last.end + seam {
          merged[merged.count - 1].end = max(last.end, piece.end)
        } else {
          merged.append(piece)
        }
      }
      return merged
    }
    people.sort { ($0[0].start, $0[0].end) < ($1[0].start, $1[0].end) }
    return people.enumerated().flatMap { number, pieces in
      pieces.map { VoiceTurn(group: "S\(number + 1)", start: $0.start, end: $0.end) }
    }
    .sorted { ($0.start, $0.group) < ($1.start, $1.group) }
  }

  /// A distância entre duas impressões normalizadas. Impressões que não se comparam ficam no outro
  /// extremo.
  static func distance(_ a: [Float], _ b: [Float]) -> Double {
    guard !a.isEmpty, a.count == b.count else { return 2 }
    return Double(max(0, vDSP.distanceSquared(a, b))).squareRoot()
  }

  private static func normalized(_ vector: [Float]) -> [Float] {
    guard !vector.isEmpty, vector.allSatisfy(\.isFinite) else { return [] }
    let length = vDSP.sumOfSquares(vector).squareRoot()
    return length > 0 ? scaled(vector, by: 1 / length) : []
  }

  private static func scaled(_ vector: [Float], by factor: Float) -> [Float] {
    vector.isEmpty ? [] : vDSP.multiply(factor, vector)
  }
}
