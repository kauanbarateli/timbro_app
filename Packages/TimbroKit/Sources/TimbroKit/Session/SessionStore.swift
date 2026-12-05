import Foundation

/// Uma pasta de sessão no disco, como o app a encontra ao abrir: o que o manifesto diz dela e
/// quando ela foi mexida pela última vez.
struct StoredSession: Equatable, Sendable {
  let id: UUID
  let folder: URL
  /// `nil` se o manifesto falta ou não dá para ler.
  let manifest: SessionManifest?
  /// A última vez que a sessão escreveu na pasta (`updatedAt` do manifesto, ou a data da pasta se
  /// o manifesto não vale). `nil` se nem isso se sabe.
  let touchedAt: Date?

  /// O que o app faz com a sessão ao abrir.
  enum Fate: Equatable, Sendable {
    /// A gravação ou o processamento parou no meio: **Processar o que foi gravado** ou
    /// **Descartar**.
    case interrupted
    /// O texto estava pronto, mas a pasta de destino não estava disponível: tenta exportar de novo.
    case exportPending
    /// Salva (com a revisão aberta) ou guardada com **Manter áudio**. Não pede nada ao abrir.
    case finished
    /// Sem manifesto legível: não dá para retomar. Só a retenção apaga.
    case unreadable
  }

  var fate: Fate {
    guard let manifest else { return .unreadable }
    switch manifest.state {
    case "recording", "paused", "processing":
      return .interrupted
    case "failed":
      // Falha de transcrição ou de exportação deixa as faixas guardadas, para **Tentar
      // novamente**. Ao reabrir, vira a mesma oferta da sessão interrompida.
      return ["transcription", "export"].contains(manifest.failure ?? "") ? .interrupted : .finished
    case "exportPending":
      // Sem o documento já processado não há o que exportar: reprocessa.
      return hasFile("documento.json") ? .exportPending : .interrupted
    default:
      return .finished
    }
  }

  /// A sessão que a pessoa pediu para guardar (**Manter áudio**) nunca vence.
  var isKept: Bool { manifest?.state == SessionManifest.keptState }

  func hasFile(_ name: String) -> Bool {
    FileManager.default.fileExists(atPath: folder.appending(path: name).path)
  }
}

/// A pasta das sessões (`~/Library/Application Support/Timbro/Sessoes`): lista o que há nela e
/// aplica a retenção da D16.
struct SessionStore: Sendable {
  /// Sessões interrompidas, com exportação pendente ou com revisão aberta ficam até 7 dias.
  static let pendingLifetime: TimeInterval = 7 * 24 * 60 * 60

  let root: URL
  var lifetime: TimeInterval = pendingLifetime

  /// Toda pasta com nome de UUID, a mais recente primeiro.
  func sessions() -> [StoredSession] {
    let entries =
      (try? FileManager.default.contentsOfDirectory(
        at: root, includingPropertiesForKeys: [.contentModificationDateKey, .isDirectoryKey]))
      ?? []
    return entries.compactMap { folder -> StoredSession? in
      guard let id = UUID(uuidString: folder.lastPathComponent),
        (try? folder.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true
      else { return nil }
      let manifest = try? SessionManifest.read(from: folder.appending(path: "manifesto.json"))
      let touched =
        manifest?.updatedAt
        ?? (try? folder.resourceValues(forKeys: [.contentModificationDateKey]))?
        .contentModificationDate
      return StoredSession(id: id, folder: folder, manifest: manifest, touchedAt: touched)
    }
    .sorted { ($0.touchedAt ?? .distantPast) > ($1.touchedAt ?? .distantPast) }
  }

  /// As sessões que passaram do prazo, sem as guardadas com **Manter áudio**.
  func expired(at now: Date) -> [StoredSession] {
    sessions().filter { session in
      guard !session.isKept, let touched = session.touchedAt else { return false }
      return now.timeIntervalSince(touched) > lifetime
    }
  }

  /// Apaga as vencidas e devolve quais.
  @discardableResult
  func removeExpired(at now: Date) -> [StoredSession] {
    let stale = expired(at: now)
    for session in stale {
      do {
        try FileManager.default.removeItem(at: session.folder)
      } catch {
        Log.session.error(
          "Retenção: \(error.localizedDescription, privacy: .private)")
      }
    }
    return stale.filter { !FileManager.default.fileExists(atPath: $0.folder.path) }
  }
}

/// O aviso de que a retenção apagou sessões antigas, ao abrir o app.
public enum RetentionNotice {
  public static func message(removed count: Int) -> String {
    count == 1
      ? "Apaguei 1 gravação que estava guardada havia mais de 7 dias."
      : "Apaguei \(count) gravações que estavam guardadas havia mais de 7 dias."
  }
}

/// O que sobrou de uma gravação interrompida, para o painel **Gravação interrompida** dizer do
/// que se trata.
public struct RecoverySummary: Equatable, Sendable {
  public let sessionID: UUID
  public let startedAt: Date
  /// Segundos de áudio que sobraram: o da faixa mais longa.
  public let recordedDuration: TimeInterval
  /// O app da faixa remota, ou `nil` se a gravação era só do microfone.
  public let sourceName: String?
  /// Quando o que parou foi uma **Transcrever de novo** (ticket 43), o motor dela: a transcrição
  /// anterior continua salva. `nil` numa gravação interrompida.
  public let retranscription: String?

  public init(
    sessionID: UUID, startedAt: Date, recordedDuration: TimeInterval, sourceName: String?,
    retranscription: String? = nil
  ) {
    self.sessionID = sessionID
    self.startedAt = startedAt
    self.recordedDuration = recordedDuration
    self.sourceName = sourceName
    self.retranscription = retranscription
  }

  /// "O Timbro fechou durante a gravação de 02/12, às 14h03. Há 12 min de áudio para processar."
  public func message(timeZone: TimeZone = .current) -> String {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "pt_BR")
    formatter.timeZone = timeZone
    formatter.dateFormat = "dd/MM, 'às' HH'h'mm"
    if let retranscription {
      return
        "O Timbro fechou enquanto transcrevia de novo (\(retranscription)) a reunião de "
        + "\(formatter.string(from: startedAt)). A transcrição anterior continua salva."
    }
    return
      "O Timbro fechou durante a gravação de \(formatter.string(from: startedAt)). "
      + "Há \(Self.spoken(duration: recordedDuration)) de áudio para processar."
  }

  /// "menos de 1 min", "12 min", "1 h 05 min".
  static func spoken(duration: TimeInterval) -> String {
    let minutes = Int(duration) / 60
    switch minutes {
    case 0: return "menos de 1 min"
    case 1..<60: return "\(minutes) min"
    default: return String(format: "%d h %02d min", minutes / 60, minutes % 60)
    }
  }
}
