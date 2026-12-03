import Foundation

/// A transcrição como vai ao Claude: as falas com texto, numeradas na ordem do Markdown, com as
/// lacunas anotadas no lugar. O número é o que a conferência usa para saber que nenhuma fala sumiu.
struct NumberedTranscript: Sendable {
  struct Line: Sendable {
    let number: Int
    let utterance: Utterance
    /// A linha como vai no pedido, com as notas de lacuna que vêm antes dela.
    let rendered: String
  }

  let lines: [Line]
  private let header: [String]

  init(document: SessionDocument, vocabulary: [String], timeZone: TimeZone) {
    var gaps = document.gaps.sorted { $0.start < $1.start }[...]
    let spoken = MarkdownRenderer.inOrder(document.utterances)
      .filter { !MarkdownRenderer.singleLine($0.text).isEmpty }

    var lines: [Line] = spoken.enumerated().map { index, utterance in
      var rendered = ""
      while let gap = gaps.first, gap.start < utterance.start {
        rendered += Self.note(gap) + "\n"
        gaps = gaps.dropFirst()
      }
      let name = document.speaker(for: utterance.speakerID)?.displayName ?? "Participante"
      rendered +=
        "\(index + 1) | \(ElapsedFormat.hoursMinutesSeconds(utterance.start)) | \(name) | "
        + MarkdownRenderer.singleLine(utterance.text) + "\n"
      return Line(number: index + 1, utterance: utterance, rendered: rendered)
    }
    if let last = lines.indices.last, !gaps.isEmpty {
      lines[last] = Line(
        number: lines[last].number, utterance: lines[last].utterance,
        rendered: lines[last].rendered + gaps.map { Self.note($0) + "\n" }.joined())
    }
    self.lines = lines

    var header = [
      "Reunião: \(MarkdownRenderer.singleLine(document.title))",
      "Data: \(Self.date(document.startedAt, timeZone: timeZone))",
      "Duração: \(ElapsedFormat.hoursMinutesSeconds(document.duration))",
      "Origem: \(MarkdownRenderer.singleLine(document.sourceLabel))",
      "Falantes: \(MarkdownRenderer.speakerNames(of: document).joined(separator: ", "))",
    ]
    let terms = vocabulary.map(MarkdownRenderer.singleLine).filter { !$0.isEmpty }
    if !terms.isEmpty { header.append("Nomes e termos: \(terms.joined(separator: ", "))") }
    self.header = header
  }

  /// Quantos caracteres as falas ocupam no pedido.
  var length: Int { lines.reduce(0) { $0 + $1.rendered.count } }

  /// O texto da entrada padrão com as falas de `slice`. `notes` são linhas a mais no cabeçalho.
  func input(_ slice: ArraySlice<Line>, notes: [String] = []) -> String {
    (header + notes).joined(separator: "\n")
      + "\n\nFalas (número | horário | quem fala | texto):\n"
      + slice.map(\.rendered).joined()
  }

  /// Divide as falas em partes de até `limit` caracteres. Uma fala maior que isso vira uma parte
  /// sozinha. Perto do limite, o corte vai de preferência para onde muda quem fala.
  func parts(upTo limit: Int) -> [ArraySlice<Line>] {
    var result: [ArraySlice<Line>] = []
    var start = lines.startIndex
    while start < lines.endIndex {
      var end = start
      var size = 0
      var turn: Int?
      while end < lines.endIndex {
        let next = lines[end].rendered.count
        if end > start, size + next > limit { break }
        // Uma mudança de falante no último quinto da parte é um bom lugar para cortar.
        if end > start, size >= limit * 4 / 5,
          lines[end].utterance.speakerID != lines[end - 1].utterance.speakerID
        {
          turn = end
        }
        size += next
        end += 1
      }
      if end < lines.endIndex, let turn { end = turn }
      result.append(lines[start..<end])
      start = end
    }
    return result
  }

  /// Duas metades de tamanho parecido, ou `nil` se o trecho é uma fala só ou menor que o dobro de
  /// `smallest`.
  func halves(of slice: ArraySlice<Line>, smallest: Int)
    -> (ArraySlice<Line>, ArraySlice<Line>)?
  {
    let total = slice.reduce(0) { $0 + $1.rendered.count }
    guard slice.count > 1, total >= 2 * smallest else { return nil }
    var cut = slice.startIndex + 1
    var size = slice[slice.startIndex].rendered.count
    // A fala do meio fica no lado em que está a maior parte dela.
    while cut < slice.endIndex - 1, size + slice[cut].rendered.count / 2 < total / 2 {
      size += slice[cut].rendered.count
      cut += 1
    }
    return (slice[slice.startIndex..<cut], slice[cut..<slice.endIndex])
  }

  /// O texto da entrada padrão da junção: o cabeçalho e as visões gerais parciais, na ordem.
  func input(merging partials: [OrganizationProgress.Overview]) -> String {
    let blocks = partials.enumerated().map { index, partial in
      let extras = (partial.extras ?? []).map { "\n\n## \($0.title)\n\($0.body)" }.joined()
      return "--- Trecho \(index + 1) de \(partials.count) ---\n"
        + "## Resumo\n\(partial.summary)\n\n## Decisões\n\(partial.decisions)\n\n"
        + "## Tarefas\n\(partial.tasks)" + extras
    }
    return header.joined(separator: "\n")
      + "\n\nResumos parciais, na ordem da reunião:\n\n" + blocks.joined(separator: "\n\n")
  }

  private static func note(_ gap: Gap) -> String {
    let from = ElapsedFormat.hoursMinutesSeconds(gap.start)
    if gap.reason.endsTheRecording {
      return "(gravação encerrada em \(from): \(gap.reason.description))"
    }
    let to = ElapsedFormat.hoursMinutesSeconds(gap.end)
    return "(lacuna de \(from) a \(to): \(gap.reason.description))"
  }

  private static func date(_ date: Date, timeZone: TimeZone) -> String {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "pt_BR")
    formatter.timeZone = timeZone
    formatter.dateFormat = "dd/MM/yyyy, HH:mm"
    return formatter.string(from: date)
  }
}
