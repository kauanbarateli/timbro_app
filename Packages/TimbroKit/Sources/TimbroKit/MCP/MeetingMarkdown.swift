import Foundation

/// Um Markdown do Timbro lido de volta: o caminho inverso do `MarkdownRenderer`. Tolera o que a
/// pessoa pode ter feito ao editar o arquivo, como um editor que reescreve a lista de falantes em
/// várias linhas.
struct MeetingMarkdown: Sendable {
  var sessionID: UUID
  var date: String
  var duration: String
  var source: String
  var speakers: [String]
  var reviewed: Bool
  var version: Int
  /// O primeiro título `#` depois do front matter.
  var title: String?
  /// As linhas depois do front matter, na ordem do arquivo.
  var body: [String]

  /// `nil` quando não é um arquivo do Timbro: sem front matter, sem `timbro` ou sem uma sessão
  /// válida.
  init?(_ text: String) {
    var lines = text.drop { $0 == "\u{FEFF}" }
      .split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)[...]
    guard lines.popFirst()?.trimmingCharacters(in: .whitespaces) == "---" else { return nil }
    guard let end = lines.firstIndex(where: { $0.trimmingCharacters(in: .whitespaces) == "---" })
    else { return nil }

    let fields = Self.fields(in: lines[lines.startIndex..<end])
    guard fields["timbro"] != nil, case .scalar(let session)? = fields["sessao"],
      let sessionID = UUID(uuidString: session)
    else { return nil }
    self.sessionID = sessionID
    date = fields["data"]?.text ?? ""
    duration = fields["duracao"]?.text ?? ""
    source = fields["origem"]?.text ?? ""
    speakers = fields["falantes"]?.items ?? []
    reviewed = fields["revisado"]?.text == "true"
    version = fields["versao"].flatMap { Int($0.text) } ?? 1
    body = lines[lines.index(after: end)...].map(String.init)
    title = body.first { $0.hasPrefix("# ") }
      .map { $0.dropFirst(2).trimmingCharacters(in: .whitespaces) }
  }

  // MARK: Front matter

  private enum Value {
    case scalar(String)
    case list([String])

    var text: String {
      switch self {
      case .scalar(let text): text
      case .list(let items): items.joined(separator: ", ")
      }
    }

    var items: [String] {
      switch self {
      case .scalar(let text): text.isEmpty ? [] : [text]
      case .list(let items): items
      }
    }
  }

  private static func fields(in lines: ArraySlice<Substring>) -> [String: Value] {
    var fields: [String: Value] = [:]
    var openList: String?
    for line in lines {
      let trimmed = line.trimmingCharacters(in: .whitespaces)
      // `- item` embaixo de uma chave sem valor: a lista em várias linhas.
      if let key = openList, trimmed == "-" || trimmed.hasPrefix("- ") {
        let item = scalar(trimmed.dropFirst().trimmingCharacters(in: .whitespaces))
        fields[key] = .list((fields[key]?.items ?? []) + [item])
        continue
      }
      openList = nil
      guard let colon = trimmed.firstIndex(of: ":") else { continue }
      let key = String(trimmed[..<colon])
      let value = trimmed[trimmed.index(after: colon)...].trimmingCharacters(in: .whitespaces)
      if value.isEmpty {
        openList = key
        fields[key] = .scalar("")
      } else if value.hasPrefix("["), value.hasSuffix("]") {
        fields[key] = .list(items(inFlowList: value.dropFirst().dropLast()))
      } else {
        fields[key] = .scalar(scalar(value))
      }
    }
    return fields
  }

  /// Os itens de `[a, "b, c"]`: a vírgula dentro de aspas não separa.
  private static func items(inFlowList text: Substring) -> [String] {
    var items: [String] = []
    var current = ""
    var quote: Character?
    var escaped = false
    for character in text {
      if let open = quote {
        current.append(character)
        if escaped {
          escaped = false
        } else if character == "\\", open == "\"" {
          escaped = true
        } else if character == open {
          quote = nil
        }
      } else if character == "," {
        items.append(current)
        current = ""
      } else {
        if (character == "\"" || character == "'")
          && current.trimmingCharacters(in: .whitespaces).isEmpty
        {
          quote = character
        }
        current.append(character)
      }
    }
    items.append(current)
    return items.map { $0.trimmingCharacters(in: .whitespaces) }
      .filter { !$0.isEmpty }
      .map(scalar)
  }

  /// O texto de um valor de uma linha, desfazendo o que o `FrontMatterScalar` escapou.
  private static func scalar(_ value: String) -> String {
    guard value.count >= 2, let first = value.first, first == value.last else { return value }
    let inner = value.dropFirst().dropLast()
    switch first {
    case "'": return inner.replacingOccurrences(of: "''", with: "'")
    case "\"": return unescaped(inner)
    default: return value
    }
  }

  private static func unescaped(_ text: Substring) -> String {
    var result = ""
    var characters = text.makeIterator()
    while let character = characters.next() {
      guard character == "\\", let next = characters.next() else {
        result.append(character)
        continue
      }
      switch next {
      case "t": result.append("\t")
      case "n": result.append("\n")
      case "u":
        let hex = String((0..<4).compactMap { _ in characters.next() })
        if let code = UInt32(hex, radix: 16), let scalar = Unicode.Scalar(code) {
          result.unicodeScalars.append(scalar)
        }
      default: result.append(next)
      }
    }
    return result
  }
}
