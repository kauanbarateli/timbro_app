import Darwin
import Foundation

/// Um pedaço de áudio mono que uma fonte entrega, com o horário de host do primeiro quadro. O
/// horário é o que posiciona o pedaço na faixa (`TrackPlacer`), seja qual for o atraso de quem
/// entregou.
public struct AudioChunk: Sendable {
  /// Segundos, na mesma base de `SessionClock.hostTime()`.
  public var hostTime: TimeInterval
  public var sampleRate: Double
  /// Mono, Float32.
  public var samples: [Float]

  public init(hostTime: TimeInterval, sampleRate: Double, samples: [Float]) {
    self.hostTime = hostTime
    self.sampleRate = sampleRate
    self.samples = samples
  }
}

/// Conversão do horário que o Core Audio carimba nos buffers (`mach_absolute_time`) para os
/// segundos de `SessionClock.hostTime()`.
public enum HostTime {
  private static let secondsPerTick: Double = {
    var info = mach_timebase_info_data_t()
    mach_timebase_info(&info)
    return Double(info.numer) / Double(info.denom) / 1_000_000_000
  }()

  public static func seconds(fromMachTime ticks: UInt64) -> TimeInterval {
    Double(ticks) * secondsPerTick
  }
}
