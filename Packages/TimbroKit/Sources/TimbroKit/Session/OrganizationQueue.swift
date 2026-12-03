import Foundation

/// Uma reunião salva a organizar: o documento e o que a pasta da sessão guarda dela.
struct OrganizationJob: Equatable, Sendable {
  let sessionID: UUID
  let folder: URL
  let document: SessionDocument
  /// As instruções congeladas da sessão: os termos e o formato do Markdown.
  let instructions: LocalInstructions
}

/// Como terminou a vez de uma reunião.
enum OrganizationEnd {
  /// A versão organizada está no lugar da transcrição.
  case organized(ExportResult)
  case failed(OrganizationFailure)
  /// O interruptor foi desligado antes da vez dela.
  case switchedOff
}

/// A fila da organização: uma reunião de cada vez, para não disparar várias chamadas ao Claude
/// juntas. Chama o Claude, grava a versão organizada pelo exportador e anota o andamento em
/// `organizacao.json`. O que fazer com a sessão depois é com a `Session`.
@MainActor
final class OrganizationQueue {
  var onEnd: (@MainActor (OrganizationJob, OrganizationEnd) -> Void)?

  private let organizer: MeetingOrganizer
  private let exporter: MarkdownExporter
  private let timeZone: TimeZone
  private let isEnabled: @Sendable () -> Bool
  private var waiting: [OrganizationJob] = []
  /// A da vez. `run` distingue duas vezes da mesma reunião: o que uma cancelada trouxer é jogado
  /// fora.
  private var current: (job: OrganizationJob, run: Int, task: Task<Void, Never>)?
  private var runs = 0

  init(
    organizer: MeetingOrganizer, exporter: MarkdownExporter, timeZone: TimeZone,
    isEnabled: @escaping @Sendable () -> Bool
  ) {
    self.organizer = organizer
    self.exporter = exporter
    self.timeZone = timeZone
    self.isEnabled = isEnabled
  }

  /// Se a reunião está sendo organizada ou esperando a vez.
  func contains(_ sessionID: UUID) -> Bool {
    current?.job.sessionID == sessionID || waiting.contains { $0.sessionID == sessionID }
  }

  /// Põe a reunião na fila, no lugar de um pedido anterior dela.
  func submit(_ job: OrganizationJob) {
    remove(job.sessionID)
    var record = OrganizationRecord.read(in: job.folder) ?? OrganizationRecord()
    record.stage = .pending
    record.failure = nil
    record.diagnosis = nil
    record.write(in: job.folder)
    waiting.append(job)
    startNext()
  }

  func cancel(_ sessionID: UUID) {
    remove(sessionID)
    startNext()
  }

  /// Ao fechar o app: encerra o `claude` em andamento. O que estava pendente continua pendente.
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
    guard current == nil, !waiting.isEmpty else { return }
    let job = waiting.removeFirst()
    runs += 1
    let run = runs
    current = (job, run, Task { [weak self] in await self?.perform(job, run: run) })
  }

  private func perform(_ job: OrganizationJob, run: Int) async {
    guard current?.run == run else { return }
    guard isEnabled() else { return finish(job, run: run, .switchedOff) }
    do {
      let organized: OrganizedMeeting
      if let stored = OrganizationRecord.read(in: job.folder)?.result {
        organized = stored
      } else {
        organized = try await organizer.organize(
          job.document, vocabulary: job.instructions.vocabulary,
          guidance: job.instructions.organizationGuidance, timeZone: timeZone,
          resuming: OrganizationRecord.read(in: job.folder)?.progress ?? OrganizationProgress()
        ) { [weak self] event in await self?.note(event, of: job, run: run) }
        // Cancelada enquanto o Claude respondia: nada é escrito.
        guard current?.run == run else { return }
        // Todas as chamadas passaram: o que foi recusado no caminho não explica uma falha daqui
        // em diante, como a de gravar o arquivo.
        update(job, run: run) {
          $0.result = organized
          $0.progress = nil
          $0.diagnosis = nil
        }
      }
      let result = try exporter.exportOrganized(
        organized, of: job.document, sessionFolder: job.folder, timeZone: timeZone,
        format: job.instructions.format)
      finish(job, run: run, .organized(result))
    } catch is CancellationError {
      return
    } catch let stop as OrganizationStop {
      // Com várias chamadas ao mesmo tempo, outra pode ter guardado a sua resposta recusada depois
      // da que parou.
      if current?.run == run, let reply = stop.refusedReply {
        OrganizationRecord.writeRefusedReply(reply, in: job.folder)
      }
      update(job, run: run) { $0.diagnosis = stop.diagnosis }
      finish(job, run: run, .failed(stop.failure))
    } catch let failure as OrganizationFailure {
      finish(job, run: run, .failed(failure))
    } catch let error as ExportError {
      Log.session.error("Organização: \(String(describing: error), privacy: .private)")
      finish(job, run: run, .failed(.exportFailed))
    } catch {
      Log.session.error("Organização: \(error.localizedDescription, privacy: .private)")
      finish(job, run: run, .failed(.claudeFailed))
    }
  }

  /// Guarda o andamento enquanto o Claude trabalha, para um app que cai continuar dali.
  private func note(_ event: OrganizationEvent, of job: OrganizationJob, run: Int) {
    guard current?.run == run else { return }
    switch event {
    case .progress(let progress):
      update(job, run: run) { $0.progress = progress }
    case .attemptFailed(let diagnosis, let failure, let reply):
      // No log, só a categoria, a chamada e a tentativa: a resposta fica no arquivo da pasta.
      let what = diagnosis.rejection == nil ? "chamada falhou" : "resposta recusada"
      Log.session.notice(
        "Organização: \(what, privacy: .public) (\(failure.logCode, privacy: .public)), \(diagnosis.call.logName, privacy: .public), tentativa \(diagnosis.attempts, privacy: .public)"
      )
      if let reply, diagnosis.rejection != nil {
        OrganizationRecord.writeRefusedReply(reply, in: job.folder)
      }
      update(job, run: run) { $0.diagnosis = diagnosis }
    case .split(let call):
      Log.session.notice("Organização: \(call.logName, privacy: .public) dividida")
    }
  }

  /// Muda o registro da vez. De uma vez cancelada, nada é escrito.
  private func update(
    _ job: OrganizationJob, run: Int, _ change: (inout OrganizationRecord) -> Void
  ) {
    guard current?.run == run else { return }
    var record = OrganizationRecord.read(in: job.folder) ?? OrganizationRecord()
    change(&record)
    record.write(in: job.folder)
  }

  private func finish(_ job: OrganizationJob, run: Int, _ end: OrganizationEnd) {
    guard current?.run == run else { return }
    current = nil
    var record = OrganizationRecord.read(in: job.folder) ?? OrganizationRecord()
    // No log, só a categoria: nem o texto enviado nem a resposta.
    switch end {
    case .organized:
      record.stage = .done
      record.result = nil
      record.progress = nil
      record.diagnosis = nil
      Log.session.notice("Organização concluída")
    case .failed(let failure):
      record.stage = .failed
      record.failure = failure
      let stopped = record.diagnosis.map { ", \($0.call.logName), tentativa \($0.attempts)" } ?? ""
      Log.session.notice(
        "Organização falhou: \(failure.logCode, privacy: .public)\(stopped, privacy: .public)")
    case .switchedOff:
      Log.session.notice("Organização desligada antes da vez")
    }
    record.write(in: job.folder)
    onEnd?(job, end)
    startNext()
  }
}
