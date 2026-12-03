import Foundation

/// A prévia do Markdown de Configurações › Arquivos: um documento de exemplo, inventado, passado
/// pelo mesmo `MarkdownRenderer` que escreve os arquivos de verdade. O que a prévia mostra é o que
/// o arquivo terá com as instruções de agora.
public enum MarkdownPreview {
  public static let timeZone = TimeZone(identifier: "America/Sao_Paulo")!
  private static let sessionID = UUID(uuidString: "7F9C2E1A-3B4D-4C5E-9F60-1A2B3C4D5E6F")!
  /// 2026-12-01 14:03:22 em São Paulo.
  private static let startedAt = Date(timeIntervalSince1970: 1_796_144_602)

  /// O título que o app dá a uma reunião sem título.
  public static let title = SessionTitle.make(
    meetingTitle: nil, startedAt: startedAt, timeZone: timeZone)

  /// O nome do arquivo de exemplo, como ele ficaria na pasta de destino.
  public static var fileName: String { "\(title).md" }

  public static func document(instructions: LocalInstructions) -> SessionDocument {
    let you = Speaker.you(name: instructions.userName)
    let first = Speaker(id: "voz-1", kind: .voiceGroup(1), provisionalLabel: "Participante 1")
    let second = Speaker(id: "voz-2", kind: .voiceGroup(2), provisionalLabel: "Participante 2")
    func line(_ start: TimeInterval, _ text: String, _ speaker: Speaker) -> Utterance {
      Utterance(
        id: UUID(uuidString: "00000000-0000-0000-0000-\(String(format: "%012d", Int(start)))")
          ?? UUID(),
        start: start, end: start + 4, text: text, speakerID: speaker.id)
    }
    return SessionDocument(
      sessionID: sessionID, title: title, startedAt: startedAt, duration: 42 * 60 + 10,
      sourceLabel: "Google Meet · Firefox", speakers: [you, first, second],
      utterances: [
        line(133, "Vamos revisar o protótipo.", you),
        line(138, "Envio a primeira versão amanhã.", first),
        line(144, "Eu reviso assim que receber.", second),
      ])
  }

  /// O Markdown de exemplo com as instruções dadas.
  public static func markdown(instructions: LocalInstructions) -> String {
    MarkdownRenderer.render(
      document(instructions: instructions), timeZone: timeZone, format: instructions.format)
  }

  /// A prévia do `.md` organizado de Configurações › Instruções: a mesma reunião de exemplo, com um
  /// resumo, uma decisão, uma tarefa e um conteúdo inventado para cada seção extra, passada pelo
  /// mesmo `OrganizedMarkdown` que escreve os arquivos de verdade. Sem o front matter, que não muda
  /// com elas.
  public static func organized(instructions: LocalInstructions) -> String {
    let document = document(instructions: instructions)
    let you = instructions.userName ?? Speaker.you().provisionalLabel
    let sections = instructions.organizationGuidance.sections
    let meeting = OrganizedMeeting(
      summary: "A equipe revisou o protótipo e combinou o envio da primeira versão.",
      decisions: "- A primeira versão sai amanhã.",
      tasks: "- [ ] **\(you)**: revisar a primeira versão",
      extras: sections.isEmpty
        ? nil : sections.map { .init(title: $0, body: sample(for: $0, you: you)) },
      // Uma fala basta para mostrar onde a transcrição começa, e a prévia fica curta.
      topics: [
        .init(
          title: "Protótipo",
          passages: document.utterances.prefix(1).map {
            .init(utteranceIDs: [$0.id], text: $0.text)
          }
        )
      ])
    let file = OrganizedMarkdown.render(
      meeting, of: document, timeZone: timeZone, format: instructions.format)
    guard let frontMatterEnd = file.range(of: "\n---\n\n") else { return file }
    return String(file[frontMatterEnd.upperBound...])
  }

  private static func sample(for section: String, you: String) -> String {
    switch section.lowercased() {
    case "riscos": "- O envio da primeira versão pode atrasar."
    case "perguntas em aberto": "- Quem testa o protótipo antes do envio?"
    case "próximos passos por pessoa":
      "- \(you): revisar a primeira versão.\n- Participante 1: enviar a primeira versão."
    case "objeções do cliente": OrganizedMeeting.ExtraSection.emptyBody
    default: "- Aqui entra o que a reunião trouxer sobre o assunto."
    }
  }
}
