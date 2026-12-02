import Foundation

/// A resposta do Claude, já com as bordas tiradas: o que está entre o primeiro título e a marca do
/// fim. A conferência recusa o que não dá para virar o `.md` sem perder nada (seção 11.1).
struct OrganizationResponse {
  enum Section: String, CaseIterable {
    case summary = "## Resumo"
    case decisions = "## Decisões"
    case tasks = "## Tarefas"
    case transcript = "## Transcrição"
  }

  private let sections: [Section: [Substring]]

  /// Separa a resposta nas seções pedidas, na ordem.
  init(_ reply: String, expecting expected: [Section]) throws(OrganizationFailure) {
    var lines = reply.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)[...]
    func trimEnd() {
      while let last = lines.last,
        last.trimmingCharacters(in: .whitespaces).isEmpty || last.hasPrefix("```")
      {
        lines = lines.dropLast()
      }
    }
    trimEnd()
    guard !lines.isEmpty else { throw .rejected(.empty) }
    guard
      lines.last?.trimmingCharacters(in: .whitespaces) == OrganizationInstructions.endMarker
    else { throw .rejected(.truncated) }
    lines = lines.dropLast()
    trimEnd()

    // Um comentário antes do primeiro título é descartado.
    var found: [Section: [Substring]] = [:]
    var current: Section?
    var next = expected[...]
    for line in lines {
      let heading = line.trimmingCharacters(in: .whitespaces)
      if let wanted = next.first, heading == wanted.rawValue {
        current = wanted
        found[wanted] = []
        next = next.dropFirst()
      } else if let current {
        found[current]?.append(line)
      }
    }
    guard next.isEmpty else { throw .rejected(.missingSections) }
    sections = found
  }

  /// O corpo de uma seção de texto livre, sem as linhas vazias das pontas.
  func text(_ section: Section) throws(OrganizationFailure) -> String {
    let body = (sections[section] ?? []).joined(separator: "\n")
      .trimmingCharacters(in: .whitespacesAndNewlines)
    guard !body.isEmpty else { throw .rejected(.missingSections) }
    return body
  }

  /// Os assuntos e as falas limpas. Toda linha de `expected` tem de aparecer uma vez, em ordem.
  func topics(covering expected: ArraySlice<NumberedTranscript.Line>) throws(OrganizationFailure)
    -> [OrganizedMeeting.Topic]
  {
    var drafts: [(title: String, passages: [Draft])] = []
    var next = expected.startIndex
    for raw in sections[.transcript] ?? [] {
      let line = raw.trimmingCharacters(in: .whitespaces)
      if line.isEmpty { continue }
      if line.hasPrefix("###") {
        let title = line.drop { $0 == "#" }.trimmingCharacters(in: .whitespaces)
        guard !title.isEmpty else { throw .rejected(.malformed) }
        drafts.append((title, []))
      } else if let (numbers, text) = Self.numbered(line) {
        guard !drafts.isEmpty else { throw .rejected(.malformed) }
        guard next < expected.endIndex, numbers.lowerBound == expected[next].number,
          numbers.upperBound >= numbers.lowerBound,
          numbers.upperBound <= expected[expected.endIndex - 1].number
        else { throw .rejected(.missingUtterances) }
        let count = numbers.upperBound - numbers.lowerBound + 1
        drafts[drafts.count - 1].passages.append(
          Draft(lines: expected[next..<next + count], text: text))
        next += count
      } else {
        // A continuação de uma fala que o Claude quebrou em duas linhas.
        guard let last = drafts.indices.last, !drafts[last].passages.isEmpty,
          !line.hasPrefix("#")
        else { throw .rejected(.malformed) }
        drafts[last].passages[drafts[last].passages.count - 1].text += " " + line
      }
    }
    guard next == expected.endIndex else { throw .rejected(.missingUtterances) }

    var cleanedLength = 0
    var originalLength = 0
    let topics = try drafts.filter { !$0.passages.isEmpty }.map {
      draft throws(OrganizationFailure) in
      OrganizedMeeting.Topic(
        title: draft.title,
        passages: try draft.passages.map { passage throws(OrganizationFailure) in
          let text = passage.text.trimmingCharacters(in: .whitespaces)
          guard !text.isEmpty else { throw .rejected(.missingUtterances) }
          guard Set(passage.lines.map(\.utterance.speakerID)).count == 1 else {
            throw .rejected(.mixedSpeakers)
          }
          cleanedLength += text.count
          originalLength += passage.lines.reduce(0) { $0 + $1.utterance.text.count }
          return OrganizedMeeting.Passage(
            utteranceIDs: passage.lines.map(\.utterance.id), text: text)
        })
    }
    // Limpar tira hesitação e repetição; menos que isto é resumo, e fala resumida é fala perdida.
    if originalLength >= Self.shorteningCheckFloor,
      Double(cleanedLength) < Double(originalLength) * Self.minimumKeptShare
    {
      throw .rejected(.shortened)
    }
    return topics
  }

  static let minimumKeptShare = 0.4
  /// Abaixo disto a proporção não diz nada.
  static let shorteningCheckFloor = 600

  private struct Draft {
    let lines: ArraySlice<NumberedTranscript.Line>
    var text: String
  }

  /// "[4] texto" ou "[4-6] texto".
  private static func numbered(_ line: String) -> (ClosedRange<Int>, String)? {
    guard let match = line.wholeMatch(of: /\[\s*(\d+)\s*(?:[-–]\s*(\d+)\s*)?\]\s*(.*)/),
      let first = Int(match.1)
    else { return nil }
    let last = match.2.flatMap { Int($0) } ?? first
    guard last >= first else { return nil }
    return (first...last, String(match.3))
  }
}
