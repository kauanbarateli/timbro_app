import Foundation
import Testing

@testable import TimbroKit

/// Um Markdown gerado pelo próprio `MarkdownRenderer`, para as bordas que os arquivos-ouro não
/// cobrem (nomes que o YAML precisa de aspas, versões da mesma sessão).
private func rendered(
  title: String, session: UUID = UUID(),
  startedAt: Date = Date(timeIntervalSince1970: 1_796_000_000),
  source: String = "Microfone", speakers: [Speaker] = [.you()], text: String = "Olá.",
  version: Int = 1, reviewed: Bool = false
) -> String {
  var document = SessionDocument(
    sessionID: session, title: title, startedAt: startedAt, duration: 90, sourceLabel: source,
    speakers: speakers,
    utterances: [Utterance(start: 1, end: 3, text: text, speakerID: speakers[0].id, flags: [])],
    gaps: [])
  document.version = version
  document.reviewed = reviewed
  return MarkdownRenderer.render(document, timeZone: TimeZone(identifier: "America/Sao_Paulo")!)
}

private func meetings(_ reply: MCPReply) throws -> [[String: Any]] {
  try #require(try reply.jsonText()["meetings"] as? [[String: Any]])
}

@Suite("Servidor MCP: listar reuniões")
struct MCPListMeetingsTests {
  @Test("uma reunião vem com o front matter inteiro e o título")
  func listsTheFrontMatter() throws {
    let bench = try MCPBench()
    try bench.addGolden("reuniao-com-participantes", as: "Revisão de produto.md")

    let reply = try bench.server().call("list_meetings")
    #expect(!reply.isToolError)
    #expect(try reply.jsonText()["total"] as? Int == 1)
    let meeting = try #require(try meetings(reply).first)
    #expect(meeting["id"] as? String == "7f9c2e1a-3b4d-4c5e-9f60-1a2b3c4d5e6f")
    #expect(meeting["title"] as? String == "Revisão de produto")
    #expect(meeting["date"] as? String == "2026-12-01T14:03:22-03:00")
    #expect(meeting["duration"] as? String == "00:42:10")
    #expect(meeting["source"] as? String == "Google Meet · Firefox")
    #expect(meeting["speakers"] as? [String] == ["Kauan", "Bernardo", "Participante 2"])
    #expect(meeting["reviewed"] as? Bool == false)
    #expect(meeting["file"] as? String == "Revisão de produto.md")
  }

  @Test("nomes entre aspas no front matter voltam como foram ditos")
  func unquotesFrontMatter() throws {
    let bench = try MCPBench()
    let speakers = [
      Speaker.you(name: #"Ana: "a chefe""#),
      Speaker(id: "voz-1", kind: .voiceGroup(1), provisionalLabel: "Silva, João"),
    ]
    try bench.write(
      rendered(title: "Aspas", source: "true", speakers: speakers), as: "Aspas.md")

    let meeting = try #require(try meetings(try bench.server().call("list_meetings")).first)
    #expect(meeting["speakers"] as? [String] == [#"Ana: "a chefe""#, "Silva, João"])
    #expect(meeting["source"] as? String == "true")
  }

  @Test("só entram os Markdown do Timbro, no topo da pasta de destino")
  func ignoresEverythingElse() throws {
    let bench = try MCPBench()
    try bench.write(rendered(title: "Vale"), as: "Vale.md")
    try bench.write("# Minhas notas\n\nsenha do banco", as: "Notas.md")
    try bench.write("---\ntitle: outro app\n---\n\n# Outro", as: "Outro app.md")
    try bench.write(rendered(title: "Texto"), as: "Texto.txt")
    try bench.write(rendered(title: "Escondida"), as: ".Escondida.md")
    try bench.write(
      rendered(title: "Funda"), as: "Funda.md",
      in: bench.destination.appending(path: "arquivo", directoryHint: .isDirectory))
    let outside = bench.root.appending(path: "fora", directoryHint: .isDirectory)
    try bench.write(rendered(title: "De fora"), as: "De fora.md", in: outside)
    try FileManager.default.createSymbolicLink(
      at: bench.destination.appending(path: "Atalho.md"),
      withDestinationURL: outside.appending(path: "De fora.md"))

    let reply = try bench.server().call("list_meetings")
    #expect(try meetings(reply).compactMap { $0["title"] as? String } == ["Vale"])
  }

  @Test("da mais nova para a mais antiga, com limite e offset")
  func sortsAndPaginates() throws {
    let bench = try MCPBench()
    for (index, title) in ["Antiga", "Do meio", "Nova"].enumerated() {
      try bench.write(
        rendered(
          title: title,
          startedAt: Date(timeIntervalSince1970: 1_796_000_000 + Double(index) * 86_400)),
        as: "\(title).md")
    }
    let server = bench.server()

    let first = try server.call("list_meetings", ["limit": 2])
    #expect(try meetings(first).compactMap { $0["title"] as? String } == ["Nova", "Do meio"])
    #expect(try first.jsonText()["total"] as? Int == 3)
    let rest = try server.call("list_meetings", ["limit": 2, "offset": 2])
    #expect(try meetings(rest).compactMap { $0["title"] as? String } == ["Antiga"])
    #expect(try meetings(try server.call("list_meetings", ["offset": 9])).isEmpty)
  }

  @Test("a revisão e o arquivo editado contam como uma reunião só, pela versão mais nova")
  func groupsVersionsOfASession() throws {
    let bench = try MCPBench()
    let session = UUID()
    try bench.write(rendered(title: "Sprint", session: session), as: "Sprint.md")
    try bench.write(
      rendered(title: "Sprint", session: session, version: 2, reviewed: true),
      as: "Sprint (revisado).md")

    let listed = try meetings(try bench.server().call("list_meetings"))
    #expect(listed.count == 1)
    #expect(listed.first?["file"] as? String == "Sprint (revisado).md")
    #expect(listed.first?["reviewed"] as? Bool == true)
    #expect(listed.first?["other_files"] as? [String] == ["Sprint.md"])
  }

  @Test("a pasta é relida a cada pedido")
  func rereadsTheFolder() throws {
    let bench = try MCPBench()
    let server = bench.server()
    #expect(try meetings(try server.call("list_meetings")).isEmpty)
    try bench.write(rendered(title: "Depois"), as: "Depois.md")
    #expect(try meetings(try server.call("list_meetings")).count == 1)
  }

  @Test("pasta que não existe vira um erro da ferramenta, sem caminho")
  func missingFolder() throws {
    let bench = try MCPBench(createDestination: false)
    let reply = try bench.server().call("list_meetings")
    #expect(reply.isToolError)
    let message = try #require(reply.texts.first)
    #expect(message.contains("pasta de destino"))
    #expect(!message.contains(bench.root.lastPathComponent))
    #expect(!reply.raw.contains(bench.root.lastPathComponent))
  }

  @Test("nenhuma resposta leva o caminho das pastas")
  func neverLeaksThePath() throws {
    let bench = try MCPBench()
    try bench.addGolden("reuniao-com-participantes", as: "Revisão de produto.md")
    let reply = try bench.server().call("list_meetings")
    #expect(!reply.raw.contains(bench.root.lastPathComponent))
  }

  @Test(
    "argumento fora do esquema vira um erro da ferramenta, para o modelo corrigir",
    arguments: [#"{"limit":0}"#, #"{"limit":201}"#, #"{"limit":"dez"}"#, #"{"offset":-1}"#])
  func invalidArguments(arguments: String) throws {
    let bench = try MCPBench()
    let reply = try #require(
      try bench.server().send(
        #"{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"list_meetings","arguments":"#
          + arguments + "}}"))
    #expect(reply.isToolError)
    #expect(reply.errorCode == nil)
  }
}

@Suite("Servidor MCP: ler uma reunião")
struct MCPReadMeetingTests {
  @Test("pelo id ou pelo nome do arquivo, vem o Markdown como está no disco")
  func returnsTheFile() throws {
    let bench = try MCPBench()
    try bench.addGolden("reuniao-com-participantes", as: "Revisão de produto.md")
    let expected = try golden("reuniao-com-participantes")
    let server = bench.server()

    let byID = try server.call("read_meeting", ["id": "7F9C2E1A-3B4D-4C5E-9F60-1A2B3C4D5E6F"])
    #expect(!byID.isToolError)
    #expect(byID.texts == [expected])
    let byName = try server.call("read_meeting", ["id": "Revisão de produto.md"])
    #expect(byName.texts == [expected])
  }

  @Test("o id escolhe a versão que vale; o nome do arquivo escolhe aquele arquivo")
  func readsTheCurrentVersion() throws {
    let bench = try MCPBench()
    let session = UUID()
    try bench.write(rendered(title: "Sprint", session: session, text: "Rascunho."), as: "Sprint.md")
    try bench.write(
      rendered(title: "Sprint", session: session, text: "Revisado.", version: 2),
      as: "Sprint (revisado).md")
    let server = bench.server()

    let current = try server.call("read_meeting", ["id": session.uuidString])
    #expect(current.texts.first?.contains("Revisado.") == true)
    let older = try server.call("read_meeting", ["id": "Sprint.md"])
    #expect(older.texts.first?.contains("Rascunho.") == true)
  }

  @Test("uma reunião longa vem em partes, cortadas em fim de linha, que juntas são o arquivo")
  func paginates() throws {
    let bench = try MCPBench()
    try bench.addGolden("reuniao-com-participantes", as: "Longa.md")
    let expected = try golden("reuniao-com-participantes")
    let server = bench.server(pageCharacters: 120)

    var offset = 0
    var parts: [String] = []
    for _ in 0..<20 {
      let reply = try server.call("read_meeting", ["id": "Longa.md", "offset": offset])
      let texts = reply.texts
      parts.append(try #require(texts.first))
      guard texts.count == 2 else { break }
      #expect(texts[0].hasSuffix("\n"))
      let note = texts[1]
      let next = try #require(note.firstMatch(of: /offset=(\d+)/)).output.1
      offset = try #require(Int(next))
    }
    #expect(parts.count > 2)
    #expect(parts.allSatisfy { $0.count <= 120 })
    #expect(parts.joined() == expected)
  }

  @Test("uma linha maior que a página é cortada no meio, sem travar a leitura")
  func paginatesAGiantLine() throws {
    let bench = try MCPBench()
    try bench.write(
      rendered(title: "Gigante", text: String(repeating: "a", count: 500)), as: "G.md")
    let reply = try bench.server(pageCharacters: 100).call(
      "read_meeting", ["id": "G.md", "offset": 300])
    #expect(reply.texts.first?.count == 100)
    #expect(reply.texts.count == 2)
  }

  @Test("offset depois do fim é um erro que diz o tamanho")
  func offsetPastTheEnd() throws {
    let bench = try MCPBench()
    try bench.addGolden("sem-falas", as: "Vazia.md")
    let reply = try bench.server().call("read_meeting", ["id": "Vazia.md", "offset": 100_000])
    #expect(reply.isToolError)
    #expect(reply.texts.first?.contains("caracteres") == true)
  }

  @Test(
    "o que não é uma reunião não se lê, nem por caminho",
    arguments: [
      "Notas.md", "../fora/De fora.md", "/etc/hosts", "De fora.md", "Atalho.md",
      "00000000-0000-0000-0000-000000000000",
    ])
  func refusesEverythingElse(id: String) throws {
    let bench = try MCPBench()
    try bench.write("# Minhas notas\n\nsegredo", as: "Notas.md")
    let outside = bench.root.appending(path: "fora", directoryHint: .isDirectory)
    try bench.write(rendered(title: "De fora", text: "segredo"), as: "De fora.md", in: outside)
    try FileManager.default.createSymbolicLink(
      at: bench.destination.appending(path: "Atalho.md"),
      withDestinationURL: outside.appending(path: "De fora.md"))

    let reply = try bench.server().call("read_meeting", ["id": id])
    #expect(reply.isToolError)
    #expect(!reply.raw.contains("segredo"))
    #expect(!reply.raw.contains(bench.root.lastPathComponent))
  }

  @Test("sem id, a ferramenta explica o que falta")
  func requiresAnID() throws {
    let bench = try MCPBench()
    let reply = try bench.server().call("read_meeting")
    #expect(reply.isToolError)
    #expect(reply.texts.first?.contains("id") == true)
  }
}

@Suite("Servidor MCP: buscar nas reuniões")
struct MCPSearchMeetingsTests {
  private func matches(_ reply: MCPReply) throws -> [[String: Any]] {
    try #require(try reply.jsonText()["matches"] as? [[String: Any]])
  }

  @Test("acha a fala sem ligar para maiúsculas nem acentos, com horário e falante")
  func findsAnUtterance() throws {
    let bench = try MCPBench()
    try bench.addGolden("reuniao-com-participantes", as: "Revisão de produto.md")

    let reply = try bench.server().call("search_meetings", ["query": "PROTOTIPO"])
    let match = try #require(try matches(reply).first)
    #expect(try matches(reply).count == 1)
    #expect(match["time"] as? String == "00:02:13")
    #expect(match["speaker"] as? String == "Kauan")
    #expect(match["text"] as? String == "Vamos revisar o protótipo.")
    #expect(match["title"] as? String == "Revisão de produto")
    #expect(match["id"] as? String == "7f9c2e1a-3b4d-4c5e-9f60-1a2b3c4d5e6f")
    #expect(match["file"] as? String == "Revisão de produto.md")
  }

  @Test("todas as palavras precisam estar na mesma fala")
  func requiresEveryWord() throws {
    let bench = try MCPBench()
    try bench.addGolden("reuniao-com-participantes", as: "R.md")
    let server = bench.server()
    #expect(try matches(try server.call("search_meetings", ["query": "versão amanhã"])).count == 1)
    #expect(try matches(try server.call("search_meetings", ["query": "protótipo amanhã"])).isEmpty)
  }

  @Test("o nome de quem fala e o título também são achados")
  func findsSpeakersAndTitles() throws {
    let bench = try MCPBench()
    try bench.addGolden("reuniao-com-participantes", as: "R.md")
    let server = bench.server()

    let speaker = try matches(try server.call("search_meetings", ["query": "bernardo"]))
    #expect(speaker.map { $0["text"] as? String } == ["Envio a primeira versão amanhã."])
    let title = try matches(try server.call("search_meetings", ["query": "produto"]))
    #expect(title.count == 1)
    #expect(title.first?["time"] == nil)
    #expect(title.first?["title"] as? String == "Revisão de produto")
  }

  @Test("lacunas e o que a pessoa escreveu no arquivo entram; o front matter não")
  func searchesTheBodyOnly() throws {
    let bench = try MCPBench()
    try bench.write(
      try golden("reuniao-com-participantes") + "\n## Minhas notas\n\nCombinado o orçamento.\n",
      as: "R.md")
    let server = bench.server()
    #expect(try matches(try server.call("search_meetings", ["query": "orçamento"])).count == 1)
    #expect(try matches(try server.call("search_meetings", ["query": "indisponível"])).count == 1)
    #expect(try matches(try server.call("search_meetings", ["query": "revisado"])).isEmpty)
    #expect(try matches(try server.call("search_meetings", ["query": "firefox"])).isEmpty)
  }

  @Test("o limite corta e avisa quantos trechos há")
  func limitsResults() throws {
    let bench = try MCPBench()
    try bench.addGolden("reuniao-com-participantes", as: "R.md")
    let reply = try bench.server().call("search_meetings", ["query": "a", "limit": 2])
    #expect(try matches(reply).count == 2)
    #expect(try reply.jsonText()["truncated"] as? Bool == true)
    #expect(try #require(try reply.jsonText()["total_matches"] as? Int) > 2)
  }

  @Test("um trecho longo é encurtado em volta do que foi achado")
  func shortensLongText() throws {
    let bench = try MCPBench()
    let long =
      String(repeating: "lorem ", count: 300) + "agulha " + String(repeating: "ipsum ", count: 300)
    try bench.write(rendered(title: "Longa", text: long), as: "L.md")
    let match = try #require(
      try matches(try bench.server().call("search_meetings", ["query": "agulha"])).first)
    let text = try #require(match["text"] as? String)
    #expect(text.contains("agulha"))
    #expect(text.count <= 410)
    #expect(text.hasPrefix("…") && text.hasSuffix("…"))
  }

  @Test("busca vazia é um erro da ferramenta")
  func requiresAQuery() throws {
    let bench = try MCPBench()
    #expect(try bench.server().call("search_meetings", ["query": "  "]).isToolError)
    #expect(try bench.server().call("search_meetings").isToolError)
  }
}
