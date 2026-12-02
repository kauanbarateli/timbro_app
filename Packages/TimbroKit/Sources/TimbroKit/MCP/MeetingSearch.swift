import Foundation

/// Um trecho achado numa reunião.
struct MeetingMatch {
  let meeting: Meeting
  /// O horário da fala, como no arquivo. `nil` no título, numa lacuna ou num texto livre.
  var time: String?
  var speaker: String?
  var text: String
}

/// Busca de palavras no corpo e no título das reuniões, sem diferenciar maiúsculas nem acentos.
/// Uma fala casa quando tem todas as palavras, contando o nome de quem falou.
enum MeetingSearch {
  /// O maior trecho devolvido, sem contar as reticências.
  static let snippetCharacters = 400
  private static let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
  private static let locale = Locale(identifier: "pt_BR")

  static func matches(for query: String, in meetings: [Meeting]) -> [MeetingMatch] {
    let words = query.split(whereSeparator: \.isWhitespace).map(String.init)
    guard !words.isEmpty else { return [] }
    return meetings.flatMap { matches(of: words, in: $0) }
  }

  private static func matches(of words: [String], in meeting: Meeting) -> [MeetingMatch] {
    var found: [MeetingMatch] = []
    if contains(meeting.main.title, all: words) {
      found.append(MeetingMatch(meeting: meeting, text: meeting.main.title))
    }
    let speakers = Set(meeting.main.markdown.speakers)
    var skippedTitle = false
    for line in meeting.main.markdown.body {
      var text = line.trimmingCharacters(in: .whitespaces)
      if text.isEmpty || text == "## Transcrição" { continue }
      if !skippedTitle, text.hasPrefix("# ") {
        skippedTitle = true
        continue
      }
      var time: String?
      var speaker: String?
      if let utterance = utterance(text, speakers: speakers) {
        (time, speaker, text) = utterance
      } else if text.hasPrefix(">") {
        text = text.dropFirst().trimmingCharacters(in: .whitespaces)
      }
      guard contains("\(speaker ?? "") \(text)", all: words) else { continue }
      found.append(
        MeetingMatch(
          meeting: meeting, time: time, speaker: speaker, text: snippet(text, around: words)))
    }
    return found
  }

  /// `**HH:MM:SS · Nome** texto`, ou `**Nome** texto` quando o Markdown saiu sem horário. Sem
  /// horário, só vale um nome que está no front matter: um negrito que a pessoa escreveu continua
  /// sendo texto.
  private static func utterance(_ line: String, speakers: Set<String>)
    -> (time: String?, speaker: String?, text: String)?
  {
    guard
      let match = line.wholeMatch(of: /\*\*(?:(\d{1,3}:\d{2}:\d{2}) · )?(.+?)\*\*(?: (.*))?/)
    else { return nil }
    let time = match.1.map(String.init)
    let speaker = String(match.2)
    guard time != nil || speakers.contains(speaker) else { return nil }
    return (time, speaker, match.3.map(String.init) ?? "")
  }

  private static func contains(_ text: String, all words: [String]) -> Bool {
    words.allSatisfy { text.range(of: $0, options: options, locale: locale) != nil }
  }

  private static func snippet(_ text: String, around words: [String]) -> String {
    let count = text.count
    guard count > snippetCharacters else { return text }
    let hit = words.compactMap { text.range(of: $0, options: options, locale: locale) }
      .map(\.lowerBound).min()
    let position = hit.map { text.distance(from: text.startIndex, to: $0) } ?? 0
    let start = max(0, min(position - snippetCharacters / 3, count - snippetCharacters))
    let piece = text.dropFirst(start).prefix(snippetCharacters)
    return (start > 0 ? "…" : "") + piece
      + (start + snippetCharacters < count ? "…" : "")
  }
}
