import Foundation
import Testing

@testable import TimbroKit

private let sessionIDText = "7f9c2e1a-3b4d-4c5e-9f60-1a2b3c4d5e6f"
private let linkA = "6f1d2c3a-8b4e-4f5a-9c7d-0e1f2a3b4c5d"
private let otherLink = "a3b8d1c2-5e6f-4a70-8b9c-0d1e2f3a4b5c"
private let otherSession = "11111111-2222-4333-8444-555555555555"

/// Os sinais do Meet, da extensão ao `sinais.jsonl`: a costura entre o Vínculo (regras 3 a 7 da
/// especificação, 8.3) e a pasta da sessão. O arquivo é comparado com um arquivo esperado, escrito
/// à mão.
/// O `sinais.jsonl` esperado, escrito à mão a partir da seção 8.3 da especificação.
private func expectedSignals(_ name: String) throws -> String {
  let url = try #require(
    Bundle.module.url(forResource: name, withExtension: "jsonl", subdirectory: "Golden"))
  return try String(contentsOf: url, encoding: .utf8)
}

@Suite("Sinais · do Vínculo ao sinais.jsonl")
@MainActor
struct SignalFlowTests {
  private let root: URL
  private let clock = ManualClock()
  private let session: Session
  private let link: Link

  init() throws {
    let base = FileManager.default.temporaryDirectory.appending(
      path: "timbro-sinais-\(UUID().uuidString)", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(
      at: base.appending(path: "Documentos"), withIntermediateDirectories: true)
    root = base
    session = Session(
      configuration: SessionConfiguration(
        clock: clock, permissions: FakePermissions(status: .granted),
        makeMicrophone: { _ in ScriptedSource() },
        transcriber: ScriptedTranscriber(segments: [Segment(start: 1, end: 2, text: "Bom dia.")]),
        storageRoot: base.appending(path: "Sessoes", directoryHint: .isDirectory),
        destination: { base.appending(path: "Documentos", directoryHint: .isDirectory) },
        timeZone: TimeZone(identifier: "America/Sao_Paulo")!, makeID: { fixedID }))
    link = Link(clock: clock)
    session.link = link
  }

  private var signalsFile: URL {
    root.appending(path: "Sessoes/\(sessionIDText)/\(SignalLog.fileName)")
  }

  /// A gravação começa em `clock.now()`: o milésimo 0 dos `observedAt` abaixo.
  private var originMilliseconds: Int64 {
    Int64((clock.now().timeIntervalSince1970 * 1_000).rounded())
  }

  private func send(_ json: String) {
    link.receive(Data(json.utf8), from: 1)
  }

  private func signal(
    seq: Int, observedAt: Int64, link linkID: String = linkA,
    session sessionID: String = sessionIDText,
    _ fields: String
  ) -> String {
    #"{"v":1,"type":"signal","linkId":"\#(linkID)","sessionId":"\#(sessionID)","seq":\#(seq),"observedAt":\#(observedAt),\#(fields)}"#
  }

  private func startAndLink() async {
    await session.start()
    send(#"{"v":1,"type":"hello","browser":"firefox","extensionVersion":"0.1.0"}"#)
    send(
      #"{"v":1,"type":"link.request","linkId":"\#(linkA)","tabId":1,"meetingCode":"abc-defg-hij","observedAt":1}"#
    )
  }

  @Test(
    "o sinais.jsonl da sessão é o esperado: duplicados, pausas, outra aba e nomes inválidos ficam de fora"
  )
  func fileMatchesTheExpectedOne() async throws {
    defer { try? FileManager.default.removeItem(at: root) }
    await startAndLink()
    let t0 = originMilliseconds

    // Dois segundos depois do início.
    clock.advance(2)
    send(
      signal(
        seq: 1, observedAt: t0 + 1_900, #""kind":"speaking","name":"Ana Teste","state":"start""#))
    // `seq` repetido ou menor que o último aceito.
    send(
      signal(
        seq: 1, observedAt: t0 + 1_900, #""kind":"speaking","name":"Ana Teste","state":"start""#))
    send(
      signal(
        seq: 2, observedAt: t0 + 2_000,
        #""kind":"caption","name":"Ana Teste","text":"Bom dia a todos.""#))
    send(
      signal(
        seq: 2, observedAt: t0 + 2_000,
        #""kind":"caption","name":"Ana Teste","text":"Bom dia a todos.""#))
    send(
      signal(seq: 1, observedAt: t0 + 2_050, #""kind":"speaking","name":"Ana Teste","state":"end""#)
    )
    // Outro vínculo (outra aba) e outra sessão.
    send(
      signal(
        seq: 3, observedAt: t0 + 2_000, link: otherLink,
        #""kind":"speaking","name":"Carla Teste","state":"start""#))
    send(
      signal(
        seq: 3, observedAt: t0 + 2_000, session: otherSession,
        #""kind":"speaking","name":"Carla Teste","state":"start""#))
    // Nome que não sobra depois da limpeza.
    send(
      signal(
        seq: 3, observedAt: t0 + 2_000, #""kind":"speaking","name":"  \u0007 ","state":"start""#))
    // Participantes: o nome vazio sai, o homônimo fica.
    send(
      signal(
        seq: 3, observedAt: t0 + 1_950,
        #""kind":"participants","names":["Ana Teste","Bruno Teste","Bruno Teste",""]"#))

    // Pausa de 5 s a 9 s: nada entra enquanto dura.
    clock.advance(3)
    link.pause()
    send(
      signal(
        seq: 4, observedAt: t0 + 5_500, #""kind":"speaking","name":"Bruno Teste","state":"start""#))
    clock.advance(4)
    link.resume()
    // Visto durante a pausa, chegou depois dela: também fica de fora.
    send(
      signal(
        seq: 4, observedAt: t0 + 6_000, #""kind":"speaking","name":"Bruno Teste","state":"start""#))
    // Depois da pausa: a linha do tempo desconta os 4 s.
    send(
      signal(
        seq: 4, observedAt: t0 + 9_100, #""kind":"speaking","name":"Bruno Teste","state":"end""#))
    send(
      signal(
        seq: 5, observedAt: t0 + 9_200,
        #""kind":"caption","name":" Bruno\u0007 Teste ","text":"Combinado, envio amanhã.""#))

    let expected = try expectedSignals("sinais-reuniao")
    #expect(try String(contentsOf: signalsFile, encoding: .utf8) == expected)
    #expect(link.signals.count == 5)
  }

  @Test("depois de encerrar a gravação, sinais atrasados não entram e o arquivo não muda")
  func lateSignalsAreIgnored() async throws {
    defer { try? FileManager.default.removeItem(at: root) }
    await startAndLink()
    let t0 = originMilliseconds
    clock.advance(1)
    send(
      signal(seq: 1, observedAt: t0 + 500, #""kind":"speaking","name":"Ana Teste","state":"start""#)
    )
    let before = try String(contentsOf: signalsFile, encoding: .utf8)

    await session.stop()
    send(
      signal(seq: 2, observedAt: t0 + 900, #""kind":"speaking","name":"Ana Teste","state":"end""#))
    #expect(try String(contentsOf: signalsFile, encoding: .utf8) == before)
  }

  @Test("sem vínculo, a sessão não cria sinais.jsonl")
  func noLinkNoFile() async throws {
    defer { try? FileManager.default.removeItem(at: root) }
    await session.start()
    clock.advance(1)
    send(
      signal(
        seq: 1, observedAt: originMilliseconds,
        #""kind":"speaking","name":"Ana Teste","state":"start""#
      ))
    #expect(!FileManager.default.fileExists(atPath: signalsFile.path))
  }

  @Test("o texto da legenda só chega ao arquivo com captionText ligado")
  func captionTextFollowsTheSwitch() async throws {
    defer { try? FileManager.default.removeItem(at: root) }
    link.captionText = false
    await startAndLink()
    let t0 = originMilliseconds
    clock.advance(1)
    send(
      signal(
        seq: 1, observedAt: t0 + 500,
        #""kind":"caption","name":"Ana Teste","text":"Isto não deve ficar.""#))
    let records = try SignalLog.read(from: signalsFile)
    #expect(records.count == 1)
    #expect(records.first?.kind == "caption")
    #expect(records.first?.name == "Ana Teste")
    #expect(records.first?.text == nil)
  }
}

@Suite("Sinais · formato do sinais.jsonl")
struct SignalLogTests {
  private func temporaryFolder() throws -> URL {
    let folder = FileManager.default.temporaryDirectory.appending(
      path: "timbro-log-\(UUID().uuidString)", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    return folder
  }

  private let speaking = AcceptedSignal(
    seq: 7, observedAt: 1_000, receivedAt: 1_010, timelineAt: 1.5,
    payload: .speaking(name: "Ana Teste", state: .start))

  @Test("uma linha por sinal, com chaves em ordem e sem campos de outros tipos")
  func lineShape() throws {
    let line = try SignalLog.line(for: speaking, linkID: linkA)
    #expect(
      String(decoding: line, as: UTF8.self)
        == #"{"kind":"speaking","linkId":"\#(linkA)","name":"Ana Teste","observedAt":1000,"receivedAt":1010,"seq":7,"state":"start","timelineAt":1.5,"v":1}"#
    )
    let participants = AcceptedSignal(
      seq: 8, observedAt: 2_000, receivedAt: 2_005, timelineAt: 2,
      payload: .participants(names: ["Ana Teste", "Ana Teste"]))
    #expect(
      String(decoding: try SignalLog.line(for: participants, linkID: linkA), as: UTF8.self)
        == #"{"kind":"participants","linkId":"\#(linkA)","names":["Ana Teste","Ana Teste"],"observedAt":2000,"receivedAt":2005,"seq":8,"timelineAt":2,"v":1}"#
    )
    let withoutText = AcceptedSignal(
      seq: 9, observedAt: 3_000, receivedAt: 3_001, timelineAt: 3,
      payload: .caption(name: "Ana Teste", text: nil))
    #expect(
      String(decoding: try SignalLog.line(for: withoutText, linkID: linkA), as: UTF8.self)
        == #"{"kind":"caption","linkId":"\#(linkA)","name":"Ana Teste","observedAt":3000,"receivedAt":3001,"seq":9,"timelineAt":3,"v":1}"#
    )
  }

  @Test("acrescenta, na ordem, com permissão 0600, e lê de volta")
  func appendsAndReadsBack() throws {
    let folder = try temporaryFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    let log = SignalLog(url: folder.appending(path: SignalLog.fileName))
    try log.append(speaking, linkID: linkA)
    try log.append(
      AcceptedSignal(
        seq: 8, observedAt: 1_100, receivedAt: 1_110, timelineAt: 1.6,
        payload: .caption(name: "Ana Teste", text: "Oi.")), linkID: linkA)

    let text = try String(contentsOf: log.url, encoding: .utf8)
    #expect(text.split(separator: "\n").count == 2)
    #expect(text.hasSuffix("\n"))
    let attributes = try FileManager.default.attributesOfItem(atPath: log.url.path)
    #expect((attributes[.posixPermissions] as? Int) == 0o600)

    let records = try SignalLog.read(from: log.url)
    #expect(records.map(\.seq) == [7, 8])
    #expect(records.last?.text == "Oi.")
  }

  @Test("não cria a pasta: com a sessão já apagada, o sinal atrasado falha")
  func neverCreatesTheFolder() throws {
    let folder = try temporaryFolder()
    try FileManager.default.removeItem(at: folder)
    let log = SignalLog(url: folder.appending(path: SignalLog.fileName))
    #expect(throws: SignalLog.Failure.self) { try log.append(speaking, linkID: linkA) }
    #expect(!FileManager.default.fileExists(atPath: folder.path))
  }

  @Test("uma linha cortada por uma queda não derruba a leitura")
  func tornLineIsIgnored() throws {
    let folder = try temporaryFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    let url = folder.appending(path: SignalLog.fileName)
    let log = SignalLog(url: url)
    try log.append(speaking, linkID: linkA)
    let handle = try FileHandle(forWritingTo: url)
    try handle.seekToEnd()
    try handle.write(contentsOf: Data(#"{"kind":"speak"#.utf8))
    try handle.close()
    #expect(try SignalLog.read(from: url).count == 1)
  }
}
