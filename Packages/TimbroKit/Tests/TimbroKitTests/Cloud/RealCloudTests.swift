import Foundation
import Testing

@testable import TimbroKit

/// A AssemblyAI de verdade, só com áudio sintético. **Gasta o saldo da conta** (centavos), e por
/// isso só roda quando pedida (veja `docs/evidencias/34/verificar-real.sh`, que gera o áudio com o
/// `say`, sem tocar som):
///
///     TIMBRO_REAL_CLOUD=<pasta de saída> \
///     TIMBRO_REAL_CLOUD_AUDIO=<pasta com microphone.caf e meeting.caf sintéticos> \
///       swift test --package-path Packages/TimbroKit --filter RealCloudTests
///
/// A chave vem de `ASSEMBLYAI_API_KEY` ou, sem ela, do item que o Timbro guarda no Keychain (o macOS
/// pode pedir permissão). Nunca é impressa. `TIMBRO_REAL_CLOUD_REGION` (`eu` ou `us`) e
/// `TIMBRO_REAL_CLOUD_MODEL` trocam a região e o modelo. O que foi pedido é apagado no serviço no
/// fim, mesmo quando a prova falha.
@Suite("Nuvem de verdade (opcional)")
struct RealCloudTests {
  private static var environment: [String: String] { ProcessInfo.processInfo.environment }

  private static let tracks: [(role: TrackRole, file: String)] = [
    (.microphone, "microphone.caf"), (.remote, "meeting.caf"),
  ]
  private static let terms = ["Timbro", "Markdown", "Marina Albuquerque"]

  @Test(
    "confere a chave, transcreve as duas faixas sintéticas e apaga no serviço",
    .enabled(if: ProcessInfo.processInfo.environment["TIMBRO_REAL_CLOUD"] != nil))
  func transcribesSyntheticTracks() async throws {
    let out = URL(
      filePath: try #require(Self.environment["TIMBRO_REAL_CLOUD"]), directoryHint: .isDirectory)
    let audio = URL(
      filePath: try #require(
        Self.environment["TIMBRO_REAL_CLOUD_AUDIO"],
        "defina TIMBRO_REAL_CLOUD_AUDIO com as faixas sintéticas"),
      directoryHint: .isDirectory)
    let work = FileManager.default.temporaryDirectory.appending(path: "nuvem-real-\(UUID())")
    defer { try? FileManager.default.removeItem(at: work) }
    for folder in [out, work] {
      try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }
    let settings = CloudSettings(
      region: Self.environment["TIMBRO_REAL_CLOUD_REGION"].flatMap(CloudRegion.init(rawValue:))
        ?? CloudSettings.defaultRegion,
      model: Self.environment["TIMBRO_REAL_CLOUD_MODEL"] ?? CloudSettings.defaultModel)
    let key = try #require(
      try Self.key(),
      "sem chave: salve em Configurações › Transcrição ou defina ASSEMBLYAI_API_KEY")
    let client = AssemblyAI(key: key, settings: settings)

    var report = ["Serviço: AssemblyAI, região \(settings.region.rawValue), \(settings.model)"]
    var requests: [String] = []
    var failure: (any Error)?
    var seconds = 0.0
    do {
      try await client.checkAccess()
      report.append("Chave: aceita (consulta sem áudio).")
      for track in Self.tracks {
        let source = audio.appending(path: track.file)
        let compressed = work.appending(path: CloudAudio.fileName(for: track.role))
        var clock = ContinuousClock.now
        try await CloudAudio.compress(source, to: compressed)
        let duration = TrackFileProbe.duration(of: source)
        try #require(duration > 0, "faixa ausente ou vazia: \(track.file)")
        seconds += duration
        let size = try #require(try compressed.resourceValues(forKeys: [.fileSizeKey]).fileSize)
        report.append(
          "\(track.role.rawValue): \(Self.number(duration)) s, \(size / 1_000) KB em AAC, "
            + "compactada em \(Self.elapsed(since: clock)) s")
        clock = .now
        let upload = try await client.upload(compressed)
        report.append("  enviada em \(Self.elapsed(since: clock)) s")
        let separates = track.role == .remote
        clock = .now
        let request = try await client.submit(
          upload, job: CloudJob(language: "pt-BR", separatesVoices: separates, terms: Self.terms))
        requests.append(request)
        let transcript = try await Self.wait(for: request, with: client)
        report.append(
          "  pronta em \(Self.elapsed(since: clock)) s, \(transcript.segments.count) trechos, "
            + "\(Set(transcript.turns.map(\.group)).count) vozes")
        try Self.write(transcript, to: out.appending(path: "\(track.role.rawValue).txt"))
        #expect(!transcript.segments.isEmpty)
        #expect(separates ? !transcript.turns.isEmpty : transcript.turns.isEmpty)
      }
    } catch {
      failure = error
      report.append("Falhou: \((error as? CloudError)?.logCode ?? "erro")")
    }
    // O que foi pedido sai do serviço, com ou sem sucesso.
    for request in requests {
      do {
        try await client.delete(request)
        report.append("Apagada no serviço.")
      } catch {
        report.append("NÃO apagada: apague o pedido \(request) no painel da AssemblyAI.")
        failure = failure ?? error
      }
    }
    report.append(
      "Custo estimado pela tabela do universal-2 (US$ 0,15/h, +0,02 de vozes, +0,05 de termos): "
        + "US$ \(String(format: "%.4f", seconds / 3_600 * 0.22))")
    try (report.joined(separator: "\n") + "\n").write(
      to: out.appending(path: "relatorio.txt"), atomically: true, encoding: .utf8)
    if let failure { throw failure }
  }

  /// Consulta o pedido de 3 em 3 segundos, por até 10 minutos.
  private static func wait(for request: String, with client: AssemblyAI) async throws
    -> CloudTranscript
  {
    let deadline = ContinuousClock.now + .seconds(600)
    while ContinuousClock.now < deadline {
      if case .completed(let transcript) = try await client.status(of: request) {
        return transcript
      }
      try await Task.sleep(for: .seconds(3))
    }
    throw CloudError.timedOut
  }

  private static func write(_ transcript: CloudTranscript, to file: URL) throws {
    let lines = transcript.segments.map { segment in
      let voice =
        transcript.turns.first { $0.start <= segment.start && segment.start < $0.end }?.group ?? ""
      return "\(number(segment.start))–\(number(segment.end)) \(voice) \(segment.text)"
    }
    try (lines.joined(separator: "\n") + "\n").write(to: file, atomically: true, encoding: .utf8)
  }

  private static func key() throws -> String? {
    let fromEnvironment = environment["ASSEMBLYAI_API_KEY"]?
      .trimmingCharacters(in: .whitespacesAndNewlines)
    if let fromEnvironment, !fromEnvironment.isEmpty { return fromEnvironment }
    return try AssemblyAI.keychainVault().read()
  }

  private static func number(_ value: Double) -> String { String(format: "%.1f", value) }

  private static func elapsed(since start: ContinuousClock.Instant) -> String {
    number((ContinuousClock.now - start) / .seconds(1))
  }
}
