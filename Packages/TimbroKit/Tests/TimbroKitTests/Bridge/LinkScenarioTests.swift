import Foundation
import Testing

@testable import TimbroKit

/// Repete contra o `Link` em Swift os cenários de `Protocol/fixtures/scenarios`: os mesmos que o
/// modelo de referência em JavaScript prova coerentes, com os valores esperados escritos à mão a
/// partir da seção 8.3.
@Suite("Vínculo · cenários das regras de validação")
struct LinkScenarioTests {
  struct Entry: Decodable, CustomTestStringConvertible, Sendable {
    var id: String
    var file: String
    var rule: String
    var basis: String
    var testDescription: String { id }
  }

  private struct Manifest: Decodable { var scenarios: [Entry] }

  static let entries: [Entry] = try! ProtocolFixtures.decode(
    Manifest.self, "manifest.json", in: scenariosFolder
  ).scenarios

  private static var scenariosFolder: URL {
    ProtocolFixtures.protocolFolder.appending(
      path: "fixtures/scenarios", directoryHint: .isDirectory)
  }

  /// A conexão que fala com o app em todos os cenários.
  private static let connection: ConnectionID = 1

  private static func object(_ any: Any) throws -> [String: Any] {
    try #require(any as? [String: Any])
  }

  private static func json(_ any: Any) throws -> JSONValue {
    let data = try JSONSerialization.data(withJSONObject: any, options: [.fragmentsAllowed])
    return try JSONDecoder().decode(JSONValue.self, from: data)
  }

  private static func snapshot(_ app: [String: Any]) throws -> Link.Snapshot {
    let stateName = try #require(app["state"] as? String)
    let phase = try #require(AppPhase(rawValue: stateName))
    var snapshot = Link.Snapshot(
      phase: phase, sessionID: app["sessionId"] as? String,
      sessionStartedAt: (app["sessionStartedAt"] as? NSNumber)?.int64Value,
      captionText: try #require(app["captionText"] as? Bool))
    for pause in app["pauses"] as? [[String: Any]] ?? [] {
      let start = try #require((pause["start"] as? NSNumber)?.int64Value)
      snapshot.pauses.append((start: start, end: (pause["end"] as? NSNumber)?.int64Value))
    }
    if let link = app["link"] as? [String: Any] {
      snapshot.link = (
        linkID: try #require(link["linkId"] as? String),
        lastSeq: try #require((link["lastSeq"] as? NSNumber)?.int64Value)
      )
      snapshot.owner = connection
    }
    return snapshot
  }

  @Test("cada cenário, passo a passo", arguments: entries)
  @MainActor
  func scenario(_ entry: Entry) throws {
    let file = try ProtocolFixtures.data(entry.file, in: Self.scenariosFolder)
    let scenario = try Self.object(JSONSerialization.jsonObject(with: file))
    let link = Link(try Self.snapshot(try Self.object(scenario["app"] as Any)))
    let steps = try #require(scenario["steps"] as? [[String: Any]])

    for (index, step) in steps.enumerated() {
      let context = "\(entry.id), passo \(index + 1)"
      let at = try #require((step["at"] as? NSNumber)?.int64Value)
      let outcome: LinkOutcome
      if let name = step["event"] as? String {
        let event: Link.Event =
          switch name {
          case "pause": .pause
          case "resume": .resume
          default: .endSession
          }
        outcome = link.event(event, at: at)
      } else {
        let frame = try JSONSerialization.data(
          withJSONObject: try #require(step["send"]), options: [.fragmentsAllowed])
        outcome = link.handle(BridgeCodec.decodeIncoming(frame), from: Self.connection, at: at)
      }

      let expectedReplies = try (step["replies"] as? [Any] ?? []).map(Self.json)
      let replies = try outcome.replies.map {
        try JSONDecoder().decode(JSONValue.self, from: BridgeCodec.encode($0.message))
      }
      #expect(replies == expectedReplies, "\(context): respostas")

      let expectedDrop = step["dropped"] as? String
      #expect(outcome.dropped?.rawValue == expectedDrop, "\(context): motivo do descarte")

      let expectedAccepted = step["accepted"] as? [[String: Any]] ?? []
      #expect(outcome.accepted.count == expectedAccepted.count, "\(context): sinais aceitos")
      for (accepted, expected) in zip(outcome.accepted, expectedAccepted) {
        try Self.compare(accepted, with: expected, context: context)
      }
    }
  }

  private static func compare(
    _ accepted: AcceptedSignal, with expected: [String: Any], context: String
  ) throws {
    #expect(accepted.seq == (expected["seq"] as? NSNumber)?.int64Value, "\(context): seq")
    #expect(
      accepted.observedAt == (expected["observedAt"] as? NSNumber)?.int64Value,
      "\(context): observedAt")
    #expect(
      accepted.receivedAt == (expected["receivedAt"] as? NSNumber)?.int64Value,
      "\(context): receivedAt")
    let timelineAt = try #require((expected["timelineAt"] as? NSNumber)?.doubleValue)
    #expect(abs(accepted.timelineAt - timelineAt) < 1e-6, "\(context): timelineAt")

    switch (accepted.payload, expected["kind"] as? String) {
    case (.speaking(let name, let state), "speaking"):
      #expect(name == expected["name"] as? String, "\(context): nome")
      #expect(state.rawValue == expected["state"] as? String, "\(context): state")
    case (.caption(let name, let text), "caption"):
      #expect(name == expected["name"] as? String, "\(context): nome")
      #expect(text == expected["text"] as? String, "\(context): text")
    case (.participants(let names), "participants"):
      #expect(names == expected["names"] as? [String], "\(context): names")
    default:
      Issue.record("\(context): tipo de sinal diferente do esperado")
    }
  }

  @Test("o manifesto tem um cenário da especificação para cada regra da 8.3")
  func everyRuleHasAScenario() {
    for rule in 1...7 {
      #expect(
        Self.entries.contains { $0.rule == "8.3-\(rule)" && $0.basis == "spec" },
        "regra \(rule)")
    }
  }
}
