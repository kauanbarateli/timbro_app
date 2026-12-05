import Foundation

/// O que a limpeza fez de uma fala.
public struct UtteranceCleanup: Codable, Equatable, Sendable {
  /// O texto limpo; nulo quando a fala fica como foi reconhecida.
  public var text: String?
  public var chunks: Int
  /// Trechos recusados pela guarda.
  public var rejected: Int
  /// Trechos em que o modelo falhou.
  public var failed: Int

  public init(text: String? = nil, chunks: Int = 0, rejected: Int = 0, failed: Int = 0) {
    self.text = text
    self.chunks = chunks
    self.rejected = rejected
    self.failed = failed
  }

  /// O modelo não respondeu em nenhum trecho.
  public var modelFailed: Bool { failed > 0 && failed == chunks }
}

/// Limpa uma fala de cada vez: em pedaços quando é longa, e cada pedaço só é trocado quando passa
/// pela guarda.
public struct TranscriptCleaner: Sendable {
  private let model: any CleanupModel
  private let check: CleanupGuard

  public init(
    model: any CleanupModel, vocabulary: [String] = [],
    examples: [CleanupExample] = CleanupPrompt.standard.examples
  ) {
    self.model = model
    check = CleanupGuard(vocabulary: vocabulary, examples: examples)
  }

  public func clean(_ text: String) async throws -> UtteranceCleanup {
    var outcome = UtteranceCleanup()
    var pieces: [String] = []
    var changed = false
    for piece in CleanupChunker.chunks(of: text) {
      try Task.checkCancellation()
      // Uma ou duas palavras sem muleta não têm o que limpar, e um modelo tende a respondê-las.
      let tokens = CleanupText.tokens(piece)
      guard tokens.count > 2 || CleanupText.deletableFillers(in: tokens).contains(true) else {
        pieces.append(piece)
        continue
      }
      outcome.chunks += 1
      do {
        let answer = CleanupTidy.tidy(try await model.clean(piece), of: piece)
        if answer == piece {
          pieces.append(piece)
        } else if check.issues(original: piece, cleaned: answer).isEmpty {
          pieces.append(answer)
          changed = true
        } else {
          pieces.append(piece)
          outcome.rejected += 1
        }
      } catch is CancellationError {
        throw CancellationError()
      } catch {
        try Task.checkCancellation()
        pieces.append(piece)
        outcome.failed += 1
      }
    }
    if changed { outcome.text = pieces.joined(separator: " ") }
    return outcome
  }
}

/// Corta uma fala longa em pedaços que cabem com folga na janela do modelo: em fim de frase, se
/// houver; senão numa vírgula; senão entre duas palavras.
public enum CleanupChunker {
  public static let limit = 600

  public static func chunks(of text: String, limit: Int = CleanupChunker.limit) -> [String] {
    guard text.count > limit else { return [text] }
    var chunks: [String] = []
    var current: [Substring] = []
    var length = 0
    for word in text.split(whereSeparator: \.isWhitespace) {
      if length + word.count > limit, !current.isEmpty {
        let cut =
          current.lastIndex { $0.last.map { ".?!…".contains($0) } ?? false }
          ?? current.lastIndex { $0.last == "," } ?? current.count - 1
        chunks.append(current[...cut].joined(separator: " "))
        current.removeFirst(cut + 1)
        length = current.reduce(0) { $0 + $1.count + 1 }
      }
      current.append(word)
      length += word.count + 1
    }
    if !current.isEmpty { chunks.append(current.joined(separator: " ")) }
    return chunks
  }
}

/// Acertos de forma na resposta do modelo, antes da guarda: rótulos e aspas que ele repete, e a
/// pontuação que sobra quando se tira uma muleta das pontas.
public enum CleanupTidy {
  private static let labels = ["limpa:", "fala limpa:", "texto limpo:", "fala:"]

  public static func tidy(_ answer: String, of original: String) -> String {
    var text = answer.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    if let label = labels.first(where: { text.lowercased().hasPrefix($0) }),
      !original.lowercased().hasPrefix(label)
    {
      text = String(text.dropFirst(label.count)).trimmingCharacters(in: .whitespaces)
    }
    for (open, close) in [("\"", "\""), ("“", "”"), ("«", "»")]
    where text.count > 1 && text.hasPrefix(open) && text.hasSuffix(close)
      && !original.hasPrefix(open)
    {
      text = String(text.dropFirst().dropLast())
    }
    for (found, fixed) in [(" ,", ","), (" .", "."), (" ?", "?"), (",,", ","), (",.", ".")] {
      text = text.replacingOccurrences(of: found, with: fixed)
    }
    text = String(text.drop { ",.;: ".contains($0) })
    guard let first = text.first else { return "" }
    if original.first(where: \.isLetter)?.isUppercase == true, first.isLowercase {
      text = first.uppercased() + text.dropFirst()
    }
    guard let end = original.last(where: { !$0.isWhitespace }), ".?!…".contains(end) else {
      return text
    }
    if text.last == "," || text.last == ";" { text.removeLast() }
    if let last = text.last, !".?!…:".contains(last) {
      let tail = CleanupText.tokens(original).last?.word ?? ""
      text.append(end == "?" && !["né", "sabe", "tá", "certo"].contains(tail) ? "?" : ".")
    }
    return text
  }
}
