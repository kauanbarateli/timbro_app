import Foundation

/// A resposta do Claude, já com as bordas tiradas: o que está entre o primeiro título e a marca do
/// fim. A conferência tolera o que não perde nada e recusa o que não dá para virar o `.md` sem
/// perder fala (seção 11.1).
struct OrganizationResponse {
  enum Section: String, CaseIterable {
    case summary = "## Resumo"
    case decisions = "## Decisões"
    case tasks = "## Tarefas"
    case transcript = "## Transcrição"
  }

  /// Por que a resposta foi recusada, e em que linha dela, a partir de 1. Nenhum texto.
  struct Refusal: Error, Equatable, Sendable {
    let rejection: OrganizationRejection
    var line: Int? = nil
  }

  /// Uma linha da resposta, com a posição dela.
  private struct Line {
    let number: Int
    let text: Substring
  }

  private struct Body {
    /// A linha do título, quando há um.
    var heading: Int?
    var lines: [Line]
  }

  private let sections: [Section: Body]
  private let requestedExtras: [String]
  /// As linhas das seções extras achadas, pelo título pedido.
  private let extraLines: [String: [Line]]

  /// Separa a resposta nas seções pedidas, na ordem. `extras` são os títulos das seções extras
  /// (ticket 29): lidas quando vêm, entre **Tarefas** e **Transcrição**, e nunca exigidas.
  init(_ reply: String, expecting expected: [Section], extras: [String] = []) throws(Refusal) {
    var lines = reply.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
      .enumerated().map { Line(number: $0.offset + 1, text: $0.element) }[...]
    func trimEnd() {
      while let last = lines.last,
        last.text.trimmingCharacters(in: .whitespaces).isEmpty || last.text.hasPrefix("```")
      {
        lines = lines.dropLast()
      }
    }
    trimEnd()
    guard !lines.isEmpty else { throw Refusal(rejection: .empty) }
    guard
      lines.last?.text.trimmingCharacters(in: .whitespaces) == OrganizationInstructions.endMarker
    else { throw Refusal(rejection: .truncated) }
    lines = lines.dropLast()
    trimEnd()
    requestedExtras = extras
    // Uma parte de reunião longa pede só a transcrição, e o título dela pode variar.
    if expected == [.transcript] {
      sections = [.transcript: try Self.transcriptOfPart(lines)]
      extraLines = [:]
    } else {
      (sections, extraLines) = try Self.split(lines, into: expected, extras: extras)
    }
  }

  private static func split(
    _ lines: ArraySlice<Line>, into expected: [Section], extras requested: [String]
  ) throws(Refusal) -> (sections: [Section: Body], extras: [String: [Line]]) {
    // Um comentário antes do primeiro título é descartado.
    var found: [Section: Body] = [:]
    var extras: [String: [Line]] = [:]
    var current: Section?
    var extra: String?
    var next = expected[...]
    for line in lines {
      let text = line.text.trimmingCharacters(in: .whitespaces)
      if let wanted = next.first, text == wanted.rawValue {
        (current, extra) = (wanted, nil)
        found[wanted] = Body(heading: line.number, lines: [])
        next = next.dropFirst()
      } else if found[.tasks] != nil, found[.transcript] == nil,
        let title = extraTitle(text, among: requested)
      {
        extra = title
      } else if let extra {
        extras[extra, default: []].append(line)
      } else if let current {
        found[current]?.lines.append(line)
      }
    }
    guard next.isEmpty else { throw Refusal(rejection: .missingSections) }
    return (found, extras)
  }

  /// O título pedido de uma seção extra, se a linha é o título dela: `## Nome`, sem diferenciar
  /// maiúsculas, também em negrito ou com dois-pontos.
  private static func extraTitle(_ line: String, among requested: [String]) -> String? {
    guard line.hasPrefix("## ") else { return nil }
    let name = headingName(line.dropFirst(3))
    return requested.first { headingName($0[...]) == name }
  }

  private static func headingName(_ text: Substring) -> String {
    var name = text.trimmingCharacters(in: .whitespaces)[...]
    if name.last == ":" { name = name.dropLast() }
    if name.count > 4, name.hasPrefix("**"), name.hasSuffix("**") {
      name = name.dropFirst(2).dropLast(2)
    }
    if name.last == ":" { name = name.dropLast() }
    return name.trimmingCharacters(in: .whitespaces).lowercased()
  }

  /// As seções extras pedidas, na ordem pedida e com o título de quem pediu. A que falta ou vem
  /// vazia sai sem nada: ela nunca recusa a reunião. `nil` quando nenhuma foi pedida.
  var extras: [OrganizedMeeting.ExtraSection]? {
    guard !requestedExtras.isEmpty else { return nil }
    return requestedExtras.map { title in
      let body = (extraLines[title] ?? []).map(\.text).joined(separator: "\n")
        .trimmingCharacters(in: .whitespacesAndNewlines)
      return OrganizedMeeting.ExtraSection(
        title: title, body: body.isEmpty ? OrganizedMeeting.ExtraSection.emptyBody : body)
    }
  }

  /// A transcrição de uma parte: o que vem depois do título, que pode ter um complemento na mesma
  /// linha. Sem título, a resposta inteira, se ela começa direto num assunto ou numa fala.
  private static func transcriptOfPart(_ lines: ArraySlice<Line>) throws(Refusal) -> Body {
    let first = lines.firstIndex { line in
      let text = line.text.trimmingCharacters(in: .whitespaces)
      return !(text.isEmpty || text.hasPrefix("```") || isRule(text) || isNote(text))
    }
    if let first {
      let text = lines[first].text.trimmingCharacters(in: .whitespaces)
      if text.hasPrefix("###") || numbered(text) != nil {
        return Body(heading: nil, lines: Array(lines[first...]))
      }
    }
    guard
      let heading = lines.firstIndex(where: {
        isTranscriptHeading($0.text.trimmingCharacters(in: .whitespaces))
      })
    else { throw Refusal(rejection: .missingSections, line: first.map { lines[$0].number }) }
    return Body(heading: lines[heading].number, lines: Array(lines[(heading + 1)...]))
  }

  /// O corpo de uma seção de texto livre, sem as linhas vazias das pontas.
  func text(_ section: Section) throws(Refusal) -> String {
    let body = (sections[section]?.lines ?? []).map(\.text).joined(separator: "\n")
      .trimmingCharacters(in: .whitespacesAndNewlines)
    guard !body.isEmpty else {
      throw Refusal(rejection: .missingSections, line: sections[section]?.heading)
    }
    return body
  }

  /// Os assuntos e as falas limpas. Toda fala de `expected` tem de aparecer uma vez, em ordem.
  /// `continuing` é o assunto em andamento de uma parte que o continua: a fala que vem antes do
  /// primeiro `###` fica nele.
  func topics(covering expected: ArraySlice<NumberedTranscript.Line>, continuing: String? = nil)
    throws(Refusal) -> [OrganizedMeeting.Topic]
  {
    var drafts: [(title: String, passages: [Draft])] = []
    var next = expected.startIndex
    for raw in sections[.transcript]?.lines ?? [] {
      let line = raw.text.trimmingCharacters(in: .whitespaces)
      if line.isEmpty { continue }
      if let (numbers, text) = Self.numbered(line) {
        if drafts.isEmpty {
          guard let continuing else { throw Refusal(rejection: .malformed, line: raw.number) }
          drafts.append((continuing, []))
        }
        guard next < expected.endIndex, numbers.lowerBound == expected[next].number,
          numbers.upperBound <= expected[expected.endIndex - 1].number
        else { throw Refusal(rejection: .missingUtterances, line: raw.number) }
        let count = numbers.upperBound - numbers.lowerBound + 1
        drafts[drafts.count - 1].passages.append(
          Draft(lines: expected[next..<next + count], text: text, line: raw.number))
        next += count
      } else if line.hasPrefix("###") {
        let title = line.drop { $0 == "#" }.trimmingCharacters(in: .whitespaces)
        guard !title.isEmpty else { throw Refusal(rejection: .malformed, line: raw.number) }
        drafts.append((title, []))
      } else if Self.isTranscriptHeading(line) || Self.isRule(line) || Self.isNote(line) {
        continue
      } else {
        // A continuação de uma fala que o Claude quebrou em duas linhas.
        guard let last = drafts.indices.last, !drafts[last].passages.isEmpty,
          !line.hasPrefix("#")
        else { throw Refusal(rejection: .malformed, line: raw.number) }
        drafts[last].passages[drafts[last].passages.count - 1].text += " " + line
      }
    }
    guard next == expected.endIndex else { throw Refusal(rejection: .missingUtterances) }

    var cleanedLength = 0
    var originalLength = 0
    let topics = try drafts.filter { !$0.passages.isEmpty }.map { draft throws(Refusal) in
      OrganizedMeeting.Topic(
        title: draft.title,
        passages: try draft.passages.map { passage throws(Refusal) in
          let text = passage.text.trimmingCharacters(in: .whitespaces)
          guard !text.isEmpty else {
            throw Refusal(rejection: .missingUtterances, line: passage.line)
          }
          guard Set(passage.lines.map(\.utterance.speakerID)).count == 1 else {
            throw Refusal(rejection: .mixedSpeakers, line: passage.line)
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
      throw Refusal(rejection: .shortened)
    }
    return topics
  }

  static let minimumKeptShare = 0.4
  /// Abaixo disto a proporção não diz nada.
  static let shorteningCheckFloor = 600

  private struct Draft {
    let lines: ArraySlice<NumberedTranscript.Line>
    var text: String
    /// Onde a fala começa na resposta.
    let line: Int
  }

  /// "[4] texto" ou "[4-6] texto", também como item de lista ou com o número em negrito.
  private static func numbered(_ line: String) -> (ClosedRange<Int>, String)? {
    var rest = line[...]
    if let bullet = rest.prefixMatch(of: /[-*•]\s+/) { rest = rest[bullet.range.upperBound...] }
    let isBold = rest.hasPrefix("**")
    if isBold { rest = rest.dropFirst(2) }
    guard let match = rest.prefixMatch(of: /\[\s*(\d+)\s*(?:[-–—]\s*(\d+)\s*)?\]/),
      let first = Int(match.1)
    else { return nil }
    let last = match.2.flatMap { Int($0) } ?? first
    rest = rest[match.range.upperBound...]
    if isBold {
      guard rest.hasPrefix("**") else { return nil }
      rest = rest.dropFirst(2)
    }
    guard last >= first else { return nil }
    return (first...last, rest.trimmingCharacters(in: .whitespaces))
  }

  /// `## Transcrição`, sozinho ou com um complemento: "(parte 3 de 4)", "— continuação".
  private static func isTranscriptHeading(_ line: String) -> Bool {
    let title = Section.transcript.rawValue
    guard line.hasPrefix(title) else { return false }
    guard let next = line.dropFirst(title.count).first else { return true }
    return !next.isLetter && !next.isNumber
  }

  /// Uma régua do Markdown: `---`, `***`, `___`.
  private static func isRule(_ line: String) -> Bool {
    line.wholeMatch(of: /(?:-[ \t]*){3,}|(?:\*[ \t]*){3,}|(?:_[ \t]*){3,}/) != nil
  }

  /// Uma nota solta, que não é fala: a linha inteira entre parênteses, como as de lacuna e de fim
  /// de gravação que o pedido leva (`NumberedTranscript.note`), ou inteira em itálico, também como
  /// citação.
  private static func isNote(_ line: String) -> Bool {
    var text = line[...]
    if text.first == ">" { text = text.drop { $0 == ">" || $0.isWhitespace } }
    return isParenthesized(text) || isItalic(text)
  }

  private static func isParenthesized(_ text: Substring) -> Bool {
    guard text.first == "(", text.last == ")" else { return false }
    var depth = 0
    for index in text.indices {
      if text[index] == "(" {
        depth += 1
      } else if text[index] == ")" {
        depth -= 1
        // O primeiro parêntese fecha antes do fim: são dois trechos, e a linha é fala.
        if depth == 0 { return text.index(after: index) == text.endIndex }
      }
    }
    return false
  }

  private static func isItalic(_ text: Substring) -> Bool {
    guard let mark = text.first, mark == "*" || mark == "_", text.count > 2, text.last == mark
    else { return false }
    return !text.dropFirst().dropLast().contains(mark)
  }
}
