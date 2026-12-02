#if DEBUG
  import Foundation
  import TimbroKit

  /// Uma reunião do Meet inventada para o modo falso, com os sinais que a extensão mandaria (ticket
  /// 14). Tudo é sintético: nomes de teste e falas de lista de palavras.
  ///
  /// Três pessoas remotas, uma em cada grupo de voz do diarizador falso:
  /// - **Bruno Lima** (grupo 2): o indicador de fala aponta só para ele, em três falas. A sugestão
  ///   passa e entra no primeiro `.md`.
  /// - **Ana Souza** (grupos 1 e 3): a lista de participantes traz **duas** pessoas com esse nome,
  ///   e o indicador acende "Ana Souza" nas falas dos dois grupos. O nome passa no limiar dos dois,
  ///   mas é homônimo: vira **alternativa** (seção 9, regra 4), só aparece na revisão.
  ///
  /// A ação `session meet-signals` injeta os sinais pelo `Link` de verdade, no mesmo formato que a
  /// extensão manda, durante a gravação. O `Link` aplica as regras 2 a 7 do contrato, a `Session`
  /// grava o `sinais.jsonl`, e o `process()` chama `NameAttribution`. As falas e os grupos de voz do
  /// cenário vêm daqui só quando a pasta da sessão tem o `sinais.jsonl`; sem a ação, o modo falso
  /// continua com as duas falas de sempre e sem sinais.
  nonisolated enum DebugMeetScript {
    struct Line: Sendable {
      /// O grupo de voz do diarizador falso.
      var group: String
      /// Como o Meet chama quem fala.
      var name: String
      var start: TimeInterval
      var end: TimeInterval
      /// O que o transcritor falso devolve.
      var text: String
      /// O que a legenda do Meet mostra, quando a extensão a vê. Quase igual à fala, como na prática.
      var caption: String?
    }

    /// Dois "Ana Souza": o Meet não os distingue.
    static let participants = ["Ana Souza", "Ana Souza", "Bruno Lima", "Você"]

    /// As falas remotas, depois das duas do microfone (1,2 a 9,0 s), sem sobrepô-las. A legenda do
    /// Meet aparece em duas delas.
    static let lines: [Line] = [
      Line(
        group: "S1", name: "Ana Souza", start: 9.6, end: 12.0,
        text: "Bom dia! Pode falar, estamos ouvindo.",
        caption: "Bom dia, pode falar, estamos ouvindo."),
      Line(
        group: "S2", name: "Bruno Lima", start: 12.6, end: 15.4,
        text: "Entendido. Vou revisar o orçamento até sexta.", caption: nil),
      Line(
        group: "S1", name: "Ana Souza", start: 16.0, end: 18.6,
        text: "Perfeito. Mande os números quando tiver.", caption: nil),
      Line(
        group: "S3", name: "Ana Souza", start: 19.2, end: 21.6,
        text: "Eu também preciso dos dados de novembro.", caption: nil),
      Line(
        group: "S2", name: "Bruno Lima", start: 22.2, end: 24.8,
        text: "Posso mandar tudo amanhã de manhã.", caption: nil),
      Line(
        group: "S1", name: "Ana Souza", start: 25.4, end: 28.0,
        text: "Ótimo, então fechamos a pauta por hoje.",
        caption: "Ótimo, então fechamos a pauta de hoje."),
      Line(
        group: "S3", name: "Ana Souza", start: 28.6, end: 31.0,
        text: "Obrigada a todos, até a próxima.", caption: nil),
      Line(
        group: "S2", name: "Bruno Lima", start: 31.6, end: 34.0,
        text: "Combinado, falamos na quinta.", caption: nil),
      Line(
        group: "S1", name: "Ana Souza", start: 34.6, end: 37.0,
        text: "Combinado também, até quinta.", caption: nil),
      Line(
        group: "S3", name: "Ana Souza", start: 37.6, end: 40.0,
        text: "Fica registrado na ata.", caption: nil),
    ]

    /// A faixa remota do cenário: só quando a pasta da sessão recebeu sinais.
    static func isActive(forTrack track: URL) -> Bool {
      FileManager.default.fileExists(
        atPath: track.deletingLastPathComponent().appending(path: SignalLog.fileName).path)
    }

    static var segments: [Segment] {
      lines.map { Segment(start: $0.start, end: $0.end, text: $0.text) }
    }

    /// Os turnos do diarizador, um pouco mais largos que cada fala, como os de `CannedDiarizer`.
    static var turns: [VoiceTurn] {
      lines.map { VoiceTurn(group: $0.group, start: $0.start - 0.2, end: $0.end + 0.2) }
    }

    /// O atraso com que o Meet acende o indicador depois da voz (a regra 2 da seção 9 o desconta).
    static let speakingDelay: TimeInterval = 0.3
    /// O atraso com que a legenda aparece depois da fala (idem).
    static let captionDelay: TimeInterval = 1.5

    private struct Event {
      var at: TimeInterval
      var fields: [String: Any]
    }

    private static var events: [Event] {
      var events = [Event(at: 0.5, fields: ["kind": "participants", "names": participants])]
      for line in lines {
        events.append(
          Event(
            at: line.start + speakingDelay,
            fields: ["kind": "speaking", "name": line.name, "state": "start"]))
        events.append(
          Event(
            at: line.end + speakingDelay,
            fields: ["kind": "speaking", "name": line.name, "state": "end"]))
        if let caption = line.caption {
          events.append(
            Event(
              at: line.end + captionDelay,
              fields: ["kind": "caption", "name": line.name, "text": caption]))
        }
      }
      return events.sorted { $0.at < $1.at }
    }

    /// Quantos sinais a extensão manda (sem `hello` nem `link.request`).
    static var signalCount: Int { events.count }

    /// Os quadros do contrato v1, na ordem. `observedAt` é o início da gravação mais o instante do
    /// sinal na linha do tempo: o `timelineAt` que o `Link` calcula sai exato.
    static func signalFrames(
      startedAtMilliseconds: Int64, linkID: String, sessionID: String
    ) -> [Data] {
      events.enumerated().compactMap { offset, event in
        var message = event.fields
        message["v"] = 1
        message["type"] = "signal"
        message["linkId"] = linkID
        message["sessionId"] = sessionID
        message["seq"] = offset + 1
        message["observedAt"] = startedAtMilliseconds + Int64((event.at * 1_000).rounded())
        return try? JSONSerialization.data(withJSONObject: message, options: [.sortedKeys])
      }
    }

    static func helloFrame() -> Data {
      Data(#"{"v":1,"type":"hello","browser":"firefox","extensionVersion":"0.1.0"}"#.utf8)
    }

    static func linkRequestFrame(linkID: String, observedAt: Int64) -> Data {
      let message: [String: Any] = [
        "v": 1, "type": "link.request", "linkId": linkID, "tabId": 1,
        "meetingCode": "abc-defg-hij", "meetingTitle": "Reunião de teste", "observedAt": observedAt,
      ]
      return (try? JSONSerialization.data(withJSONObject: message, options: [.sortedKeys]))
        ?? Data()
    }
  }

  /// Entrega os sinais do cenário ao `Link` de verdade, um a cada 70 ms: a regra 7 do contrato aceita
  /// no máximo 20 por segundo.
  @MainActor
  enum DebugMeetInjector {
    /// Quantos sinais a ação agendou e quantos já entregou, para o `dump-state`.
    private(set) static var scheduled = 0
    private(set) static var sent = 0

    /// A sessão que grava agora: a pasta mais nova de `Sessoes`, que o modo falso cria ao começar.
    static func recordingSessionID(in root: URL) -> String? {
      let keys: [URLResourceKey] = [.creationDateKey]
      let folders =
        (try? FileManager.default.contentsOfDirectory(
          at: root, includingPropertiesForKeys: keys, options: .skipsHiddenFiles)) ?? []
      return folders.max {
        let left = (try? $0.resourceValues(forKeys: [.creationDateKey]))?.creationDate
        let right = (try? $1.resourceValues(forKeys: [.creationDateKey]))?.creationDate
        return (left ?? .distantPast) < (right ?? .distantPast)
      }?.lastPathComponent
    }

    static func run(on link: TimbroKit.Link, startedAt: Date, sessionID: String) async {
      let connection: ConnectionID = 9_001
      let linkID = UUID().uuidString.lowercased()
      let startedAtMilliseconds = Int64((startedAt.timeIntervalSince1970 * 1_000).rounded())
      scheduled = DebugMeetScript.signalCount
      sent = 0
      link.receive(DebugMeetScript.helloFrame(), from: connection)
      link.receive(
        DebugMeetScript.linkRequestFrame(linkID: linkID, observedAt: startedAtMilliseconds + 100),
        from: connection)
      for frame in DebugMeetScript.signalFrames(
        startedAtMilliseconds: startedAtMilliseconds, linkID: linkID, sessionID: sessionID)
      {
        link.receive(frame, from: connection)
        sent += 1
        try? await Task.sleep(for: .milliseconds(70))
      }
    }
  }
#endif
