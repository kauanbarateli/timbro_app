import Foundation

/// O que foi feito com a cópia de uma faixa antes do motor.
public struct PreparationReport: Equatable, Sendable, Codable {
  /// Passa-altas, nível e limitador.
  public var filter = false
  /// O ganho do nivelamento, em dB.
  public var gain = 0.0
  /// A duração da faixa, em segundos.
  public var seconds = 0.0

  public init(filter: Bool = false, gain: Double = 0, seconds: Double = 0) {
    self.filter = filter
    self.gain = gain
    self.seconds = seconds
  }
}

/// A faixa como o motor a deve ler.
public struct PreparedTrack: Equatable, Sendable {
  /// A cópia, ou a própria faixa quando nada mudou.
  public var url: URL
  public var report: PreparationReport
  /// O arquivo que o preparo criou, para apagar depois que o motor o ler.
  public var copy: URL?

  public init(url: URL, report: PreparationReport, copy: URL? = nil) {
    self.url = url
    self.report = report
    self.copy = copy
  }

  public func discard() {
    if let copy { try? FileManager.default.removeItem(at: copy) }
  }
}

/// Prepara a cópia de uma faixa para o motor (ticket 40): passa-altas, nível e limitador. A faixa
/// gravada nunca muda.
///
/// Cada passo que falha (modelo ausente, arquivo estranho) é pulado: o motor lê a faixa como antes,
/// e o processamento não falha por causa do preparo.
public struct AudioPreparation: Sendable {
  /// Passa-altas, nível e limitador.
  public var filter: Bool
  /// Avisado de cada faixa preparada, com a faixa original: o modo falso e os testes veem o que o
  /// motor vai ler.
  public var onPrepared: (@Sendable (_ track: URL, _ prepared: PreparedTrack) -> Void)?

  public init(filter: Bool = false) {
    self.filter = filter
  }

  /// Nada a fazer com faixa nenhuma.
  public var isIdle: Bool { !filter }

  /// Prepara `track` em arquivos ao lado dele em `folder`. Só lança no cancelamento.
  public func prepare(track: URL, in folder: URL) async throws -> PreparedTrack {
    let prepared = try await run(track: track, in: folder)
    if !isIdle {
      onPrepared?(track, prepared)
      let report = prepared.report
      let name = track.deletingPathExtension().lastPathComponent
      Log.session.notice(
        "Preparo: \(name, privacy: .public), filtro \(report.filter, privacy: .public), ganho \(report.gain, format: .fixed(precision: 1), privacy: .public) dB em \(report.seconds, format: .fixed(precision: 1), privacy: .public) s"
      )
    }
    return prepared
  }

  private func run(track: URL, in folder: URL) async throws -> PreparedTrack {
    var result = PreparedTrack(url: track, report: PreparationReport())
    guard !isIdle, let length = try? TrackReader(url: track).length, length > 0 else {
      return result
    }
    result.report.seconds = Double(length) / TrackFormat.sampleRate
    let stem = track.deletingPathExtension().lastPathComponent
    let filtered = folder.appending(path: "\(stem)-filtrada.caf")
    let copy = folder.appending(path: "\(stem)-preparada.caf")
    defer { try? FileManager.default.removeItem(at: filtered) }
    do {
      let gain = SpeechLeveling.gain(for: try await highPass(track, to: filtered))
      try await render(filtered, to: copy, gain: gain)
      result = PreparedTrack(url: copy, report: result.report, copy: copy)
      result.report.filter = true
      result.report.gain = gain
    } catch {
      try? FileManager.default.removeItem(at: copy)
      try rethrowCancellation(error, step: "filtro")
    }
    return result
  }

  private func rethrowCancellation(_ error: any Error, step: String) throws {
    if error is CancellationError || Task.isCancelled { throw CancellationError() }
    Log.session.error(
      "preparo: \(step, privacy: .public) falhou e ficou de fora: \(error, privacy: .private)")
  }

  @concurrent private func highPass(_ source: URL, to destination: URL) async throws
    -> LevelStatistics
  {
    var reader = try TrackReader(url: source)
    let writer = try IntermediateWriter(url: destination)
    var filter = HighPassFilter()
    var meter = LevelMeter()
    while var block = try reader.next() {
      try Task.checkCancellation()
      filter.process(&block)
      meter.append(block)
      try writer.write(block)
    }
    return meter.statistics
  }

  /// A cópia que vai ao motor: o ganho do nivelamento e o limitador, em 16 bits.
  @concurrent private func render(_ source: URL, to destination: URL, gain: Double) async throws {
    var reader = try TrackReader(url: source)
    let writer = try TrackWriter(url: destination)
    defer { writer.finish() }
    let factor = Float(pow(10, gain / 20))
    var limiter = PeakLimiter()
    while var block = try reader.next() {
      try Task.checkCancellation()
      if factor != 1 { for index in block.indices { block[index] *= factor } }
      limiter.process(&block)
      try writer.append(samples: block)
    }
  }
}
