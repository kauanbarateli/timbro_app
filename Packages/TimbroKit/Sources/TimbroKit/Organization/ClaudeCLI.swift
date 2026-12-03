import Foundation

/// O consumo de uma chamada, como o Claude Code ou a API informam. Só números e nomes de modelo:
/// pode ir para o log.
public struct ClaudeUsage: Equatable, Sendable, Codable {
  public var models: [String]
  public var inputTokens: Int
  public var cacheCreationTokens: Int
  public var cacheReadTokens: Int
  public var outputTokens: Int
  /// O que a mesma chamada custaria pela API, como o Claude Code calcula. No plano, não é cobrado à
  /// parte. A própria API não informa preço: `nil`.
  public var apiEquivalentUSD: Double?
  public var durationSeconds: Double

  public init(
    models: [String], inputTokens: Int, cacheCreationTokens: Int, cacheReadTokens: Int,
    outputTokens: Int, apiEquivalentUSD: Double?, durationSeconds: Double
  ) {
    self.models = models
    self.inputTokens = inputTokens
    self.cacheCreationTokens = cacheCreationTokens
    self.cacheReadTokens = cacheReadTokens
    self.outputTokens = outputTokens
    self.apiEquivalentUSD = apiEquivalentUSD
    self.durationSeconds = durationSeconds
  }

  /// "claude-x: entrada 1200 (+300 no cache, 0 lidos), saída 800 tokens, 12 s".
  public var summary: String {
    "\(models.joined(separator: ", ")): entrada \(inputTokens) (+\(cacheCreationTokens) no cache, "
      + "\(cacheReadTokens) lidos), saída \(outputTokens) tokens, \(Int(durationSeconds.rounded())) s"
  }
}

/// O que se sabe do Claude Code sem gastar o plano.
public enum ClaudeStatus: Equatable, Sendable {
  case notFound
  case loggedOut
  case ready
  /// Está no Mac, mas não disse se há login.
  case unknown
}

/// O Claude Code do Mac em modo não interativo (`claude -p`), logado na conta da pessoa, sem
/// ferramentas, sem sessão guardada e numa pasta vazia, com o texto pela entrada padrão
/// (especificação, seção 11.1). As opções são as do `claude --help` 2.1.334.
public struct ClaudeCLI: ClaudeRunning {
  public static let defaultModel = "opus"
  /// Por chamada. Uma parte de reunião longa costuma levar poucos minutos.
  public static let defaultTimeout: Duration = .seconds(600)
  private static let statusTimeout: Duration = .seconds(20)

  private let locator: ClaudeLocator
  private let model: String
  private let environment: [String: String]
  private let timeout: Duration
  /// Além do log, quem quer saber o consumo de cada chamada.
  private let onUsage: (@Sendable (ClaudeUsage) -> Void)?

  public init(
    locator: ClaudeLocator = ClaudeLocator(), model: String = defaultModel,
    environment: [String: String] = ProcessInfo.processInfo.environment,
    timeout: Duration = defaultTimeout,
    onUsage: (@Sendable (ClaudeUsage) -> Void)? = nil
  ) {
    self.locator = locator
    self.model = model
    self.environment = environment
    self.timeout = timeout
    self.onUsage = onUsage
  }

  /// `model` é o do app; um modelo no pedido vale no lugar dele.
  static func arguments(for request: ClaudeRequest, model: String) -> [String] {
    [
      "-p", "--output-format", "json",
      // Sem ferramenta nenhuma, nem servidor MCP, hook, plugin, skill ou configuração do usuário.
      "--tools", "", "--strict-mcp-config", "--safe-mode", "--restricted",
      "--no-session-persistence", "--disable-slash-commands", "--permission-prompts", "none",
      "--model", request.model ?? model, "--effort", request.effort.rawValue,
      "--system-prompt", request.instructions,
    ]
  }

  @concurrent
  public func reply(to request: ClaudeRequest) async throws -> String {
    try await answer(to: request).text
  }

  @concurrent
  public func answer(to request: ClaudeRequest) async throws -> ClaudeAnswer {
    guard let claude = await locator.locate() else { throw OrganizationFailure.claudeNotFound }
    let output = try await run(
      claude, Self.arguments(for: request, model: model), input: Data(request.input.utf8),
      timeout: timeout)
    if output.timedOut { throw OrganizationFailure.timedOut }
    let envelope = try Self.envelope(in: output.data)
    if let usage = envelope.consumption {
      Log.session.notice("Claude \(usage.summary, privacy: .public)")
      onUsage?(usage)
    }
    return ClaudeAnswer(text: try Self.reply(from: envelope), usage: envelope.consumption)
  }

  /// `claude auth status` só lê o login guardado: não chama o modelo.
  @concurrent
  public func status() async -> ClaudeStatus {
    guard let claude = await locator.locate() else { return .notFound }
    struct Auth: Decodable { var loggedIn: Bool }
    guard
      let output = try? await run(
        claude, ["auth", "status", "--json"], input: Data(), timeout: Self.statusTimeout),
      let auth = try? JSONDecoder().decode(Auth.self, from: output.data)
    else { return .unknown }
    return auth.loggedIn ? .ready : .loggedOut
  }

  /// Numa pasta temporária vazia, apagada em seguida.
  private func run(_ claude: URL, _ arguments: [String], input: Data, timeout: Duration)
    async throws -> Subprocess.Output
  {
    let folder = FileManager.default.temporaryDirectory
      .appending(path: "timbro-claude-\(UUID().uuidString)")
    do {
      try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
      defer { try? FileManager.default.removeItem(at: folder) }
      return try await Subprocess.run(
        Subprocess.Command(
          executable: claude, arguments: arguments,
          environment: Self.environment(from: environment, claude: claude), directory: folder,
          input: input, timeout: timeout))
    } catch is CancellationError {
      throw CancellationError()
    } catch {
      throw OrganizationFailure.claudeFailed
    }
  }

  private static let passedThrough = [
    "HOME", "USER", "LOGNAME", "TMPDIR", "LANG", "LC_ALL", "LC_CTYPE", "SHELL",
    "CLAUDE_CONFIG_DIR", "HTTP_PROXY", "HTTPS_PROXY", "NO_PROXY", "http_proxy", "https_proxy",
    "no_proxy", "NODE_EXTRA_CA_CERTS",
  ]

  /// Só o necessário. Chaves de API, provedores de nuvem e o que um Claude Code de fora tenha
  /// deixado no ambiente ficam de fora: o que vale é o login da conta no Claude Code.
  static func environment(from environment: [String: String], claude: URL) -> [String: String] {
    var result = environment.filter { passedThrough.contains($0.key) }
    let home = result["HOME"] ?? NSHomeDirectory()
    result["HOME"] = home
    result["PATH"] = [
      claude.deletingLastPathComponent().path, "\(home)/.local/bin", "/opt/homebrew/bin",
      "/usr/local/bin", "/usr/bin", "/bin", "/usr/sbin", "/sbin",
    ].joined(separator: ":")
    result["DISABLE_AUTOUPDATER"] = "1"
    result["DISABLE_TELEMETRY"] = "1"
    result["DISABLE_ERROR_REPORTING"] = "1"
    return result
  }

  // MARK: Resposta

  /// O objeto `result` do `--output-format json`. As chaves chegam em `snake_case`.
  private struct Envelope: Decodable {
    var type: String?
    var subtype: String?
    var isError: Bool?
    var apiError: String?
    var apiErrorStatus: Int?
    var stopReason: String?
    var result: String?
    var usage: Tokens?
    var modelUsage: [String: Ignored]?
    var totalCostUsd: Double?
    var durationMs: Double?

    struct Tokens: Decodable {
      var inputTokens: Int?
      var cacheCreationInputTokens: Int?
      var cacheReadInputTokens: Int?
      var outputTokens: Int?
    }

    /// Só os nomes dos modelos interessam.
    struct Ignored: Decodable {
      init(from decoder: any Decoder) throws {}
    }

    var consumption: ClaudeUsage? {
      guard let usage, (usage.outputTokens ?? 0) > 0 else { return nil }
      return ClaudeUsage(
        models: (modelUsage?.keys).map { $0.sorted() } ?? [],
        inputTokens: usage.inputTokens ?? 0,
        cacheCreationTokens: usage.cacheCreationInputTokens ?? 0,
        cacheReadTokens: usage.cacheReadInputTokens ?? 0,
        outputTokens: usage.outputTokens ?? 0, apiEquivalentUSD: totalCostUsd ?? 0,
        durationSeconds: (durationMs ?? 0) / 1000)
    }
  }

  private static func envelope(in data: Data) throws(OrganizationFailure) -> Envelope {
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    guard
      let envelope = (try? decoder.decode(Envelope.self, from: data))
        ?? (try? decoder.decode([Envelope].self, from: data))?.last(where: { $0.type == "result" })
    else { throw .claudeFailed }
    return envelope
  }

  private static func reply(from envelope: Envelope) throws(OrganizationFailure) -> String {
    if envelope.isError == true { throw failure(in: envelope) }
    if envelope.stopReason == "max_tokens" { throw .rejected(.truncated) }
    if envelope.subtype?.hasPrefix("error") == true { throw .claudeFailed }
    guard let result = envelope.result else { throw .claudeFailed }
    return result
  }

  private static func failure(in envelope: Envelope) -> OrganizationFailure {
    let message = (envelope.result ?? "").lowercased()
    if envelope.apiError == "no_credential" || envelope.apiErrorStatus == 401
      || message.contains("not logged in") || message.contains("please run /login")
    {
      return .notLoggedIn
    }
    if envelope.apiErrorStatus == 429 || envelope.apiError == "rate_limit"
      || message.contains("usage limit") || message.contains("limit reached")
      || message.contains("hit your limit")
    {
      return .planLimit
    }
    return .claudeFailed
  }
}
