import Foundation

/// O título da sessão, que também é o nome do arquivo `.md`.
public enum SessionTitle {
  /// Tamanho máximo em caracteres. Deixa folga para " (2).md" no limite de 255 bytes do disco.
  public static let maximumLength = 100

  /// O título do vínculo, limpo para virar nome de arquivo. Sem ele, "Reunião de 01-12-2026 14h03".
  public static func make(meetingTitle: String?, startedAt: Date, timeZone: TimeZone) -> String {
    if let meetingTitle {
      let cleaned = sanitized(meetingTitle)
      if !cleaned.isEmpty { return cleaned }
    }
    return defaultTitle(startedAt: startedAt, timeZone: timeZone)
  }

  public static func defaultTitle(startedAt: Date, timeZone: TimeZone) -> String {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.timeZone = timeZone
    formatter.dateFormat = "dd-MM-yyyy HH'h'mm"
    return "Reunião de \(formatter.string(from: startedAt))"
  }

  /// Barras e dois-pontos viram hífen, caracteres de controle somem, espaços e quebras de linha
  /// viram um espaço só, e pontos no começo saem para o arquivo não ficar oculto.
  static func sanitized(_ raw: String) -> String {
    var text = ""
    for character in raw {
      switch character {
      case "/", ":": text.append("-")
      case _
      where character.unicodeScalars.allSatisfy({ $0.properties.generalCategory == .control }):
        // Quebras de linha e tabs são controle, mas separam palavras.
        if character.isNewline || character == "\t" { text.append(" ") }
      default: text.append(character)
      }
    }
    let words = text.split(whereSeparator: { $0.isWhitespace })
    var joined = words.joined(separator: " ")
    while joined.hasPrefix(".") { joined.removeFirst() }
    joined = joined.trimmingCharacters(in: .whitespaces)
    return String(joined.prefix(maximumLength)).trimmingCharacters(in: .whitespaces)
  }
}
