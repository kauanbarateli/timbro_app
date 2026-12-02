import Foundation
import Testing

@testable import TimbroKit

private let now = Date(timeIntervalSince1970: 1_796_144_602)  // 2026-12-01 14:03:22 em São Paulo
private let day: TimeInterval = 24 * 60 * 60

/// Uma pasta das sessões, própria de cada teste, com sessões escritas à mão.
private final class Shelf {
  let root: URL
  init() throws {
    root = FileManager.default.temporaryDirectory.appending(
      path: "timbro-estante-\(UUID().uuidString)", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
  }
  deinit { try? FileManager.default.removeItem(at: root) }

  var store: SessionStore { SessionStore(root: root) }

  @discardableResult
  func add(
    state: String, failure: String? = nil, touched: Date, id: UUID = UUID(),
    files: [String] = []
  ) throws -> UUID {
    let folder = root.appending(path: id.uuidString.lowercased(), directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    var manifest = SessionManifest(
      id: id, state: state, startedAt: touched.addingTimeInterval(-600),
      tracks: ["microphone": "microfone.caf"], updatedAt: touched)
    manifest.failure = failure
    try manifest.write(to: folder.appending(path: "manifesto.json"))
    for file in files { try Data().write(to: folder.appending(path: file)) }
    return id
  }

  func exists(_ id: UUID) -> Bool {
    FileManager.default.fileExists(
      atPath: root.appending(path: id.uuidString.lowercased()).path)
  }
}

@Suite("Pasta das sessões: o que há nela e a retenção")
struct SessionStoreTests {
  // MARK: Listar

  @Test("lista cada pasta com nome de UUID, a mais recente primeiro, e ignora o resto")
  func listsSessionsNewestFirst() throws {
    let shelf = try Shelf()
    let older = try shelf.add(state: "saved", touched: now.addingTimeInterval(-3 * day))
    let newer = try shelf.add(state: "recording", touched: now.addingTimeInterval(-1 * day))
    try FileManager.default.createDirectory(
      at: shelf.root.appending(path: "nao-e-uma-sessao"), withIntermediateDirectories: true)
    try Data().write(to: shelf.root.appending(path: ".DS_Store"))

    #expect(shelf.store.sessions().map(\.id) == [newer, older])
  }

  @Test("uma pasta das sessões que não existe é uma lista vazia")
  func missingRootIsEmpty() {
    let store = SessionStore(root: FileManager.default.temporaryDirectory.appending(path: "nada"))
    #expect(store.sessions().isEmpty)
  }

  // MARK: O que fazer com cada uma

  @Test("gravando, pausada ou processando quando o app caiu: interrompida")
  func midRecordingIsInterrupted() throws {
    let shelf = try Shelf()
    for state in ["recording", "paused", "processing"] {
      try shelf.add(state: state, touched: now)
    }
    #expect(shelf.store.sessions().allSatisfy { $0.fate == .interrupted })
  }

  @Test(
    "falha de transcrição ou de exportação também oferece o processamento; falha de captura não")
  func recoverableFailuresAreOffered() throws {
    let shelf = try Shelf()
    let transcription = try shelf.add(state: "failed", failure: "transcription", touched: now)
    let export = try shelf.add(state: "failed", failure: "export", touched: now)
    let capture = try shelf.add(state: "failed", failure: "capture", touched: now)

    let fates = Dictionary(uniqueKeysWithValues: shelf.store.sessions().map { ($0.id, $0.fate) })
    #expect(fates[transcription] == .interrupted)
    #expect(fates[export] == .interrupted)
    #expect(fates[capture] == .finished)
  }

  @Test(
    "exportação pendente com o documento processado tenta exportar de novo; sem ele, reprocessa")
  func exportPendingNeedsTheDocument() throws {
    let shelf = try Shelf()
    let withDocument = try shelf.add(
      state: "exportPending", touched: now, files: ["documento.json"])
    let without = try shelf.add(state: "exportPending", touched: now)

    let fates = Dictionary(uniqueKeysWithValues: shelf.store.sessions().map { ($0.id, $0.fate) })
    #expect(fates[withDocument] == .exportPending)
    #expect(fates[without] == .interrupted)
  }

  @Test("salva, guardada ou ilegível não pedem nada ao abrir")
  func finishedAndUnreadable() throws {
    let shelf = try Shelf()
    let saved = try shelf.add(state: "saved", touched: now)
    let kept = try shelf.add(state: "kept", touched: now)
    let broken = UUID()
    let folder = shelf.root.appending(path: broken.uuidString.lowercased())
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    try "{ não é json".write(
      to: folder.appending(path: "manifesto.json"), atomically: true, encoding: .utf8)

    let fates = Dictionary(uniqueKeysWithValues: shelf.store.sessions().map { ($0.id, $0.fate) })
    #expect(fates[saved] == .finished)
    #expect(fates[kept] == .finished)
    #expect(fates[broken] == .unreadable)
  }

  // MARK: Retenção

  @Test("passados 7 dias, a sessão pendente é apagada; antes disso, fica")
  func expiresAfterSevenDays() throws {
    let shelf = try Shelf()
    let old = try shelf.add(state: "recording", touched: now.addingTimeInterval(-7 * day - 60))
    let fresh = try shelf.add(state: "recording", touched: now.addingTimeInterval(-6 * day))

    let removed = shelf.store.removeExpired(at: now)

    #expect(removed.map(\.id) == [old])
    #expect(!shelf.exists(old))
    #expect(shelf.exists(fresh))
  }

  @Test("o prazo vale para todo estado pendente: exportação, revisão aberta e falha")
  func expiryCoversEveryPendingState() throws {
    let shelf = try Shelf()
    let touched = now.addingTimeInterval(-8 * day)
    for state in ["paused", "processing", "exportPending", "saved", "failed"] {
      try shelf.add(state: state, touched: touched)
    }

    #expect(shelf.store.removeExpired(at: now).count == 5)
    #expect(shelf.store.sessions().isEmpty)
  }

  @Test("a sessão guardada com Manter áudio nunca vence")
  func keptSessionsNeverExpire() throws {
    let shelf = try Shelf()
    let kept = try shelf.add(state: "kept", touched: now.addingTimeInterval(-90 * day))

    #expect(shelf.store.removeExpired(at: now).isEmpty)
    #expect(shelf.exists(kept))
  }

  @Test("sem manifesto legível, o prazo conta da data da pasta")
  func unreadableManifestUsesTheFolderDate() throws {
    let shelf = try Shelf()
    let id = UUID()
    let folder = shelf.root.appending(path: id.uuidString.lowercased())
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    try FileManager.default.setAttributes(
      [.modificationDate: now.addingTimeInterval(-10 * day)], ofItemAtPath: folder.path)

    #expect(shelf.store.removeExpired(at: now).map(\.id) == [id])
  }

  @Test("o prazo é configurável")
  func lifetimeIsConfigurable() throws {
    let shelf = try Shelf()
    let id = try shelf.add(state: "recording", touched: now.addingTimeInterval(-2 * day))
    var store = shelf.store
    store.lifetime = 1 * day

    #expect(store.expired(at: now).map(\.id) == [id])
  }

  // MARK: Textos

  @Test("o aviso da retenção diz quantas gravações foram apagadas")
  func retentionNoticeText() {
    #expect(
      RetentionNotice.message(removed: 1)
        == "Apaguei 1 gravação que estava guardada havia mais de 7 dias.")
    #expect(
      RetentionNotice.message(removed: 3)
        == "Apaguei 3 gravações que estavam guardadas havia mais de 7 dias.")
  }

  @Test("o resumo da gravação interrompida diz quando foi e quanto sobrou")
  func recoverySummaryText() {
    let summary = RecoverySummary(
      sessionID: UUID(), startedAt: now, recordedDuration: 12 * 60 + 40, sourceName: "Firefox")
    #expect(
      summary.message(timeZone: TimeZone(identifier: "America/Sao_Paulo")!)
        == "O Timbro fechou durante a gravação de 01/12, às 14h03. Há 12 min de áudio para processar."
    )
    #expect(RecoverySummary.spoken(duration: 20) == "menos de 1 min")
    #expect(RecoverySummary.spoken(duration: 3_900) == "1 h 05 min")
  }
}
