import Foundation

/// Intervalo em segundos de host.
public struct HostInterval: Equatable, Sendable {
    public var start: Double
    public var end: Double
    public init(start: Double, end: Double) { self.start = start; self.end = end }
    public var duration: Double { end - start }
}

/// Uma pausa em segundos de host. `end == nil` enquanto a pausa estiver aberta.
public struct Pause: Equatable, Sendable, Codable {
    public var start: Double
    public var end: Double?
    public init(start: Double, end: Double? = nil) { self.start = start; self.end = end }
}

/// A **linha do tempo** da sessão: o tempo da gravação sem contar as pausas.
/// Guarda a origem (em segundos de host), as pausas e o fim, e converte horários de host
/// em segundos da linha do tempo.
public struct Timeline: Equatable, Sendable {
    public let origin: Double
    public private(set) var pauses: [Pause] = []
    public private(set) var end: Double?

    public init(origin: Double) { self.origin = origin }

    public var isPaused: Bool { pauses.last.map { $0.end == nil } ?? false }

    @discardableResult
    public mutating func beginPause(at host: Double) -> Bool {
        guard !isPaused, end == nil, host >= origin else { return false }
        pauses.append(Pause(start: host))
        return true
    }

    @discardableResult
    public mutating func endPause(at host: Double) -> Bool {
        guard isPaused, let last = pauses.indices.last, host >= pauses[last].start else { return false }
        pauses[last].end = host
        return true
    }

    /// Encerra a linha do tempo. Uma pausa aberta é fechada no mesmo instante.
    public mutating func finish(at host: Double) {
        guard end == nil else { return }
        if isPaused, let last = pauses.indices.last { pauses[last].end = max(host, pauses[last].start) }
        end = host
    }

    /// Soma das pausas que aconteceram antes de `host`.
    public func pausedDuration(before host: Double) -> Double {
        var total = 0.0
        for p in pauses {
            let pEnd = p.end ?? .infinity
            let overlap = min(pEnd, host) - p.start
            if overlap > 0 { total += overlap }
        }
        return total
    }

    /// Segundos da linha do tempo para um horário de host. Dentro de uma pausa o valor fica congelado.
    public func timelineSeconds(forHost host: Double) -> Double {
        max(0, host - origin - pausedDuration(before: host))
    }

    /// Duração total da gravação, sem as pausas. Só vale depois de `finish`.
    public var totalDuration: Double {
        guard let end else { return 0 }
        return timelineSeconds(forHost: end)
    }

    /// Partes de `[hostStart, hostEnd)` que caem fora das pausas e dentro de `[origin, end)`.
    public func activeIntervals(hostStart: Double, hostEnd: Double) -> [HostInterval] {
        var cursor = max(hostStart, origin)
        let limit = min(hostEnd, end ?? .infinity)
        guard cursor < limit else { return [] }
        var result: [HostInterval] = []
        for p in pauses {
            let pEnd = p.end ?? .infinity
            if pEnd <= cursor { continue }
            if p.start >= limit { break }
            if p.start > cursor { result.append(HostInterval(start: cursor, end: p.start)) }
            cursor = max(cursor, pEnd)
            if cursor >= limit { return result }
        }
        if cursor < limit { result.append(HostInterval(start: cursor, end: limit)) }
        return result
    }
}
