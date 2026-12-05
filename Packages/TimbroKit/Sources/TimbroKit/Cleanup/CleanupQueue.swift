import Foundation

/// Uma reunião salva a limpar: o documento e o que a pasta da sessão guarda dela.
struct CleanupJob: Equatable, Sendable {
  let sessionID: UUID
  let folder: URL
  let document: SessionDocument
  /// As instruções congeladas da sessão: o idioma, os termos e o formato do Markdown.
  let instructions: LocalInstructions
}

/// Como terminou a vez de uma reunião.
enum CleanupEnd {
  /// O documento com o texto limpo, já gravado. `export` é o `.md` novo, ou nulo quando nada
  /// mudou; `kept`, as falas recusadas pela conferência.
  case cleaned(SessionDocument, export: ExportResult?, kept: Int)
  case failed(CleanupFailure)
}

/// A fila da limpeza no Mac: uma reunião de cada vez, fala por fala. Anota o andamento em
/// `limpeza.json`, grava o documento com o texto limpo e a próxima versão do `.md`. O que fazer
/// com a sessão depois é com a `Session`.
@MainActor
final class CleanupQueue {
  var onEnd: (@MainActor (CleanupJob, CleanupEnd) -> Void)?
  /// A porcentagem da vez mudou.
  var onProgress: (@MainActor (CleanupJob, Int) -> Void)?

  /// Depois destas falas seguidas sem resposta, o modelo é dado como falho.
  static let maximumFailuresInARow = 3

  private let model: any CleanupModel
  private let exporter: MarkdownExporter
  private let timeZone: TimeZone
  private var waiting: [CleanupJob] = []
  /// A da vez. `run` distingue duas vezes da mesma reunião: o que uma cancelada trouxer é jogado
  /// fora.
  private var current: (job: CleanupJob, run: Int, task: Task<Void, Never>)?
  private var runs = 0
  /// Enquanto outra reunião grava ou é processada, a limpeza espera: as duas disputariam o
  /// motor neural do Mac. O que já foi limpo fica anotado.
  var isPaused = false {
    didSet {
      guard isPaused != oldValue else { return }
      if isPaused, let running = current {
        running.task.cancel()
        current = nil
        waiting.insert(running.job, at: 0)
      } else {
        startNext()
      }
    }
  }

  init(model: any CleanupModel, exporter: MarkdownExporter, timeZone: TimeZone) {
    self.model = model
    self.exporter = exporter
    self.timeZone = timeZone
  }

  /// Se a reunião está sendo limpa ou esperando a vez.
  func contains(_ sessionID: UUID) -> Bool {
    current?.job.sessionID == sessionID || waiting.contains { $0.sessionID == sessionID }
  }

  /// Põe a reunião na fila, no lugar de um pedido anterior dela. O que o registro já tem de cada
  /// fala continua valendo.
  func submit(_ job: CleanupJob) {
    remove(job.sessionID)
    var record = CleanupRecord.read(in: job.folder) ?? CleanupRecord()
    record.stage = .pending
    record.failure = nil
    record.write(in: job.folder)
    waiting.append(job)
    startNext()
  }

  func cancel(_ sessionID: UUID) {
    remove(sessionID)
    startNext()
  }

  /// Ao fechar o app: o que estava pendente continua pendente.
  func cancelAll() {
    waiting = []
    current?.task.cancel()
    current = nil
  }

  private func remove(_ sessionID: UUID) {
    waiting.removeAll { $0.sessionID == sessionID }
    if current?.job.sessionID == sessionID {
      current?.task.cancel()
      current = nil
    }
  }

  private func startNext() {
    guard !isPaused, current == nil, !waiting.isEmpty else { return }
    let job = waiting.removeFirst()
    runs += 1
    let run = runs
    current = (job, run, Task { [weak self] in await self?.perform(job, run: run) })
  }

  private func perform(_ job: CleanupJob, run: Int) async {
    guard current?.run == run else { return }
    let availability = model.availability(for: job.instructions.locale)
    guard availability == .available else {
      return finish(job, run: run, .failed(.unavailable(availability)))
    }
    let names = job.document.speakers.map(\.displayName)
    let cleaner = TranscriptCleaner(model: model, vocabulary: job.instructions.vocabulary + names)
    var record = CleanupRecord.read(in: job.folder) ?? CleanupRecord()
    let utterances = job.document.utterances
    var failuresInARow = 0
    var percent = 0
    do {
      for (index, utterance) in utterances.enumerated() {
        let key = utterance.id.uuidString
        if record.utterances[key] == nil {
          let result = try await cleaner.clean(utterance.text)
          // Cancelada enquanto o modelo respondia: nada é escrito.
          guard current?.run == run else { return }
          record = CleanupRecord.read(in: job.folder) ?? record
          record.utterances[key] = result
          record.write(in: job.folder)
          failuresInARow = result.modelFailed ? failuresInARow + 1 : 0
          if failuresInARow >= Self.maximumFailuresInARow {
            return finish(job, run: run, .failed(.modelFailed))
          }
        }
        let now = (index + 1) * 100 / utterances.count
        if now != percent, now < 100 {
          percent = now
          onProgress?(job, percent)
        }
      }
    } catch is CancellationError {
      return
    } catch {
      Log.session.error("Limpeza: \(error.localizedDescription, privacy: .private)")
      return finish(job, run: run, .failed(.modelFailed))
    }
    apply(record, to: job, run: run)
  }

  /// Todas as falas vistas: grava o documento com o texto limpo e o `.md`.
  private func apply(_ record: CleanupRecord, to job: CleanupJob, run: Int) {
    var document = job.document
    var kept = 0
    var answered = 0
    var asked = 0
    for index in document.utterances.indices {
      guard let result = record.utterances[document.utterances[index].id.uuidString] else {
        continue
      }
      document.utterances[index].cleanedText = result.text
      if result.rejected > 0 || result.failed > 0 { kept += 1 }
      asked += result.chunks
      answered += result.chunks - result.failed
    }
    // Poucas falas, nenhuma respondida: o modelo falhou, mesmo sem três seguidas.
    guard asked == 0 || answered > 0 else {
      return finish(job, run: run, .failed(.modelFailed))
    }
    Session.persist(document, as: "documento.json", in: job.folder)
    guard document.utterances.contains(where: { $0.cleanedText != nil }) else {
      return finish(job, run: run, .cleaned(document, export: nil, kept: kept))
    }
    do {
      let result = try exporter.exportCleaned(
        document, sessionFolder: job.folder, timeZone: timeZone, format: job.instructions.format)
      finish(job, run: run, .cleaned(document, export: result, kept: kept))
    } catch {
      Log.session.error("Limpeza: \(String(describing: error), privacy: .private)")
      finish(job, run: run, .failed(.exportFailed))
    }
  }

  private func finish(_ job: CleanupJob, run: Int, _ end: CleanupEnd) {
    guard current?.run == run else { return }
    current = nil
    var record = CleanupRecord.read(in: job.folder) ?? CleanupRecord()
    // No log, só contagens e a categoria: nenhum texto.
    switch end {
    case .cleaned(let document, let export, let kept):
      record.stage = .done
      record.utterances = [:]
      let changed = document.utterances.filter { $0.cleanedText != nil }.count
      Log.session.notice(
        "Limpeza concluída: \(changed, privacy: .public) de \(document.utterances.count, privacy: .public) falas trocadas, \(kept, privacy: .public) mantidas pela conferência, \(export == nil ? "arquivo igual" : "arquivo novo", privacy: .public)"
      )
    case .failed(let failure):
      record.stage = .failed
      record.failure = failure
      Log.session.notice("Limpeza falhou: \(failure.logCode, privacy: .public)")
    }
    record.write(in: job.folder)
    onEnd?(job, end)
    startNext()
  }
}
