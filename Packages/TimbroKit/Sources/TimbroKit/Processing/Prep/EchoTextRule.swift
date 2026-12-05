import Foundation

/// A rede de segurança contra o eco (especificação, seção 7, "Eco no microfone"; ticket 41): sem
/// fones, a voz remota volta pelo microfone e apareceria duas vezes. Saem da montagem as palavras do
/// microfone que repetem, em sequência e no mesmo instante, as da faixa da reunião.
///
/// Por palavra, e não por fala inteira: um motor junta numa fala só o eco e o que a pessoa disse, e
/// descartar a fala parecida apagaria a fala própria junto (a medida está em
/// `docs/evidencias/41/medicoes.md`). Só age em falas com o tempo de cada palavra, que os três
/// motores dão.
enum EchoTextRule {
  /// Palavras repetidas em sequência que contam como eco. Uma ou duas coincidem por acaso.
  static let minimumRun = 3
  /// Dentro de uma sequência, um dos motores pode ouvir uma palavra do eco de outro jeito.
  static let allowedMiss = 1
  /// Quanto o instante de uma palavra do eco pode diferir do da palavra remota: o alto-falante
  /// atrasa pouco, mas os motores não acertam os tempos ao décimo.
  static let tolerance: TimeInterval = 1
  /// Com esta parte de eco, e sem uma sequência própria no meio, a fala inteira sai: o que sobraria
  /// são restos do eco mal ouvido. Com `minimumRun` palavras seguidas fora do eco, elas ficam: um
  /// motor junta eco e fala própria numa fala só.
  static let wholeShare = 0.6
  /// Palavras de eco numa faixa que dizem que ela foi gravada sem fones.
  static let leakedTrackWords = 12

  /// As falas do microfone sem o que é eco. Uma fala sem o tempo das palavras, ou com menos de
  /// `minimumRun` delas, nunca muda.
  static func cleaned(
    microphone: [Segment], remote: [Segment], tolerance: TimeInterval = tolerance,
    wholeShare: Double = wholeShare, ownRun: Int = minimumRun
  ) -> [Segment] {
    let heard = tokens(of: remote)
    return microphone.flatMap { segment in
      clean(segment, against: heard, tolerance: tolerance, whole: (wholeShare, ownRun))
    }
  }

  /// Quantas palavras do microfone são eco.
  static func leakedWords(microphone: [Segment], remote: [Segment]) -> Int {
    let heard = tokens(of: remote)
    return microphone.filter { !$0.words.isEmpty }.reduce(0) {
      $0 + echoes(in: tokens(of: [$1]), against: heard, tolerance: tolerance).count
    }
  }

  /// Se o microfone repete o bastante da reunião para ter sido gravado sem fones.
  static func suggestsLeakage(microphone: [Segment], remote: [Segment]) -> Bool {
    leakedWords(microphone: microphone, remote: remote) >= leakedTrackWords
  }

  // MARK: Palavras

  /// Uma palavra normalizada, o seu instante e a posição entre as palavras da fala.
  private struct Token {
    var text: Substring
    var time: TimeInterval
    var index: Int
  }

  /// As palavras das falas, em ordem de tempo. Numa fala da reunião sem o tempo por palavra, elas
  /// se espalham por igual entre o começo e o fim. O que não tem letra nem número fica de fora.
  private static func tokens(of segments: [Segment]) -> [Token] {
    segments.flatMap { segment -> [Token] in
      if !segment.words.isEmpty {
        return segment.words.enumerated().flatMap { index, word in
          TextSimilarity.words(of: word.text).map {
            Token(text: $0, time: (word.start + word.end) / 2, index: index)
          }
        }
      }
      let words = TextSimilarity.words(of: segment.text)
      let step = (segment.end - segment.start) / Double(max(1, words.count))
      return words.enumerated().map { index, word in
        Token(text: word, time: segment.start + step * (Double(index) + 0.5), index: index)
      }
    }
    .sorted { $0.time < $1.time }
  }

  /// As posições (em `mine`) das palavras que são eco: as de cada sequência de pelo menos
  /// `minimumRun` palavras iguais às remotas, na mesma ordem e no mesmo instante, com até
  /// `allowedMiss` palavra diferente entre duas iguais, de um lado ou do outro.
  private static func echoes(
    in mine: [Token], against heard: [Token], tolerance: TimeInterval
  ) -> IndexSet {
    guard mine.count >= minimumRun, let first = mine.first, let last = mine.last else { return [] }
    let near = heard.filter {
      $0.time >= first.time - tolerance && $0.time <= last.time + tolerance
    }
    guard !near.isEmpty else { return [] }

    struct Chain {
      var matches: Int
      var start: Int
    }
    var chains = [Chain?](repeating: nil, count: mine.count * near.count)
    var result = IndexSet()
    for i in mine.indices {
      for j in near.indices
      where mine[i].text == near[j].text && abs(mine[i].time - near[j].time) <= tolerance {
        var best = Chain(matches: 1, start: i)
        for back in 1...(allowedMiss + 1) where i >= back {
          for across in 1...(allowedMiss + 1) where j >= across {
            if let before = chains[(i - back) * near.count + j - across],
              before.matches + 1 > best.matches
            {
              best = Chain(matches: before.matches + 1, start: before.start)
            }
          }
        }
        chains[i * near.count + j] = best
        if best.matches >= minimumRun { result.insert(integersIn: best.start...i) }
      }
    }
    return result
  }

  /// Quantas palavras seguidas, no máximo, ficam fora do eco.
  private static func longestRun(outside echo: IndexSet, of count: Int) -> Int {
    IndexSet(integersIn: 0..<count).subtracting(echo).rangeView.map(\.count).max() ?? 0
  }

  private static func clean(
    _ segment: Segment, against heard: [Token], tolerance: TimeInterval,
    whole: (share: Double, ownRun: Int)
  ) -> [Segment] {
    guard !segment.words.isEmpty else { return [segment] }
    let mine = tokens(of: [segment])
    let echo = echoes(in: mine, against: heard, tolerance: tolerance)
    guard !echo.isEmpty else { return [segment] }
    if Double(echo.count) >= whole.share * Double(mine.count),
      longestRun(outside: echo, of: mine.count) < whole.ownRun
    {
      return []
    }

    let removed = IndexSet(echo.map { mine[$0].index })
    var pieces: [[Segment.Word]] = [[]]
    for (index, word) in segment.words.enumerated() {
      if removed.contains(index) {
        if pieces.last?.isEmpty == false { pieces.append([]) }
      } else {
        pieces[pieces.count - 1].append(word)
      }
    }
    return pieces.compactMap { words in
      let text = words.map(\.text).joined().trimmingCharacters(in: .whitespacesAndNewlines)
      guard let first = words.first, let last = words.last,
        !TextSimilarity.words(of: text).isEmpty
      else { return nil }
      return Segment(start: first.start, end: last.end, text: text, words: words)
    }
  }
}
