import Foundation

/// Os dois relógios da sessão. Nos testes, um relógio falso avança sob controle.
public protocol SessionClock: Sendable {
  /// Hora de parede.
  func now() -> Date
  /// Horário de host, em segundos, monotônico.
  func hostTime() -> TimeInterval
}

/// O relógio do Mac. O horário de host é o mesmo do `mach_absolute_time`, que é o carimbo dos
/// buffers de áudio.
public struct SystemClock: SessionClock {
  public init() {}

  public func now() -> Date { Date() }

  public func hostTime() -> TimeInterval {
    TimeInterval(clock_gettime_nsec_np(CLOCK_UPTIME_RAW)) / 1_000_000_000
  }
}
