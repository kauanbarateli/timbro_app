import Foundation
import Synchronization
import Testing

@testable import TimbroKit

/// Um `claude` falso numa pasta descartável: um script de shell que anota com que argumentos,
/// ambiente, pasta e entrada foi chamado, e responde conforme o modo.
private struct FakeClaude {
  enum Mode: String {
    case success, notLoggedIn, planLimit, apiError, maxTokens, garbage, exitsWithError, hangs
    case badReply
  }

  let folder: URL
  var executable: URL { folder.appending(path: "claude") }

  init(_ mode: Mode, loggedIn: Bool = true) throws {
    folder = FileManager.default.temporaryDirectory.appending(path: "claude-falso-\(UUID())")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    try Self.script.write(to: executable, atomically: true, encoding: .utf8)
    try FileManager.default.setAttributes(
      [.posixPermissions: 0o755], ofItemAtPath: executable.path)
    try mode.rawValue.write(to: folder.appending(path: "modo"), atomically: true, encoding: .utf8)
    try "\(loggedIn)".write(to: folder.appending(path: "logado"), atomically: true, encoding: .utf8)
  }

  func recorded(_ name: String) throws -> String {
    try String(contentsOf: folder.appending(path: name), encoding: .utf8)
  }

  func cli(
    environment: [String: String] = ProcessInfo.processInfo.environment,
    timeout: Duration = .seconds(20),
    onUsage: @escaping @Sendable (ClaudeUsage) -> Void = { _ in }
  ) -> ClaudeCLI {
    ClaudeCLI(
      locator: ClaudeLocator(candidates: [executable], loginShell: nil),
      environment: environment, timeout: timeout, onUsage: onUsage)
  }

  /// A resposta boa devolve cada fala como veio; o resto imita os envelopes do Claude Code
  /// 2.1.334 (`--output-format json`).
  private static let script = #"""
    #!/bin/bash
    here="$(dirname "$0")"
    mode="$(cat "$here/modo")"
    if [[ "$1" == "auth" ]]; then
      printf '%s\n' "$@" > "$here/argumentos-auth"
      echo "{\"loggedIn\": $(cat "$here/logado"), \"authMethod\": \"claude.ai\"}"
      exit 0
    fi
    printf '%s\n' "$@" > "$here/argumentos"
    env | sort > "$here/ambiente"
    pwd -P > "$here/pasta"
    ls -A > "$here/conteudo-da-pasta"
    cat > "$here/entrada"
    echo "$$" > "$here/pid"

    envelope() { # envelope <is_error> <api_error> <stop_reason> <result>
      printf '{"type":"result","subtype":"success","is_error":%s,"api_error":%s,"stop_reason":"%s","result":"%s","usage":{"input_tokens":10,"output_tokens":20}}\n' \
        "$1" "$2" "$3" "$4"
    }
    case "$mode" in
      success)
        body="$(sed -e 's/\\/\\\\/g' -e 's/"/\\"/g' "$here/entrada" | awk -F ' \\| ' '
          $1 ~ /^[0-9]+$/ { if (!n++) printf "### Assunto\\n"; printf "[%s] %s.\\n", $1, $4 }
        ')"
        text='## Resumo\nResumo do script.\n\n## Decisões\nNenhuma decisão registrada.\n\n## Tarefas\nNenhuma tarefa registrada.\n\n## Transcrição\n'
        envelope false null end_turn "$text$body<<<FIM>>>" ;;
      badReply) envelope false null end_turn "Não consigo organizar essa reunião." ;;
      notLoggedIn) envelope true '"no_credential"' stop_sequence "Not logged in · Please run /login"; exit 1 ;;
      planLimit) envelope true '"rate_limit"' stop_sequence "Claude AI usage limit reached|1796200000"; exit 1 ;;
      apiError) envelope true '"api_error"' stop_sequence "API Error: 500 overloaded"; exit 1 ;;
      maxTokens) envelope false null max_tokens "## Resumo\\nmetade" ;;
      garbage) echo "isto não é JSON" ;;
      exitsWithError) echo "error: unknown option" >&2; exit 2 ;;
      hangs) exec sleep 60 ;;
    esac
    """#
}

private let request = ClaudeRequest(
  instructions: "Instruções fixas.",
  input: "Reunião: Teste\n\nFalas:\n1 | 00:00:01 | Você | bom dia \"pessoal\"\n", effort: .low)

@Suite("Claude Code, com um claude falso", .serialized)
struct ClaudeCLITests {
  @Test("roda sem ferramentas e sem sessão, numa pasta vazia, com o texto pela entrada padrão")
  func invocation() async throws {
    let fake = try FakeClaude(.success)

    let reply = try await fake.cli(
      environment: [
        "HOME": NSHomeDirectory(), "ANTHROPIC_API_KEY": "chave-de-teste",
        "ANTHROPIC_AUTH_TOKEN": "x", "CLAUDE_CODE_USE_BEDROCK": "1", "CLAUDECODE": "1",
        "SEGREDO": "x",
      ]
    ).reply(to: request)

    #expect(reply.hasSuffix("[1] bom dia \"pessoal\".\n<<<FIM>>>"))
    #expect(try fake.recorded("entrada") == request.input)
    let arguments = try fake.recorded("argumentos").split(
      separator: "\n", omittingEmptySubsequences: false
    ).map(String.init).dropLast()
    #expect(
      Array(arguments) == [
        "-p", "--output-format", "json", "--tools", "", "--strict-mcp-config", "--safe-mode",
        "--restricted", "--no-session-persistence", "--disable-slash-commands",
        "--permission-prompts", "none", "--model", "opus", "--effort", "low", "--system-prompt",
        "Instruções fixas.",
      ])
    // O texto da reunião nunca vai em argumento, que qualquer processo do Mac enxerga.
    #expect(!arguments.contains { $0.contains("bom dia") })
    #expect(try fake.recorded("conteudo-da-pasta") == "")
    let folder = try fake.recorded("pasta").trimmingCharacters(in: .newlines)
    #expect(!FileManager.default.fileExists(atPath: folder), "a pasta temporária é apagada")
    // Só o login do Claude Code vale: chaves e provedores do ambiente ficam de fora.
    let environment = try fake.recorded("ambiente")
    #expect(!environment.contains("ANTHROPIC"))
    #expect(!environment.contains("BEDROCK"))
    #expect(!environment.contains("CLAUDECODE"))
    #expect(!environment.contains("SEGREDO"))
    #expect(environment.contains("HOME=\(NSHomeDirectory())"))
    #expect(environment.contains("DISABLE_AUTOUPDATER=1"))
  }

  @Test("um modelo no pedido vai no --model, no lugar do que o app usa, e o consumo sai junto")
  func requestModel() async throws {
    let fake = try FakeClaude(.success)
    var part = request
    part.model = "claude-sonnet-5-5"

    let answer = try await fake.cli().answer(to: part)

    let arguments = try fake.recorded("argumentos").split(separator: "\n").map(String.init)
    let option = try #require(arguments.firstIndex(of: "--model"))
    #expect(arguments[option + 1] == "claude-sonnet-5-5")
    #expect(arguments.count { $0 == "--model" } == 1)
    #expect(answer.text.hasSuffix("<<<FIM>>>"))
    #expect(answer.usage?.outputTokens == 20)
  }

  @Test("o consumo que o Claude Code informa chega a quem pediu, sem o texto")
  func usage() async throws {
    let fake = try FakeClaude(.success)
    let reported = Mutex<[ClaudeUsage]>([])

    _ = try await fake.cli(onUsage: { usage in reported.withLock { $0.append(usage) } }).reply(
      to: request)

    let usage = try #require(reported.withLock { $0 }.first)
    #expect(usage.inputTokens == 10)
    #expect(usage.outputTokens == 20)
    #expect(!usage.summary.contains("bom dia"))
  }

  @Test(
    "cada jeito de o Claude Code não responder vira uma falha com nome",
    arguments: [
      ("notLoggedIn", OrganizationFailure.notLoggedIn),
      ("planLimit", .planLimit),
      ("apiError", .claudeFailed),
      ("maxTokens", .rejected(.truncated)),
      ("garbage", .claudeFailed),
      ("exitsWithError", .claudeFailed),
    ])
  func failures(mode: String, expected: OrganizationFailure) async throws {
    let fake = try FakeClaude(try #require(FakeClaude.Mode(rawValue: mode)))

    await #expect(throws: expected) { try await fake.cli().reply(to: request) }
  }

  @Test("sem o claude no Mac, a falha diz isso")
  func missing() async {
    let cli = ClaudeCLI(
      locator: ClaudeLocator(candidates: [URL(filePath: "/nao/existe/claude")], loginShell: nil))

    await #expect(throws: OrganizationFailure.claudeNotFound) {
      try await cli.reply(to: request)
    }
  }

  @Test("passado o tempo limite, o processo é encerrado")
  func timeout() async throws {
    let fake = try FakeClaude(.hangs)
    let started = ContinuousClock.now

    await #expect(throws: OrganizationFailure.timedOut) {
      try await fake.cli(timeout: .seconds(1)).reply(to: request)
    }

    #expect(ContinuousClock.now - started < .seconds(15))
    #expect(try await isGone(fake))
  }

  @Test("cancelar a tarefa encerra o processo")
  func cancellation() async throws {
    let fake = try FakeClaude(.hangs)
    let task = Task { try await fake.cli().reply(to: request) }
    try await waitForFile(fake.folder.appending(path: "pid"))

    task.cancel()

    await #expect(throws: CancellationError.self) { try await task.value }
    #expect(try await isGone(fake))
  }

  @Test("uma entrada grande, de uma reunião longa, passa inteira pela entrada padrão")
  func largeInput() async throws {
    let fake = try FakeClaude(.badReply)
    var large = request
    large.input = String(repeating: "1234567890 | ação\n", count: 20_000)

    _ = try await fake.cli().reply(to: large)

    #expect(try fake.recorded("entrada") == large.input)
  }

  @Test("o organizador de verdade, com o claude falso, devolve a reunião organizada")
  func organizerEndToEnd() async throws {
    let fake = try FakeClaude(.success)

    let organized = try await MeetingOrganizer(claude: fake.cli(), partCharacters: 110).organize(
      SyntheticMeeting.document())

    #expect(organized.summary == "Resumo do script.")
    #expect(organized.topics.flatMap(\.passages).count == 5)
  }

  @Test("conferir o login usa `claude auth status`, que não gasta o plano")
  func status() async throws {
    let logged = try FakeClaude(.success)
    let loggedOut = try FakeClaude(.success, loggedIn: false)
    let missing = ClaudeCLI(
      locator: ClaudeLocator(candidates: [URL(filePath: "/nao/existe/claude")], loginShell: nil))

    #expect(await logged.cli().status() == .ready)
    #expect(await loggedOut.cli().status() == .loggedOut)
    #expect(await missing.status() == .notFound)
    #expect(try logged.recorded("argumentos-auth") == "auth\nstatus\n--json\n")
    #expect(!FileManager.default.fileExists(atPath: logged.folder.appending(path: "entrada").path))
  }

  @Test("sem candidato conhecido, o claude é procurado num shell de login")
  func loginShell() async throws {
    let fake = try FakeClaude(.success)
    // Um "shell" que, como o `.zprofile` de alguém, escreve uma saudação antes da resposta.
    let shell = fake.folder.appending(path: "shell")
    try "#!/bin/bash\necho 'bem-vindo'\necho '\(fake.executable.path)'\n"
      .write(to: shell, atomically: true, encoding: .utf8)
    try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: shell.path)

    let found = await ClaudeLocator(candidates: [], loginShell: shell).locate()

    #expect(found?.path == fake.executable.path)
  }

  @Test("os candidatos conhecidos cobrem os instaladores do Claude Code")
  func knownPlaces() {
    let paths = ClaudeLocator.knownPlaces(home: URL(filePath: "/Users/alguem")).map(\.path)

    #expect(paths.first == "/Users/alguem/.local/bin/claude")
    #expect(paths.contains("/Users/alguem/.claude/local/claude"))
    #expect(paths.contains("/opt/homebrew/bin/claude"))
    #expect(paths.contains("/usr/local/bin/claude"))
  }

  private func waitForFile(_ url: URL) async throws {
    for _ in 0..<500 {
      if (try? Data(contentsOf: url))?.isEmpty == false { return }
      try await Task.sleep(for: .milliseconds(10))
    }
    Issue.record("o claude falso não começou")
  }

  /// Se o processo do script já saiu.
  private func isGone(_ fake: FakeClaude) async throws -> Bool {
    let pid = try #require(Int32(fake.recorded("pid").trimmingCharacters(in: .newlines)))
    for _ in 0..<300 {
      if kill(pid, 0) != 0 { return true }
      try await Task.sleep(for: .milliseconds(10))
    }
    return false
  }
}
