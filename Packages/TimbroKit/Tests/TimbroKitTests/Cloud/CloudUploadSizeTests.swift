import Foundation
import Testing

@testable import TimbroKit

/// Quanto sobe de uma reunião longa (ticket 34): duas faixas sintéticas passam pelo caminho de
/// verdade, compactação e envio, até a AssemblyAI falsa, e o relatório anota o tamanho de cada
/// envio. Sem rede. As faixas ficam fora do git:
///
///     TIMBRO_CLOUD_SIZE_AUDIO=<pasta com microphone.caf e meeting.caf sintéticos> \
///     TIMBRO_CLOUD_SIZE_OUT=<arquivo do relatório> \
///       swift test --package-path Packages/TimbroKit --filter CloudUploadSizeTests
@Suite("Tamanho do envio (opcional)")
struct CloudUploadSizeTests {
  private static var environment: [String: String] { ProcessInfo.processInfo.environment }

  @Test(
    "mede o que sobe das duas faixas",
    .enabled(if: ProcessInfo.processInfo.environment["TIMBRO_CLOUD_SIZE_AUDIO"] != nil))
  func measuresUpload() async throws {
    let audio = URL(
      filePath: try #require(Self.environment["TIMBRO_CLOUD_SIZE_AUDIO"]),
      directoryHint: .isDirectory)
    let report = URL(
      filePath: try #require(
        Self.environment["TIMBRO_CLOUD_SIZE_OUT"], "defina TIMBRO_CLOUD_SIZE_OUT"))
    let work = FileManager.default.temporaryDirectory.appending(path: "nuvem-tamanho-\(UUID())")
    try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: work) }

    var lines: [String] = []
    var tracks: [CloudRun.Track] = []
    var sizes: [Int] = []
    var original = 0
    for (role, name) in [(TrackRole.microphone, "microphone.caf"), (.remote, "meeting.caf")] {
      let source = audio.appending(path: name)
      let duration = TrackFileProbe.duration(of: source)
      try #require(duration > 0, "faixa ausente ou vazia: \(name)")
      let compressed = work.appending(path: "medida-\(CloudAudio.fileName(for: role))")
      let started = ContinuousClock.now
      try await CloudAudio.compress(source, to: compressed)
      let seconds = (ContinuousClock.now - started) / .seconds(1)
      let size = try Self.size(of: compressed)
      let before = try Self.size(of: source)
      sizes.append(size)
      original += before
      lines.append(
        "\(role.rawValue): \(Self.number(duration / 60)) min, \(Self.megabytes(before)) em CAF, "
          + "\(Self.megabytes(size)) em AAC (\(Int(Double(size) * 8 / duration / 1_000)) kbps), "
          + "compactada em \(Self.number(seconds)) s")
      tracks.append(CloudRun.Track(role: role, url: source, duration: duration, hasSound: true))
    }

    let fake = FakeAssemblyAI(.ok, pendingPolls: 0)
    var limits = CloudLimits()
    limits.pollInterval = .milliseconds(10)
    let deletions = CloudDeletions(root: work)
    let configuration = CloudConfiguration(
      settings: { CloudSettings() }, makeTranscriber: { _ in fake.client() }, limits: limits)
    let run = CloudRun(
      session: UUID(), folder: work, settings: CloudSettings(), language: "pt-BR", terms: [],
      tracks: tracks, configuration: configuration, deletions: deletions)
    _ = try await run.run().get()

    let uploaded = fake.uploads.map(\.count).sorted()
    #expect(uploaded == sizes.sorted())
    lines.append(
      "Envio: \(fake.uploads.count) arquivos, \(Self.megabytes(uploaded.reduce(0, +))) ao todo, "
        + "contra \(Self.megabytes(original)) das faixas originais.")
    try (lines.joined(separator: "\n") + "\n").write(to: report, atomically: true, encoding: .utf8)
  }

  private static func size(of file: URL) throws -> Int {
    // A faixa pode ser um atalho para o arquivo fora do repositório.
    try #require(
      try file.resolvingSymlinksInPath().resourceValues(forKeys: [.fileSizeKey]).fileSize)
  }

  private static func number(_ value: Double) -> String { String(format: "%.1f", value) }

  private static func megabytes(_ bytes: Int) -> String {
    "\(String(format: "%.1f", Double(bytes) / 1_000_000)) MB"
  }
}
