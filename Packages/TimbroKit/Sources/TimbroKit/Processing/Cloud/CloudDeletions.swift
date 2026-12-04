import Foundation

/// `nuvem-exclusoes.json`, junto das pastas de sessão: os pedidos que ainda faltam apagar no serviço
/// (ticket 34). Um pedido entra quando é criado e sai quando o serviço confirma a exclusão. Apaga o
/// que já foi baixado ou abandonado e o de uma sessão que sumiu (descartada ou vencida); o que não
/// deu para apagar fica para a próxima vez.
actor CloudDeletions {
  static let fileName = "nuvem-exclusoes.json"
  /// Passado isto, o serviço já apagou por conta própria (a retenção dele), e a nota sai.
  static let lifetime: TimeInterval = 35 * 24 * 60 * 60

  struct Entry: Codable, Equatable, Sendable {
    var request: String
    var settings: CloudSettings
    var session: UUID
    var createdAt: Date
    /// O resultado não interessa mais: já foi baixado, ou a reunião saiu sem ele.
    var isDone: Bool
  }

  typealias MakeTranscriber = @Sendable (CloudSettings) throws -> any CloudTranscriber

  private let root: URL
  private let now: @Sendable () -> Date
  /// Uma varredura de cada vez: a seguinte espera a anterior.
  private var sweeping: Task<Void, Never>?
  /// O que o serviço já confirmou nesta abertura: o registro de uma pasta pode trazer de volta um
  /// pedido que a varredura acabou de apagar.
  private var deleted: Set<String> = []

  init(root: URL, now: @escaping @Sendable () -> Date = { Date() }) {
    self.root = root
    self.now = now
  }

  private var file: URL { root.appending(path: Self.fileName) }

  func entries() -> [Entry] {
    guard let data = try? Data(contentsOf: file) else { return [] }
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    return (try? decoder.decode([Entry].self, from: data)) ?? []
  }

  /// Um pedido foi criado no serviço.
  func add(_ request: String, settings: CloudSettings, session: UUID) {
    var entries = entries()
    guard !entries.contains(where: { $0.request == request }) else { return }
    entries.append(
      Entry(
        request: request, settings: settings, session: session, createdAt: now(), isDone: false))
    save(entries)
  }

  /// O resultado não interessa mais: pode apagar.
  func markDone(_ request: String, settings: CloudSettings, session: UUID) {
    guard !deleted.contains(request) else { return }
    var entries = entries()
    if let index = entries.firstIndex(where: { $0.request == request }) {
      entries[index].isDone = true
    } else {
      entries.append(
        Entry(
          request: request, settings: settings, session: session, createdAt: now(), isDone: true))
    }
    save(entries)
  }

  /// O documento da sessão saiu, com ou sem a nuvem: tudo o que ela pediu pode ser apagado.
  /// `recorded` são os pedidos do registro da pasta, mesmo que a nota deles tenha se perdido.
  func finish(session: UUID, recorded: [(request: String, settings: CloudSettings)]) {
    for item in recorded {
      markDone(item.request, settings: item.settings, session: session)
    }
    var entries = entries()
    for index in entries.indices where entries[index].session == session {
      entries[index].isDone = true
    }
    save(entries)
  }

  /// Apaga no serviço o que está pronto para apagar. Sem nada pendente, nem lê a chave.
  func sweep(using make: @escaping MakeTranscriber) async {
    let previous = sweeping
    let task = Task {
      await previous?.value
      await self.performSweep(using: make)
    }
    sweeping = task
    await task.value
  }

  private func performSweep(using make: MakeTranscriber) async {
    let expiry = now().addingTimeInterval(-Self.lifetime)
    let current = entries()
    let kept = current.filter { $0.createdAt > expiry }
    if kept.count < current.count { save(kept) }
    var services: [(CloudSettings, any CloudTranscriber)] = []
    for entry in kept where entry.isDone || !sessionExists(entry.session) {
      let service: any CloudTranscriber
      if let ready = services.first(where: { $0.0 == entry.settings })?.1 {
        service = ready
      } else {
        do {
          service = try make(entry.settings)
        } catch {
          // Sem chave, não há como apagar agora. Fica para depois.
          Log.session.notice(
            "Nuvem: exclusão adiada (\(CloudError.from(error).logCode, privacy: .public))")
          continue
        }
        services.append((entry.settings, service))
      }
      do {
        try await service.delete(entry.request)
        forget(entry.request)
        Log.session.notice("Nuvem: transcrição apagada no serviço")
      } catch {
        Log.session.notice(
          "Nuvem: exclusão falhou (\(CloudError.from(error).logCode, privacy: .public))")
      }
    }
  }

  private func sessionExists(_ id: UUID) -> Bool {
    FileManager.default.fileExists(atPath: root.appending(path: id.uuidString.lowercased()).path)
  }

  private func forget(_ request: String) {
    deleted.insert(request)
    save(entries().filter { $0.request != request })
  }

  private func save(_ entries: [Entry]) {
    do {
      if entries.isEmpty {
        if FileManager.default.fileExists(atPath: file.path) {
          try FileManager.default.removeItem(at: file)
        }
        return
      }
      try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
      let encoder = JSONEncoder()
      encoder.dateEncodingStrategy = .iso8601
      encoder.outputFormatting = [.sortedKeys]
      try encoder.encode(entries).write(to: file, options: .atomic)
    } catch {
      Log.session.error("Exclusões da nuvem: \(error.localizedDescription, privacy: .private)")
    }
  }
}
