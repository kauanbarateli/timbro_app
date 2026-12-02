import Foundation
import Testing

@testable import TimbroKit

@MainActor
@Suite("Configurações: Claude Code")
struct ClaudeCodeModelTests {
  @Test(
    "a janela diz se achou o Claude Code e se há login",
    arguments: [
      (ClaudeStatus.ready, "Claude Code encontrado e com login"),
      (.loggedOut, "Claude Code encontrado, sem login. No Terminal: claude auth login"),
      (.notFound, "Claude Code não encontrado neste Mac"),
      (.unknown, "Claude Code encontrado; não deu para conferir o login"),
    ])
  func statusText(status: ClaudeStatus, text: String) async {
    let model = ClaudeCodeModel(check: { status })
    #expect(model.statusText == "Procurando o Claude Code…")

    await model.refresh()

    #expect(model.status == status)
    #expect(model.statusText == text)
  }
}
