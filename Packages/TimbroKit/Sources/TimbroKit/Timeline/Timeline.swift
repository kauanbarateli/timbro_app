import Foundation

/// O tempo da gravação, sem contar as pausas. Todos os horários do Markdown e dos sinais são
/// convertidos para ele. Tipo de valor puro: quem usa informa o horário de host de cada evento.
///
/// "Horário de host" é o relógio monotônico da captura, em segundos. O "relógio de parede" é a
/// hora que o usuário vê, e só entra para converter sinais que chegam com carimbo de data.
public struct Timeline: Equatable, Sendable {
  public struct Pause: Equatable, Sendable {
    public var start: TimeInterval
    /// `nil` enquanto a pausa está em andamento.
    public var end: TimeInterval?
  }

  public let startHost: TimeInterval
  public let startWallClock: Date
  public private(set) var pauses: [Pause] = []

  public init(startHost: TimeInterval, startWallClock: Date) {
    self.startHost = startHost
    self.startWallClock = startWallClock
  }

  public var isPaused: Bool { pauses.last?.end == nil && !pauses.isEmpty }

  /// Começa uma pausa. Ignorada se já está pausada ou se o horário volta no tempo.
  public mutating func pause(atHost host: TimeInterval) {
    guard !isPaused, host >= (pauses.last?.end ?? startHost) else { return }
    pauses.append(Pause(start: host, end: nil))
  }

  /// Encerra a pausa em andamento. Ignorada se não há pausa ou se o horário volta no tempo.
  public mutating func resume(atHost host: TimeInterval) {
    guard isPaused, let last = pauses.last, host >= last.start else { return }
    pauses[pauses.count - 1].end = host
  }

  /// Segundos de gravação em um horário de host. Durante uma pausa, o relógio da gravação fica
  /// parado onde a pausa começou.
  public func recordingTime(atHost host: TimeInterval) -> TimeInterval {
    guard host > startHost else { return 0 }
    var paused: TimeInterval = 0
    for pause in pauses {
      let end = min(pause.end ?? host, host)
      if end > pause.start { paused += end - pause.start }
    }
    return max(0, host - startHost - paused)
  }

  public func recordingTime(atWallClock date: Date) -> TimeInterval {
    recordingTime(atHost: startHost + date.timeIntervalSince(startWallClock))
  }
}

/// Tempo no formato `HH:MM:SS`, o mesmo do contador do painel e das falas do Markdown.
public enum ElapsedFormat {
  public static func hoursMinutesSeconds(_ seconds: TimeInterval) -> String {
    guard seconds.isFinite, seconds > 0 else { return "00:00:00" }
    let total = Int(seconds)
    let hours = total / 3600
    let minutes = (total % 3600) / 60
    let secs = total % 60
    return String(format: "%02d:%02d:%02d", hours, minutes, secs)
  }
}
