import Foundation
import TimbroKit
import os

/// A ponte do navegador no app: o Vínculo, o socket em `~/Library/Application Support/Timbro` e a
/// ligação com a sessão (especificação, seção 8). O app serve o socket desde que abre, com ou sem
/// gravação: sem gravação, a extensão recebe `idle` e o pedido de vínculo é recusado.
final class BridgeController {
  let link: TimbroKit.Link
  private let service: BridgeService

  private static let log = Logger(subsystem: "com.kauanbarateli.timbro", category: "bridge-app")

  /// Os modos `--render-*` desenham e encerram: não servem a ponte.
  static var shouldServe: Bool {
    !CommandLine.arguments.contains { $0.hasPrefix("--render-") }
  }

  init(session: Session) {
    link = TimbroKit.Link()
    service = BridgeService(server: BridgeServer(), link: link)
    session.link = link
  }

  func start() {
    do {
      try service.start()
      Self.log.info("Ponte servindo")
    } catch {
      // Um segundo Timbro, um caminho longo demais ou uma pasta sem acesso: o app continua
      // gravando, só sem extensão.
      Self.log.error("Ponte não subiu: \(String(describing: error), privacy: .public)")
    }
  }

  func stop() {
    service.stop()
  }
}
