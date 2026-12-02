import Foundation
import Testing

@testable import SpikeHostCore

/// Host numa pasta temporária, com relógio fixo e a pasta de controle como o operador a deixaria.
struct Harness {
  let directory: URL
  let control: ControlStore
  var host: SpikeHost

  init(scenario: String = "T1", mode: HostMode = .normal, now: Int64 = 1_764_612_345_678) throws {
    directory = FileManager.default.temporaryDirectory.appendingPathComponent("timbro-spike-\(UUID().uuidString)")
    control = ControlStore(baseDirectory: directory)
    try control.setScenario(scenario)
    try control.setMode(mode)
    host = SpikeHost(recorder: Recorder(baseDirectory: directory), control: control, now: { now })
  }

  var sessionId: String { control.load().sessionId }

  mutating func send(_ json: String) -> [[String: Any]] {
    host.handle(frame: Data(json.utf8)).map { try! JSONSerialization.jsonObject(with: $0) as! [String: Any] }
  }

  func signalLines(_ scenario: String = "T1") -> [[String: Any]] {
    let url = directory.appendingPathComponent(scenario).appendingPathComponent("sinais.jsonl")
    guard let text = try? String(contentsOf: url, encoding: .utf8) else { return [] }
    return text.split(separator: "\n").map { try! JSONSerialization.jsonObject(with: Data($0.utf8)) as! [String: Any] }
  }
}

let linkId = "6f1d2c3a-8b4e-4f5a-9c7d-0e1f2a3b4c5d"

@Suite("Host de prova: respostas e registro")
struct SpikeHostTests {
  @Test("hello recebe status com a sessão; link.request recebe link.ack; ping recebe pong")
  func normalMode() throws {
    var harness = try Harness()
    let status = harness.send(#"{"v":1,"type":"hello","browser":"firefox","extensionVersion":"0.1.0"}"#)
    #expect(status.count == 1)
    #expect(status[0]["type"] as? String == "status")
    #expect(status[0]["app"] as? String == "recording")
    #expect(status[0]["sessionId"] as? String == harness.sessionId)
    #expect(status[0]["linkId"] is NSNull)

    let ack = harness.send(
      #"{"v":1,"type":"link.request","linkId":"\#(linkId)","tabId":7,"meetingCode":"abc-defg-hij","observedAt":1764612345678}"#)
    #expect(ack.count == 1)
    #expect(ack[0]["type"] as? String == "link.ack")
    #expect(ack[0]["linkId"] as? String == linkId)
    #expect(ack[0]["sessionId"] as? String == harness.sessionId)
    #expect(ack[0]["collect"] as? Bool == true)
    #expect(ack[0]["captionText"] as? Bool == true)

    #expect(harness.send(#"{"v":1,"type":"ping"}"#).first?["type"] as? String == "pong")
    #expect(harness.send(#"{"v":1,"type":"hello","browser":"firefox","extensionVersion":"0.1.0"}"#).first?["linkId"] as? String == linkId)

    let signal = harness.send(
      #"{"v":1,"type":"signal","linkId":"\#(linkId)","sessionId":"\#(harness.sessionId)","seq":1,"observedAt":1764612345000,"kind":"speaking","name":"Ana","state":"start"}"#)
    #expect(signal.isEmpty)
    #expect(harness.send(#"{"v":1,"type":"link.close","linkId":"\#(linkId)","reason":"user"}"#).isEmpty)
  }

  @Test("cada mensagem recebida vira uma linha com receivedAt e a mensagem original")
  func recordsReceivedAt() throws {
    var harness = try Harness(now: 1_764_612_999_001)
    _ = harness.send(#"{"v":1,"type":"hello","browser":"firefox","extensionVersion":"0.1.0"}"#)
    _ = harness.send(#"{"v":1,"type":"signal","linkId":"\#(linkId)","sessionId":"\#(harness.sessionId)","seq":1,"observedAt":1764612345000,"kind":"caption","name":"Ana","text":"oi 🙂","x":{"src":"teste"}}"#)

    let lines = harness.signalLines()
    #expect(lines.count == 2)
    #expect(lines[0]["receivedAt"] as? Int == 1_764_612_999_001)
    #expect((lines[0]["message"] as? [String: Any])?["type"] as? String == "hello")
    let caption = try #require(lines[1]["message"] as? [String: Any])
    #expect(caption["text"] as? String == "oi 🙂")
    #expect((caption["x"] as? [String: Any])?["src"] as? String == "teste")
    #expect(caption["observedAt"] as? Int == 1_764_612_345_000)
  }

  @Test("app fechado: avisa na partida e responde bridge.error a toda mensagem, mas ainda registra")
  func appClosedMode() throws {
    var harness = try Harness(mode: .appClosed)
    #expect(harness.host.startupReplies().count == 1)
    let startup = try JSONSerialization.jsonObject(with: harness.host.startupReplies()[0]) as! [String: Any]
    #expect(startup["type"] as? String == "bridge.error")
    #expect(startup["code"] as? String == "app_closed")

    for json in [
      #"{"v":1,"type":"hello","browser":"firefox","extensionVersion":"0.1.0"}"#,
      #"{"v":1,"type":"link.request","linkId":"\#(linkId)","tabId":7,"meetingCode":"abc-defg-hij","observedAt":1764612345678}"#,
      #"{"v":1,"type":"ping"}"#,
    ] {
      let replies = harness.send(json)
      #expect(replies.count == 1)
      #expect(replies[0]["type"] as? String == "bridge.error")
      #expect(replies[0]["code"] as? String == "app_closed")
    }
    #expect(harness.signalLines().count == 3)
  }

  @Test("modo normal não envia nada na partida")
  func normalHasNoStartupMessage() throws {
    let harness = try Harness(mode: .normal)
    #expect(harness.host.startupReplies().isEmpty)
  }

  @Test("sem gravação: status idle com sessionId nulo e link.reject no_session")
  func idleMode() throws {
    var harness = try Harness(mode: .idle)
    let status = harness.send(#"{"v":1,"type":"hello","browser":"firefox","extensionVersion":"0.1.0"}"#)
    #expect(status[0]["app"] as? String == "idle")
    #expect(status[0]["sessionId"] is NSNull)
    let reject = harness.send(
      #"{"v":1,"type":"link.request","linkId":"\#(linkId)","tabId":7,"meetingCode":"abc-defg-hij","observedAt":1764612345678}"#)
    #expect(reject[0]["type"] as? String == "link.reject")
    #expect(reject[0]["reason"] as? String == "no_session")
    #expect(reject[0]["linkId"] as? String == linkId)
  }

  @Test("v diferente de 1 recebe link.reject version com o linkId de volta, ou nulo")
  func versionMismatch() throws {
    var harness = try Harness()
    let withLink = harness.send(#"{"v":2,"type":"link.request","linkId":"\#(linkId)"}"#)
    #expect(withLink[0]["type"] as? String == "link.reject")
    #expect(withLink[0]["reason"] as? String == "version")
    #expect(withLink[0]["linkId"] as? String == linkId)
    let withoutLink = harness.send(#"{"v":2,"type":"hello"}"#)
    #expect(withoutLink[0]["linkId"] is NSNull)
  }

  @Test("mensagem que não é JSON é registrada e não derruba o host")
  func unparseable() throws {
    var harness = try Harness()
    let replies = harness.host.handle(frame: Data("{ truncado".utf8))
    #expect(replies.isEmpty)
    let line = try #require(harness.signalLines().first)
    #expect(line["unparseable"] != nil)
    #expect(line["bytes"] as? Int == 10)
  }

  @Test("diag de cenário muda a pasta de destino das mensagens seguintes")
  func scenarioSwitchFromTheExtension() throws {
    var harness = try Harness(scenario: "T1")
    _ = harness.send(#"{"v":1,"type":"diag","event":"scenario","scenario":"B3 call/teste"}"#)
    _ = harness.send(#"{"v":1,"type":"ping"}"#)
    #expect(harness.control.load().scenario == "B3_call_teste")
    #expect(harness.signalLines("B3_call_teste").count == 2) // o próprio diag e o ping
    #expect(harness.signalLines("T1").isEmpty)
  }

  @Test("amostra de DOM e traço de mutações vão para arquivos do cenário, fora do sinais.jsonl")
  func artifactsGoToFiles() throws {
    var harness = try Harness()
    let sample = harness.send(#"{"v":1,"type":"dom.sample","html":"<div>[PESSOA_1]</div>","report":{"tiles":3}}"#)
    #expect(sample[0]["type"] as? String == "diag.ack")
    let path = try #require(sample[0]["path"] as? String)
    #expect(try String(contentsOfFile: path, encoding: .utf8) == "<div>[PESSOA_1]</div>")
    #expect(FileManager.default.fileExists(atPath: path.replacingOccurrences(of: ".html", with: ".report.json")))

    let trace = harness.send(#"{"v":1,"type":"dom.trace","entries":[{"t":1,"sig":"div.a","to":"b"}]}"#)
    let tracePath = try #require(trace[0]["path"] as? String)
    #expect(tracePath.contains("/trace/"))
    #expect(FileManager.default.fileExists(atPath: tracePath))
    #expect(harness.signalLines().isEmpty)
  }

  @Test("todas as fixtures válidas da extensão passam pelo host e são registradas")
  func sharedValidFixtures() throws {
    var harness = try Harness()
    let manifest = try ProtocolFixtures.messageManifest()
    let valid = manifest.fixtures.filter { $0.expect == "valid" && $0.direction == "extension_to_app" }
    #expect(valid.count >= 14)
    for entry in valid {
      _ = harness.host.handle(frame: try ProtocolFixtures.compactMessage(entry))
    }
    #expect(harness.signalLines().count == valid.count)
  }
}
