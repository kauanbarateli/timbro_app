import Foundation
import Testing

@testable import TimbroKit

/// A linha do tempo é o tempo da gravação, sem contar as pausas. Todos os horários do Markdown
/// saem dela.
@Suite("Linha do tempo")
struct TimelineTests {
  private let start = Date(timeIntervalSince1970: 1_800_000_000)

  private func timeline(pauses: [(start: TimeInterval, end: TimeInterval?)] = []) -> Timeline {
    var timeline = Timeline(startHost: 100, startWallClock: start)
    for pause in pauses {
      timeline.pause(atHost: pause.start)
      if let end = pause.end { timeline.resume(atHost: end) }
    }
    return timeline
  }

  @Test(
    "sem pausas, o tempo de gravação é o tempo desde o início",
    arguments: [
      (host: 100.0, expected: 0.0),
      (host: 112.5, expected: 12.5),
      (host: 4_300.0, expected: 4_200.0),
      // Antes do início não existe tempo de gravação.
      (host: 90.0, expected: 0.0),
    ])
  func withoutPauses(host: TimeInterval, expected: TimeInterval) {
    #expect(timeline().recordingTime(atHost: host) == expected)
  }

  @Test(
    "a pausa não conta: antes dela, durante ela e depois dela",
    arguments: [
      (host: 105.0, expected: 5.0),
      // Durante a pausa o relógio da gravação fica parado no início dela.
      (host: 115.0, expected: 10.0),
      (host: 120.0, expected: 10.0),
      (host: 125.0, expected: 15.0),
    ])
  func oneFinishedPause(host: TimeInterval, expected: TimeInterval) {
    #expect(timeline(pauses: [(110, 120)]).recordingTime(atHost: host) == expected)
  }

  @Test("duas pausas descontam as duas")
  func twoPauses() {
    let timeline = timeline(pauses: [(110, 120), (130, 160)])

    #expect(timeline.recordingTime(atHost: 125) == 15)
    #expect(timeline.recordingTime(atHost: 145) == 20)
    #expect(timeline.recordingTime(atHost: 170) == 30)
  }

  @Test("pausa em andamento congela o tempo")
  func ongoingPause() {
    let timeline = timeline(pauses: [(110, nil)])

    #expect(timeline.isPaused)
    #expect(timeline.recordingTime(atHost: 500) == 10)
  }

  @Test("o relógio de parede converte pelo mesmo caminho do horário de host")
  func wallClockMatchesHost() {
    let timeline = timeline(pauses: [(110, 120)])
    let wall = start.addingTimeInterval(25)  // host 125

    #expect(timeline.recordingTime(atWallClock: wall) == timeline.recordingTime(atHost: 125))
    #expect(timeline.recordingTime(atWallClock: wall) == 15)
  }

  @Test("pausar duas vezes seguidas ou continuar sem pausa não muda nada")
  func invalidTransitionsAreIgnored() {
    var timeline = Timeline(startHost: 100, startWallClock: start)
    timeline.resume(atHost: 105)
    timeline.pause(atHost: 110)
    timeline.pause(atHost: 112)
    timeline.resume(atHost: 120)

    #expect(timeline.pauses.count == 1)
    #expect(timeline.recordingTime(atHost: 130) == 20)
  }
}

@Suite("Formato do tempo")
struct ElapsedFormatTests {
  @Test(
    "HH:MM:SS, com segundos truncados",
    arguments: [
      (seconds: 0.0, expected: "00:00:00"),
      (seconds: 59.9, expected: "00:00:59"),
      (seconds: 60.0, expected: "00:01:00"),
      (seconds: 133.0, expected: "00:02:13"),
      (seconds: 2_530.0, expected: "00:42:10"),
      (seconds: 36_000.0, expected: "10:00:00"),
      // Valores negativos ou inválidos não viram texto estranho.
      (seconds: -4.0, expected: "00:00:00"),
      (seconds: Double.nan, expected: "00:00:00"),
    ])
  func format(seconds: TimeInterval, expected: String) {
    #expect(ElapsedFormat.hoursMinutesSeconds(seconds) == expected)
  }
}
