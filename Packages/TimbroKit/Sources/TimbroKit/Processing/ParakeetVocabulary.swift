import AVFoundation
import FluidAudio
import Foundation

/// O reforço dos **Nomes e termos preferidos** no Parakeet Ultra (ticket 31): um codificador CTC
/// separado ouve o mesmo áudio e troca, no texto, o que o Parakeet escreveu errado pelo termo da
/// lista (FluidAudio, `Documentation/ASR/CustomVocabulary.md`, "Approach 2"). Ligado porque passou
/// na prova em pt-BR: acerta bem mais termos, baixa o WER e não põe no texto termos que ninguém
/// disse, com a lista certa, com uma lista errada e com uma lista grande (`docs/evidencias/31/`).
/// Os dois ajustes abaixo são os que a prova escolheu; os padrões do FluidAudio são para inglês.
enum ParakeetVocabulary {
  /// O padrão do FluidAudio sem o "resgate acústico", que, numa lista de até 10 termos, troca
  /// palavras comuns por nomes curtos que ninguém disse.
  static let rescorerConfig = VocabularyRescorer.Config(spotterRescueEnabled: false)

  /// Quão parecida com o termo a palavra escrita precisa ser para dar lugar a ele. Com os padrões
  /// (0,50 a 0,60), numa lista de uns 80 nomes, "revisão" virava "Redis" e "daquele", "Samuel".
  static let thresholds = VocabularyBoostingSession.Thresholds(minSimilarity: 0.75)

  /// O reforço guarda uma tabela do tamanho do áudio, então lê a faixa em janelas: fecha cada uma
  /// numa pausa depois deste tempo...
  static let windowTarget: TimeInterval = 45
  /// ...e nunca deixa passar deste.
  static let windowLimit: TimeInterval = 60
  /// Quanto de silêncio entre dois tokens vale como pausa.
  static let pause: TimeInterval = 0.3
  /// Áudio a mais de cada lado de uma janela.
  static let padding: TimeInterval = 0.5

  /// Um pedaço da transcrição, cortado entre palavras, e o áudio que o cobre.
  struct Window: Equatable {
    var tokens: Range<Int>
    var start: TimeInterval
    var end: TimeInterval
  }

  static func windows(of tokens: [TokenTiming]) -> [Window] {
    guard !tokens.isEmpty else { return [] }
    var result: [Window] = []
    var first = 0
    func close(before end: Int) {
      result.append(
        Window(
          tokens: first..<end, start: max(tokens[first].startTime - padding, 0),
          end: tokens[end - 1].endTime + padding))
      first = end
    }
    for index in tokens.indices.dropFirst() where startsWord(tokens[index].token) {
      let soFar = tokens[index - 1].endTime - tokens[first].startTime
      let gap = tokens[index].startTime - tokens[index - 1].endTime
      if (soFar >= windowTarget && gap >= pause)
        || tokens[index].endTime - tokens[first].startTime > windowLimit
      {
        close(before: index)
      }
    }
    close(before: tokens.count)
    return result
  }

  /// A mesma marca de começo de palavra que o `buildWordTimings` do FluidAudio usa.
  private static func startsWord(_ token: String) -> Bool {
    token.hasPrefix("▁") || token.hasPrefix(" ")
  }

  /// A troca de um trecho de palavras por um termo da lista. `words` indexa as palavras da janela.
  struct Replacement: Equatable {
    var words: Range<Int>
    var term: String
  }

  private static let openingPunctuation: Set<Character> = ["(", "[", "{", "\"", "“", "«", "¿", "¡"]
  private static let closingPunctuation: Set<Character> = [
    ".", ",", "!", "?", ";", ":", "…", ")", "]", "}", "\"", "”", "»",
  ]

  /// Põe cada termo no lugar das palavras que ele corrige, como uma palavra só, do começo da
  /// primeira ao fim da última, com a pontuação que abria e fechava o trecho. Trocas sobrepostas ou
  /// fora da janela ficam de fora.
  static func apply(_ replacements: [Replacement], to words: [WordTiming]) -> [WordTiming] {
    var result: [WordTiming] = []
    var next = 0
    for replacement in replacements.sorted(by: { $0.words.lowerBound < $1.words.lowerBound }) {
      let range = replacement.words
      guard !range.isEmpty, range.lowerBound >= next, range.upperBound <= words.count,
        !replacement.term.isEmpty
      else { continue }
      result.append(contentsOf: words[next..<range.lowerBound])
      let first = words[range.lowerBound]
      let last = words[range.upperBound - 1]
      result.append(
        WordTiming(
          word: punctuated(replacement.term, from: first.word, to: last.word),
          startTime: first.startTime, endTime: last.endTime))
      next = range.upperBound
    }
    result.append(contentsOf: words[next...])
    return result
  }

  private static func punctuated(_ term: String, from first: String, to last: String) -> String {
    var opening = String(first.prefix(while: { openingPunctuation.contains($0) }))
    var closing = String(
      last.reversed().prefix(while: { closingPunctuation.contains($0) }).reversed())
    if term.hasPrefix(opening) { opening = "" }
    if term.hasSuffix(closing) { closing = "" }
    return opening + term + closing
  }

  /// As palavras da faixa com os termos reforçados. `progress` vai de 0 a 1.
  static func boost(
    _ tokens: [TokenTiming], track: URL, terms: [String], models: CtcModels,
    progress: @Sendable (Double) -> Void
  ) async throws -> [WordTiming] {
    let session = try await VocabularyBoostingSession(
      vocabulary: CustomVocabularyContext(terms: terms.map { CustomVocabularyTerm(text: $0) }),
      ctcModels: models, config: rescorerConfig, thresholds: thresholds)
    let file = try AVAudioFile(forReading: track)
    let converter = AudioConverter()
    let windows = windows(of: tokens)
    var words: [WordTiming] = []
    var replaced = 0
    for (index, window) in windows.enumerated() {
      try Task.checkCancellation()
      let slice = Array(tokens[window.tokens])
      var windowWords = buildWordTimings(from: slice)
      // O reforço quer os tempos no relógio do áudio que recebe.
      let local = slice.map {
        TokenTiming(
          token: $0.token, tokenId: $0.tokenId, startTime: $0.startTime - window.start,
          endTime: $0.endTime - window.start, confidence: $0.confidence)
      }
      let text = windowWords.map(\.word).joined(separator: " ")
      // Sem nenhuma palavra parecida com um termo, nem vale ouvir o áudio de novo.
      if session.hasCTCRescoringCandidates(text: text, tokenTimings: local) {
        let samples = try converter.resampleBuffer(
          try read(file, from: window.start, to: window.end))
        if let output = await session.rescore(
          text: text, tokenTimings: local, audioSamples: samples), output.wasModified
        {
          let replacements = output.replacements.compactMap { found -> Replacement? in
            guard found.shouldReplace, let range = found.wordRange, let term = found.replacementWord
            else { return nil }
            return Replacement(words: range, term: term)
          }
          replaced += replacements.count
          windowWords = apply(replacements, to: windowWords)
        }
      }
      words.append(contentsOf: windowWords)
      progress(Double(index + 1) / Double(windows.count))
    }
    // Só números: os termos são nomes de gente e de empresas.
    Log.session.notice(
      "Parakeet: \(replaced, privacy: .public) troca(s) pelos termos preferidos em \(windows.count, privacy: .public) janela(s)"
    )
    return words
  }

  /// O trecho do arquivo entre `start` e `end`, em segundos.
  private static func read(_ file: AVAudioFile, from start: TimeInterval, to end: TimeInterval)
    throws -> AVAudioPCMBuffer
  {
    let rate = file.processingFormat.sampleRate
    let first = min(max(AVAudioFramePosition(start * rate), 0), file.length)
    let last = min(max(AVAudioFramePosition((end * rate).rounded(.up)), first), file.length)
    let count = AVAudioFrameCount(last - first)
    guard count > 0,
      let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: count)
    else { throw TranscriptionError.failed("a faixa não tem o trecho pedido") }
    file.framePosition = first
    try file.read(into: buffer, frameCount: count)
    return buffer
  }
}
