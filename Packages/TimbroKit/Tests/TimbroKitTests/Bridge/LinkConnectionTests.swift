import Foundation
import Testing

@testable import TimbroKit

@Suite("Vínculo · extensão conectada")
@MainActor
struct LinkConnectionTests {
  private let link = Link(captionText: true, clock: ManualClock())

  private func hello(from connection: ConnectionID, browser: String?) {
    let field = browser.map { #","browser":"\#($0)""# } ?? ""
    link.receive(
      Data(#"{"v":1,"type":"hello"\#(field),"extensionVersion":"0.1.0"}"#.utf8), from: connection)
  }

  @Test("sem hello não há extensão conectada")
  func startsDisconnected() {
    #expect(link.connection == .none)
  }

  @Test("o hello conecta, com o navegador que a extensão disse, e fechar a conexão desconecta")
  func helloConnectsAndCloseDisconnects() {
    hello(from: 1, browser: "firefox")
    #expect(link.connection == .connected(.firefox))
    #expect(link.presence == .none)

    link.connectionClosed(1)
    #expect(link.connection == .none)
  }

  @Test("um hello sem navegador também conta como conectado")
  func helloWithoutBrowser() {
    hello(from: 1, browser: nil)
    #expect(link.connection == .connected(nil))
  }

  @Test("com duas conexões, só fica desconectado quando as duas fecham")
  func twoConnections() {
    hello(from: 1, browser: "firefox")
    hello(from: 2, browser: "firefox")
    link.connectionClosed(1)
    #expect(link.connection == .connected(.firefox))
    link.connectionClosed(2)
    #expect(link.connection == .none)
  }
}
