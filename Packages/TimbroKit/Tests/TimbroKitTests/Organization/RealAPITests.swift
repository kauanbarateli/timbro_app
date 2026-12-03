import Foundation
import Synchronization
import Testing

@testable import TimbroKit

/// Chamadas de verdade à Messages API, só com a reunião inventada. **Cobra na conta da API**, e por
/// isso só roda quando pedida (veja `docs/evidencias/21/verificar-real.sh`):
///
///     TIMBRO_REAL_API=<pasta de saída> swift test --package-path Packages/TimbroKit \
///       --filter RealAPITests
///
/// A chave vem de `ANTHROPIC_API_KEY` ou, sem ela, do item que o Timbro guarda no Keychain (o macOS
/// pode pedir permissão). Nunca é impressa. `TIMBRO_REAL_API_MODEL` troca o modelo. Grava na pasta
/// a transcrição (`antes.md`), a versão organizada (`depois.md`) e o consumo (`consumo.txt`).
@Suite("API de verdade (opcional)")
struct RealAPITests {
  private static var environment: [String: String] { ProcessInfo.processInfo.environment }

  @Test(
    "testa a conexão e organiza uma reunião sintética curta",
    .enabled(if: ProcessInfo.processInfo.environment["TIMBRO_REAL_API"] != nil))
  func organizesSyntheticMeeting() async throws {
    let out = URL(
      filePath: try #require(Self.environment["TIMBRO_REAL_API"]), directoryHint: .isDirectory)
    let work = FileManager.default.temporaryDirectory.appending(path: "api-real-\(UUID())")
    defer { try? FileManager.default.removeItem(at: work) }
    let session = work.appending(path: "sessao", directoryHint: .isDirectory)
    let destination = work.appending(path: "Reuniões", directoryHint: .isDirectory)
    for folder in [out, session, destination] {
      try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }
    let key = try #require(
      try Self.key(), "sem chave: salve em Configurações › Arquivos ou defina ANTHROPIC_API_KEY")
    let model = Self.environment["TIMBRO_REAL_API_MODEL"] ?? AnthropicAPI.defaultModel
    let usages = Mutex<[ClaudeUsage]>([])
    let api = AnthropicAPI(
      APIConnection(
        key: key, baseURL: try #require(AnthropicAPI.baseURL(from: AnthropicAPI.defaultBaseURL)),
        model: model),
      onUsage: { usage in usages.withLock { $0.append(usage) } })
    // O consumo de uma resposta recusada também conta.
    defer {
      try? Self.report(usages.withLock { $0 }, model: model)
        .write(to: out.appending(path: "consumo.txt"), atomically: true, encoding: .utf8)
    }

    try await api.testConnection()
    let document = SyntheticMeeting.launchSchedule
    let exporter = MarkdownExporter()
    let saved = try exporter.export(
      document, to: destination, sessionFolder: session, timeZone: SyntheticMeeting.saoPaulo)
    try Data(contentsOf: saved.url).write(to: out.appending(path: "antes.md"))
    let organized = try await MeetingOrganizer(claude: api).organize(
      document, vocabulary: ["Marina", "Rafael"], timeZone: SyntheticMeeting.saoPaulo)
    let result = try exporter.exportOrganized(
      organized, of: document, sessionFolder: session, timeZone: SyntheticMeeting.saoPaulo)

    try Data(contentsOf: result.url).write(to: out.appending(path: "depois.md"))
    #expect(result.url == saved.url)
    #expect(result.version == 2)
  }

  private static func key() throws -> String? {
    let fromEnvironment = environment["ANTHROPIC_API_KEY"]?
      .trimmingCharacters(in: .whitespacesAndNewlines)
    if let fromEnvironment, !fromEnvironment.isEmpty { return fromEnvironment }
    return try KeychainAPIKeyVault().read()
  }

  /// Cada chamada e, no modelo padrão, o custo pela tabela do Claude Opus 5.5 (por milhão de
  /// tokens: entrada US$ 4, escrita de cache 5, leitura 0,20, saída 20).
  private static func report(_ usages: [ClaudeUsage], model: String) -> String {
    var lines = usages.map(\.summary)
    if model == AnthropicAPI.defaultModel {
      let dollars = usages.reduce(0.0) { total, usage in
        total + Double(usage.inputTokens) * 4e-6 + Double(usage.cacheCreationTokens) * 5e-6
          + Double(usage.cacheReadTokens) * 0.2e-6 + Double(usage.outputTokens) * 20e-6
      }
      lines.append(String(format: "Custo estimado pela tabela do %@: US$ %.4f", model, dollars))
    }
    return lines.joined(separator: "\n") + "\n"
  }
}
