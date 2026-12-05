import Foundation

/// O que foi feito com a cópia de uma faixa antes do motor.
public struct PreparationReport: Equatable, Sendable, Codable {
  /// O eco da faixa da reunião saiu do microfone.
  public var echo = false
  /// Se o som mostrou vazamento da reunião no microfone; `nil` quando não foi conferido.
  public var leak: Bool?
  /// Passa-altas, nível e limitador.
  public var filter = false
  /// O ganho do nivelamento, em dB.
  public var gain = 0.0
  /// Não há fala: a faixa não vai ao motor.
  public var silent = false
  /// A duração da faixa e quanto o corte tirou dela, em segundos.
  public var seconds = 0.0
  public var removedSeconds = 0.0

  public init(
    echo: Bool = false, filter: Bool = false, gain: Double = 0, silent: Bool = false,
    seconds: Double = 0, removedSeconds: Double = 0
  ) {
    self.echo = echo
    self.filter = filter
    self.gain = gain
    self.silent = silent
    self.seconds = seconds
    self.removedSeconds = removedSeconds
  }
}

/// A faixa como o motor a deve ler.
public struct PreparedTrack: Equatable, Sendable {
  /// A cópia, a própria faixa quando nada mudou, ou `nil` quando não há fala.
  public var url: URL?
  /// Onde cada instante da cópia está na faixa, quando houve corte.
  public var map: TimeMap?
  public var report: PreparationReport
  /// O arquivo que o preparo criou, para apagar depois que o motor o ler.
  public var copy: URL?

  public init(url: URL?, map: TimeMap? = nil, report: PreparationReport, copy: URL? = nil) {
    self.url = url
    self.map = map
    self.report = report
    self.copy = copy
  }

  /// As falas que o motor leu na cópia, nos instantes da faixa.
  public func restore(_ segments: [Segment]) -> [Segment] {
    map?.restore(segments) ?? segments
  }

  public func discard() {
    if let copy { try? FileManager.default.removeItem(at: copy) }
  }
}

/// Prepara a cópia de uma faixa para o motor (tickets 40, 39 e 41), na ordem
/// eco → passa-altas → detecção de voz → nível → corte. A faixa gravada nunca muda.
///
/// Cada passo que falha (modelo ausente, arquivo estranho) é pulado: o motor lê a faixa como antes,
/// e o processamento não falha por causa do preparo.
public struct AudioPreparation: Sendable {
  /// Passa-altas, nível e limitador.
  public var filter: Bool
  /// Quando há um, as pausas longas saem da cópia.
  public var speechDetector: (any SpeechDetecting)?
  /// Quando há um, a faixa tem referência e o som mostra vazamento, o eco sai da cópia.
  public var echoCanceller: (any EchoCancelling)?
  /// Se o microfone ouviu a reunião: com fones não há eco a tirar, e o cancelador não age. O modo
  /// falso e os testes o trocam.
  public var detectsLeak:
    @Sendable (_ microphone: URL, _ reference: URL, _ referenceStart: TimeInterval) async throws
      -> Bool = { try await EchoLeak.detects(microphone: $0, reference: $1, referenceStart: $2) }
  /// Avisado de cada faixa preparada, com a faixa original: o modo falso e os testes veem o que o
  /// motor vai ler.
  public var onPrepared: (@Sendable (_ track: URL, _ prepared: PreparedTrack) -> Void)?

  public init(
    filter: Bool = false, speechDetector: (any SpeechDetecting)? = nil,
    echoCanceller: (any EchoCancelling)? = nil
  ) {
    self.filter = filter
    self.speechDetector = speechDetector
    self.echoCanceller = echoCanceller
  }

  /// Nada a fazer com faixa nenhuma.
  public var isIdle: Bool { !filter && speechDetector == nil && echoCanceller == nil }

  /// Prepara `track` em arquivos ao lado dele em `folder`. `reference` é a faixa da reunião, quando
  /// `track` é a do microfone (ou o resto dela, que começa em `referenceStart` segundos da reunião).
  /// Só lança no cancelamento.
  public func prepare(
    track: URL, reference: URL? = nil, referenceStart: TimeInterval = 0, in folder: URL
  ) async throws -> PreparedTrack {
    let prepared = try await run(
      track: track, reference: reference.map { ($0, referenceStart) }, in: folder)
    // Sem referência, o cancelamento não tem o que fazer: nada mudou numa faixa só.
    if filter || speechDetector != nil || (echoCanceller != nil && reference != nil) {
      onPrepared?(track, prepared)
      let report = prepared.report
      let name = track.deletingPathExtension().lastPathComponent
      Log.session.notice(
        "Preparo: \(name, privacy: .public), vazamento \(report.leak == true, privacy: .public), eco \(report.echo, privacy: .public), filtro \(report.filter, privacy: .public), ganho \(report.gain, format: .fixed(precision: 1), privacy: .public) dB, cortados \(report.removedSeconds, format: .fixed(precision: 1), privacy: .public) de \(report.seconds, format: .fixed(precision: 1), privacy: .public) s, sem fala \(report.silent, privacy: .public)"
      )
    }
    return prepared
  }

  private func run(track: URL, reference: (url: URL, start: TimeInterval)?, in folder: URL)
    async throws -> PreparedTrack
  {
    var result = PreparedTrack(url: track, report: PreparationReport())
    guard !isIdle, let length = try? TrackReader(url: track).length, length > 0 else {
      return result
    }
    result.report.seconds = Double(length) / TrackFormat.sampleRate
    let stem = track.deletingPathExtension().lastPathComponent
    func file(_ suffix: String) -> URL { folder.appending(path: "\(stem)-\(suffix).caf") }
    var intermediates: [URL] = []
    defer { for url in intermediates { try? FileManager.default.removeItem(at: url) } }

    var current = track
    if let echoCanceller, let reference {
      let cleaned = file("eco")
      intermediates.append(cleaned)
      do {
        result.report.leak = try await detectsLeak(track, reference.url, reference.start)
        if result.report.leak == true {
          try await echoCanceller.cancel(
            microphone: track, reference: reference.url, referenceStart: reference.start,
            to: cleaned)
          current = cleaned
          result.report.echo = true
        }
      } catch {
        try rethrowCancellation(error, step: "eco")
      }
    }

    var statistics = LevelStatistics()
    var filtered: URL?
    if filter {
      let output = file("filtrada")
      intermediates.append(output)
      do {
        statistics = try await highPass(current, to: output)
        filtered = output
        result.report.filter = true
      } catch {
        try rethrowCancellation(error, step: "filtro")
      }
    }

    var plan = SilenceCut.Plan.unchanged
    if let speechDetector {
      do {
        var speech = try await speechDetector.speech(in: filtered ?? current)
        // Com o filtro, vale o que se achar no som filtrado ou no original.
        if filtered != nil { speech += try await speechDetector.speech(in: current) }
        plan = SilenceCut.plan(speech: speech, length: length)
      } catch {
        try rethrowCancellation(error, step: "corte")
      }
    }
    var map: TimeMap?
    switch plan {
    case .silent:
      result.url = nil
      result.report.silent = true
      result.report.removedSeconds = result.report.seconds
      return result
    case .cut(let cut): map = cut
    case .unchanged: break
    }

    guard current != track || filtered != nil || map != nil else { return result }
    let copy = file("preparada")
    do {
      let gain = filtered == nil ? 0 : SpeechLeveling.gain(for: statistics)
      try await render(
        filtered ?? current, to: copy, gain: gain, limits: filtered != nil, map: map)
      result = PreparedTrack(url: copy, map: map, report: result.report, copy: copy)
      result.report.gain = gain
      result.report.removedSeconds = map?.removedSeconds ?? 0
    } catch {
      try? FileManager.default.removeItem(at: copy)
      try rethrowCancellation(error, step: "cópia")
      result = PreparedTrack(url: track, report: PreparationReport(seconds: result.report.seconds))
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

  @concurrent private func render(
    _ source: URL, to destination: URL, gain: Double, limits: Bool, map: TimeMap?
  ) async throws {
    var reader = try TrackReader(url: source)
    let writer = try TrackWriter(url: destination)
    defer { writer.finish() }
    let factor = Float(pow(10, gain / 20))
    var limiter = PeakLimiter()
    var renderer = map.map { CutRenderer(map: $0) }
    var offset = 0
    while var block = try reader.next() {
      try Task.checkCancellation()
      if factor != 1 { for index in block.indices { block[index] *= factor } }
      if limits { limiter.process(&block) }
      let count = block.count
      if var cut = renderer {
        block = cut.render(block, at: offset)
        renderer = cut
      }
      offset += count
      try writer.append(samples: block)
    }
  }
}
