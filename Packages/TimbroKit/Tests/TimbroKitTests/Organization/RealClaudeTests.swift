import Foundation
import Synchronization
import Testing

@testable import TimbroKit

/// Uma chamada de verdade ao Claude Code deste Mac, com uma reunião inventada. **Gasta o plano de
/// quem está logado**, e por isso só roda quando pedida:
///
///     TIMBRO_REAL_CLAUDE=<pasta de saída> swift test --package-path Packages/TimbroKit \
///       --filter RealClaudeTests
///
/// Grava na pasta a transcrição (`antes.md`), a versão organizada (`depois.md`) e o consumo que o
/// Claude Code informa (`consumo.txt`). `TIMBRO_REAL_CLAUDE_MODEL` troca o modelo. O arquivo da
/// reunião sai pelo mesmo exportador do app.
@Suite("Claude Code de verdade (opcional)")
struct RealClaudeTests {
  private static var environment: [String: String] { ProcessInfo.processInfo.environment }

  @Test(
    "organiza uma reunião sintética curta",
    .enabled(if: ProcessInfo.processInfo.environment["TIMBRO_REAL_CLAUDE"] != nil))
  func organizesSyntheticMeeting() async throws {
    let out = URL(
      filePath: try #require(Self.environment["TIMBRO_REAL_CLAUDE"]), directoryHint: .isDirectory)
    let work = FileManager.default.temporaryDirectory.appending(path: "claude-real-\(UUID())")
    defer { try? FileManager.default.removeItem(at: work) }
    let session = work.appending(path: "sessao", directoryHint: .isDirectory)
    let destination = work.appending(path: "Reuniões", directoryHint: .isDirectory)
    for folder in [out, session, destination] {
      try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }
    let usages = Mutex<[String]>([])
    let claude = ClaudeCLI(
      model: Self.environment["TIMBRO_REAL_CLAUDE_MODEL"] ?? ClaudeCLI.defaultModel,
      onUsage: { usage in usages.withLock { $0.append(usage.summary) } })
    // `claude auth status` não gasta o plano: sem login, a chamada nem é feita.
    let status = await claude.status()
    try #require(status == .ready, "o Claude Code deste Mac não está pronto")

    let document = Self.meeting
    let exporter = MarkdownExporter()
    let saved = try exporter.export(
      document, to: destination, sessionFolder: session, timeZone: SyntheticMeeting.saoPaulo)
    try Data(contentsOf: saved.url).write(to: out.appending(path: "antes.md"))

    let organized: OrganizedMeeting
    do {
      organized = try await MeetingOrganizer(claude: claude).organize(
        document, vocabulary: ["Marina", "Rafael"], timeZone: SyntheticMeeting.saoPaulo)
    } catch {
      // O consumo de uma resposta recusada também conta.
      try usages.withLock { $0.joined(separator: "\n") }
        .write(to: out.appending(path: "consumo.txt"), atomically: true, encoding: .utf8)
      throw error
    }
    let result = try exporter.exportOrganized(
      organized, of: document, sessionFolder: session, timeZone: SyntheticMeeting.saoPaulo)

    try Data(contentsOf: result.url).write(to: out.appending(path: "depois.md"))
    try (usages.withLock { $0.joined(separator: "\n") } + "\n")
      .write(to: out.appending(path: "consumo.txt"), atomically: true, encoding: .utf8)
    #expect(result.url == saved.url)
    #expect(result.version == 2)
  }

  /// Uma reunião inventada, com os defeitos de uma transcrição automática: sem pontuação, com
  /// muletas e palavras erradas, uma fala inaudível e uma lacuna. Tem decisões, tarefas com e sem
  /// prazo e uma pessoa sem nome.
  private static var meeting: SessionDocument {
    let marina = Speaker.you(name: "Marina")
    let rafael = Speaker(
      id: "voz-1", kind: .voiceGroup(1), provisionalLabel: "Participante 1",
      confirmedName: "Rafael")
    let unnamed = Speaker(id: "voz-2", kind: .voiceGroup(2), provisionalLabel: "Participante 2")
    func line(
      _ start: TimeInterval, _ speaker: Speaker, _ text: String, flags: Set<Utterance.Flag> = []
    ) -> Utterance {
      SyntheticMeeting.utterance(start, text, by: speaker, flags: flags)
    }
    return SessionDocument(
      sessionID: SyntheticMeeting.sessionID, title: "Cronograma do lançamento",
      startedAt: SyntheticMeeting.startedAt, duration: 100, sourceLabel: "Google Meet · Firefox",
      speakers: [marina, rafael, unnamed],
      utterances: [
        line(4, marina, "então é bom dia pessoal vamos fechar o cronograma do lançamento"),
        line(11, rafael, "é a página nova tá quase pronta falta tipo o formulário de contato"),
        line(16, rafael, "eu eu termino até sexta"),
        line(24, unnamed, "o orçamento de anúncios ficou em dois mil reais por semana né"),
        line(
          33, marina, "a gente decidiu então segurar em dois mil e não subir antes do lançamento"),
        line(41, unnamed, "fechado eu mando a planilha atualizada amanhã de manhã"),
        line(50, marina, "e a data do lançamento fica quinze de desembro certo"),
        line(55, rafael, "certo quinze de dezembro"),
        line(83, marina, "alguém precisa revisar os testos do formulário antes de publicar"),
        line(89, unnamed, "", flags: [.inaudible]),
        line(94, marina, "tá eu mesma faço isso na quinta"),
      ],
      gaps: [Gap(start: 62, end: 80, reason: .meetingAudioUnavailable)])
  }
}
