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

    let document = SyntheticMeeting.launchSchedule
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
}
