import Foundation
import Testing

@testable import TimbroKit

private let sessionID = UUID(uuidString: "7F9C2E1A-3B4D-4C5E-9F60-1A2B3C4D5E6F")!
private let sessionIDText = "7f9c2e1a-3b4d-4c5e-9f60-1a2b3c4d5e6f"
private let linkA = "6f1d2c3a-8b4e-4f5a-9c7d-0e1f2a3b4c5d"
private let linkB = "a3b8d1c2-5e6f-4a70-8b9c-0d1e2f3a4b5c"

/// O Vínculo no ciclo da sessão: o que a `Session` avisa, o que o app envia por conta própria e
/// quem está conectado.
@Suite("Vínculo · sessão, pausa e conexões")
@MainActor
struct LinkTests {
  private let clock = ManualClock()
  private let link: Link
  private var sent = SentBox()

  /// Guarda o que o Vínculo enviou, em ordem.
  @MainActor
  final class SentBox {
    var messages: [Outbound] = []
    func take() -> [Outbound] {
      defer { messages = [] }
      return messages
    }
  }

  init() {
    link = Link(captionText: true, clock: clock)
    let box = sent
    link.send = { box.messages += $0 }
  }

  private func hello(from connection: ConnectionID, browser: String = "firefox") {
    link.receive(
      Data(#"{"v":1,"type":"hello","browser":"\#(browser)","extensionVersion":"0.1.0"}"#.utf8),
      from: connection)
  }

  private func request(_ id: String, from connection: ConnectionID) {
    link.receive(
      Data(
        #"{"v":1,"type":"link.request","linkId":"\#(id)","tabId":42,"meetingCode":"abc-defg-hij","observedAt":1}"#
          .utf8), from: connection)
  }

  private func startRecording() {
    link.sessionDidChange(to: .recording(startedAt: clock.now()), sessionID: sessionID)
    _ = sent.take()
  }

  private var messages: [AppMessage] { sent.messages.map(\.message) }

  // MARK: Estado da sessão

  @Test("a cada mudança de estado da sessão o app envia o status para todas as conexões")
  func statusOnEveryStateChange() {
    link.sessionDidChange(to: .recording(startedAt: clock.now()), sessionID: sessionID)
    #expect(messages == [.status(app: .recording, sessionID: sessionIDText, linkID: nil)])
    #expect(sent.messages.allSatisfy { $0.to == nil })

    _ = sent.take()
    link.sessionDidChange(to: .processing(step: .transcribing, progress: 0), sessionID: sessionID)
    #expect(messages == [.status(app: .processing, sessionID: sessionIDText, linkID: nil)])

    _ = sent.take()
    link.sessionDidChange(
      to: .saved(file: URL(filePath: "/tmp/x.md"), version: 1, needsReview: false),
      sessionID: sessionID)
    #expect(messages == [.status(app: .idle, sessionID: nil, linkID: nil)])
  }

  @Test("o progresso da transcrição não gera status repetido")
  func progressDoesNotRepeatStatus() {
    startRecording()
    link.sessionDidChange(to: .processing(step: .transcribing, progress: 0), sessionID: sessionID)
    _ = sent.take()
    for progress in stride(from: 0.1, through: 0.9, by: 0.1) {
      link.sessionDidChange(
        to: .processing(step: .transcribing, progress: progress), sessionID: sessionID)
    }
    #expect(sent.messages.isEmpty)
  }

  @Test("encerrar a gravação revoga o vínculo antes do status")
  func endingRevokesTheLink() {
    startRecording()
    hello(from: 1)
    request(linkA, from: 1)
    _ = sent.take()

    link.sessionDidChange(to: .processing(step: .transcribing, progress: 0), sessionID: sessionID)
    #expect(
      messages == [
        .linkRevoked(linkID: linkA, reason: .sessionEnded),
        .status(app: .processing, sessionID: sessionIDText, linkID: nil),
      ])
    #expect(link.presence == .none)
  }

  @Test("sem gravação, o pedido de vínculo é recusado")
  func noSessionRejects() {
    request(linkA, from: 1)
    #expect(messages == [.linkReject(linkID: linkA, reason: .noSession)])
    #expect(sent.messages.first?.to == 1)
  }

  @Test("pausar envia collect false e o status; retomar, collect true")
  func pauseAndResume() {
    startRecording()
    request(linkA, from: 1)
    _ = sent.take()

    link.pause()
    #expect(
      messages == [
        .collect(linkID: linkA, enabled: false),
        .status(app: .paused, sessionID: sessionIDText, linkID: linkA),
      ])
    _ = sent.take()
    link.resume()
    #expect(
      messages == [
        .collect(linkID: linkA, enabled: true),
        .status(app: .recording, sessionID: sessionIDText, linkID: linkA),
      ])
  }

  @Test("pausar sem vínculo só envia o status")
  func pauseWithoutLink() {
    startRecording()
    link.pause()
    #expect(messages == [.status(app: .paused, sessionID: sessionIDText, linkID: nil)])
  }

  @Test("pausar fora da gravação não faz nada")
  func pauseOutsideRecording() {
    link.pause()
    link.resume()
    #expect(sent.messages.isEmpty)
  }

  @Test("um vínculo novo na pausa recebe ack com collect falso, e depois collect true")
  func linkRequestWhilePaused() {
    startRecording()
    link.pause()
    _ = sent.take()
    request(linkA, from: 1)
    #expect(
      messages == [
        .linkAck(linkID: linkA, sessionID: sessionIDText, collect: false, captionText: true)
      ])
    _ = sent.take()
    link.resume()
    #expect(messages.first == .collect(linkID: linkA, enabled: true))
  }

  // MARK: Conexões

  @Test("hello responde o status ao remetente, com o vínculo atual")
  func helloAnswersStatus() {
    startRecording()
    hello(from: 3)
    #expect(messages == [.status(app: .recording, sessionID: sessionIDText, linkID: nil)])
    #expect(sent.messages.first?.to == 3)
  }

  @Test("o painel sabe se há aba vinculada e qual é o navegador")
  func presenceFollowsTheLink() {
    startRecording()
    #expect(link.presence == .none)
    hello(from: 1)
    #expect(link.presence == .none)
    request(linkA, from: 1)
    #expect(link.presence == .linked(.firefox))
    link.receive(
      Data(#"{"v":1,"type":"link.close","linkId":"\#(linkA)","reason":"user"}"#.utf8), from: 1)
    #expect(link.presence == .none)
  }

  @Test("a conexão cai: o painel perde o vínculo, mas ele fica para a retomada")
  func connectionDropKeepsTheLinkForResume() {
    startRecording()
    hello(from: 1)
    request(linkA, from: 1)
    link.connectionClosed(1)
    #expect(link.presence == .none)

    // Outra conexão da mesma extensão: o hello mostra o vínculo no status e o assume.
    _ = sent.take()
    hello(from: 2)
    #expect(messages == [.status(app: .recording, sessionID: sessionIDText, linkID: linkA)])
    #expect(link.presence == .linked(.firefox))
  }

  @Test("a extensão de outro navegador não assume o vínculo que ficou à espera")
  func anotherBrowserDoesNotAdoptTheLink() {
    startRecording()
    hello(from: 1)
    request(linkA, from: 1)
    link.connectionClosed(1)

    // Com o Chrome e o Firefox, os dois com a extensão: o Chrome não herda o vínculo do Firefox.
    hello(from: 2, browser: "chrome")
    #expect(link.presence == .none)

    hello(from: 3)
    #expect(link.presence == .linked(.firefox))
  }

  @Test("a retomada com o mesmo linkId recebe novo ack e mantém o seq")
  func resumeKeepsSequence() {
    startRecording()
    request(linkA, from: 1)
    link.receive(signal(seq: 5, name: "Ana"), from: 1)
    link.connectionClosed(1)
    request(linkA, from: 2)
    #expect(link.presence == .linked(nil))

    link.receive(signal(seq: 5, name: "Ana"), from: 2)
    link.receive(signal(seq: 6, name: "Ana"), from: 2)
    #expect(link.signals.map(\.seq) == [5, 6])
  }

  @Test("um pedido de outra conexão substitui o vínculo e avisa o anterior")
  func replacementAcrossConnections() {
    startRecording()
    request(linkA, from: 1)
    _ = sent.take()
    request(linkB, from: 2)
    #expect(
      messages == [
        .linkRevoked(linkID: linkA, reason: .relinkedElsewhere),
        .linkAck(linkID: linkB, sessionID: sessionIDText, collect: true, captionText: true),
      ])
    #expect(sent.messages.map(\.to) == [nil, 2])
  }

  @Test("a extensão ou a ponte desconhecida não recebe nada de volta ao mandar lixo")
  func garbageIsIgnored() {
    startRecording()
    link.receive(Data("não é json".utf8), from: 1)
    link.receive(Data(#"{"v":1,"type":"desconhecido"}"#.utf8), from: 1)
    #expect(sent.messages.isEmpty)
  }

  @Test("a versão errada recebe link.reject version")
  func wrongVersion() {
    link.receive(Data(#"{"v":2,"type":"hello"}"#.utf8), from: 1)
    #expect(messages == [.linkReject(linkID: nil, reason: .version)])
  }

  // MARK: Sinais

  private func signal(seq: Int, name: String, observedAt: Int64? = nil) -> Data {
    let observed = observedAt ?? Int64(clock.now().timeIntervalSince1970 * 1_000)
    return Data(
      #"{"v":1,"type":"signal","linkId":"\#(linkA)","sessionId":"\#(sessionIDText)","seq":\#(seq),"observedAt":\#(observed),"kind":"speaking","name":"\#(name)","state":"start"}"#
        .utf8)
  }

  @Test("os sinais aceitos vão para a lista da sessão e recomeçam na sessão seguinte")
  func signalsBelongToTheSession() {
    startRecording()
    request(linkA, from: 1)
    link.receive(signal(seq: 1, name: "Ana"), from: 1)
    link.receive(signal(seq: 2, name: "  Bia "), from: 1)
    #expect(link.signals.count == 2)
    #expect(link.signals.last?.payload == .speaking(name: "Bia", state: .start))

    link.sessionDidChange(to: .processing(step: .transcribing, progress: 0), sessionID: sessionID)
    link.sessionDidChange(to: .ready, sessionID: nil)
    startRecording()
    #expect(link.signals.isEmpty)
  }

  @Test("o timelineAt vem do início da sessão em relógio de parede")
  func timelineStartsAtSessionStart() {
    startRecording()
    request(linkA, from: 1)
    let start = Int64(clock.now().timeIntervalSince1970 * 1_000)
    clock.advance(12.5)
    link.receive(signal(seq: 1, name: "Ana", observedAt: start + 12_500), from: 1)
    #expect(abs((link.signals.first?.timelineAt ?? 0) - 12.5) < 1e-6)
  }

  @Test("o texto da legenda só segue com captionText ligado")
  func captionTextSetting() {
    link.captionText = false
    startRecording()
    request(linkA, from: 1)
    link.receive(
      Data(
        #"{"v":1,"type":"signal","linkId":"\#(linkA)","sessionId":"\#(sessionIDText)","seq":1,"observedAt":\#(Int64(clock.now().timeIntervalSince1970 * 1_000)),"kind":"caption","name":"Ana","text":"oi"}"#
          .utf8), from: 1)
    #expect(link.signals.first?.payload == .caption(name: "Ana", text: nil))
  }
}
