import Foundation

/// `manifesto.json`: o que a pasta da sessão precisa dizer para ser retomada. É regravado a cada
/// transição de estado.
struct SessionManifest: Codable, Equatable {
  /// O estado de uma sessão salva cuja pasta a pessoa pediu para guardar (**Manter áudio**). A
  /// retenção de 7 dias não a toca.
  static let keptState = "kept"

  var schema = 1
  var id: UUID
  /// O `kind` do estado: recording, paused, processing, saved, exportPending ou failed. `kept`
  /// depois de fechar uma sessão salva com **Manter áudio**.
  var state: String
  var step: String?
  var startedAt: Date
  var endedAt: Date?
  /// Segundos de linha do tempo, sem pausas.
  var duration: TimeInterval?
  /// Papel da faixa para o nome do arquivo na pasta da sessão.
  var tracks: [String: String]
  var microphoneUID: String?
  /// A origem da faixa remota, quando há uma.
  var sourceApp: SourceApp?
  /// Como o áudio da origem foi capturado.
  var captureMethod: CaptureMethod?
  /// As instruções do modo Local como estavam ao iniciar (especificação, seção 7). Quem retoma a
  /// sessão depois de uma queda processa com elas, não com as preferências de agora.
  var instructions: LocalInstructions?
  /// **Transcrever na nuvem** como estava ao iniciar: o serviço, a região e o modelo, ou `nil` com
  /// ela desligada (ticket 34).
  var cloud: CloudSettings?
  /// Todo silêncio inserido numa faixa a partir de 100 ms (especificação, seção 6). Só depois de
  /// encerrar se sabe.
  var gaps: [Gap]?
  /// As pausas, na ordem. A última fica sem `duration` enquanto dura.
  var pauses: [Pause]?
  /// Por que a gravação acabou antes de a pessoa encerrar: `diskFull`.
  var endReason: String?
  /// Nome do `.md` exportado, sem a pasta.
  var exportedFile: String?
  var version: Int?
  /// Qual etapa falhou: capture, storage, transcription ou export.
  var failure: String?
  /// A **Transcrever de novo** pedida e ainda não concluída (ticket 43).
  var retranscription: RetranscriptionRequest?
  var updatedAt: Date

  /// Como o motor deve ouvir o que está nesta pasta agora: as instruções congeladas ou, numa nova
  /// transcrição em andamento, elas com o motor pedido.
  var processingInstructions: LocalInstructions? {
    instructions.map { retranscription?.applied(to: $0) ?? $0 }
  }

  struct Pause: Codable, Equatable {
    /// Onde a pausa começou, em segundos da linha do tempo (sem as pausas anteriores).
    var start: TimeInterval
    /// Quanto durou, em segundos de relógio. `nil` enquanto dura.
    var duration: TimeInterval?
    /// `user` ou `systemSleep`.
    var reason: String
  }

  struct Gap: Codable, Equatable {
    /// "microphone" ou "remote", como em `tracks`.
    var track: String
    var kind: TrackGap.Kind
    /// Segundos da linha do tempo.
    var start: TimeInterval
    var duration: TimeInterval
  }

  /// Marca como guardada (**Manter áudio**) uma sessão que já não está aberta.
  static func markKept(in folder: URL) {
    let url = folder.appending(path: "manifesto.json")
    guard var manifest = try? read(from: url) else { return }
    manifest.state = keptState
    try? manifest.write(to: url)
  }

  static func read(from url: URL) throws -> SessionManifest {
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    return try decoder.decode(SessionManifest.self, from: Data(contentsOf: url))
  }

  func write(to url: URL) throws {
    let encoder = JSONEncoder()
    encoder.dateEncodingStrategy = .iso8601
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    try encoder.encode(self).write(to: url, options: .atomic)
  }
}
