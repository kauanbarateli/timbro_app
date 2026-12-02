import Darwin

/// Relógio de host do macOS (`mach_absolute_time`), a mesma base dos `AudioTimeStamp.mHostTime`
/// e do relógio de host do CoreMedia. Todos os horários da captura são segundos nessa base.
public enum HostClock {
    private static let secondsPerTick: Double = {
        var info = mach_timebase_info_data_t()
        mach_timebase_info(&info)
        return Double(info.numer) / Double(info.denom) / 1_000_000_000.0
    }()

    public static func seconds(fromHostTime hostTime: UInt64) -> Double {
        Double(hostTime) * secondsPerTick
    }

    public static func hostTime(fromSeconds seconds: Double) -> UInt64 {
        UInt64(max(0, seconds) / secondsPerTick)
    }

    public static func now() -> Double {
        seconds(fromHostTime: mach_absolute_time())
    }
}
