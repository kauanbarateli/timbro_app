import Foundation

/// O `.md` organizado (especificação, seção 11.1). O front matter é o do app, com
/// `organizado: true`; horário, quem fala, marcadores e lacunas saem do documento da sessão, e do
/// Claude vêm só o resumo, as decisões, as tarefas, as seções extras pedidas, os assuntos e o texto
/// limpo.
public enum OrganizedMarkdown {
  public static func render(
    _ organized: OrganizedMeeting, of document: SessionDocument, timeZone: TimeZone = .current,
    format: MarkdownFormat = MarkdownFormat()
  ) -> String {
    var lines = MarkdownRenderer.frontMatter(
      of: document, timeZone: timeZone, extra: ["organizado: true"])
    lines += ["", "# \(MarkdownRenderer.singleLine(document.title))"]
    lines += ["", "## Resumo", "", organized.summary]
    lines += ["", "## Decisões", "", organized.decisions]
    lines += ["", "## Tarefas", "", organized.tasks]
    for section in organized.extras ?? [] {
      lines += ["", "## \(MarkdownRenderer.singleLine(section.title))", "", section.body]
    }
    lines += ["", "## Transcrição"]
    for block in transcriptBlocks(organized, document: document, format: format) {
      lines += ["", block]
    }
    return lines.joined(separator: "\n") + "\n"
  }

  /// O que não passou pelo Claude e entra pelo horário: lacunas e falas sem texto marcadas.
  private struct Loose {
    let start: TimeInterval
    let block: String
  }

  private static func transcriptBlocks(
    _ organized: OrganizedMeeting, document: SessionDocument, format: MarkdownFormat
  ) -> [String] {
    let utterances = Dictionary(
      document.utterances.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    let organizedIDs = Set(organized.topics.flatMap(\.passages).flatMap(\.utteranceIDs))

    let silent = MarkdownRenderer.inOrder(document.utterances)
      .filter {
        !organizedIDs.contains($0.id) && !$0.flags.isDisjoint(with: [.inaudible, .overlap])
      }
      .map {
        Loose(
          start: $0.start,
          block: MarkdownRenderer.utteranceBlock($0, in: document, format: format))
      }
    let gaps = document.gaps.map {
      Loose(start: $0.start, block: MarkdownRenderer.gapBlock($0))
    }
    var loose = (silent + gaps).enumerated()
      .sorted { ($0.element.start, $0.offset) < ($1.element.start, $1.offset) }
      .map(\.element)[...]

    var blocks: [String] = []
    func flushLoose(before start: TimeInterval) {
      while let next = loose.first, next.start < start {
        blocks.append(next.block)
        loose = loose.dropFirst()
      }
    }

    for (index, topic) in organized.topics.enumerated() {
      let starts = topic.passages.map { passage in
        passage.utteranceIDs.compactMap { utterances[$0]?.start }.first ?? 0
      }
      // O que veio antes do assunto novo fica no anterior; antes do primeiro, entra nele.
      if index > 0, let first = starts.first { flushLoose(before: first) }
      blocks.append("### \(MarkdownRenderer.singleLine(topic.title))")
      for (passage, start) in zip(topic.passages, starts) {
        flushLoose(before: start)
        let originals = passage.utteranceIDs.compactMap { utterances[$0] }
        guard var merged = originals.first else { continue }
        merged.text = passage.text
        merged.flags = originals.reduce(into: []) { $0.formUnion($1.flags) }
        blocks.append(MarkdownRenderer.utteranceBlock(merged, in: document, format: format))
      }
    }
    flushLoose(before: .infinity)
    return blocks
  }
}
