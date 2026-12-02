import Foundation

/// As três ferramentas do conector: o que o cliente vê (nome, descrição, esquema) e o que cada
/// uma responde.
struct MeetingTools: Sendable {
  let library: MeetingLibrary
  let pageCharacters: Int

  private static var readOnly: [String: Any] {
    [
      "readOnlyHint": true, "destructiveHint": false, "idempotentHint": true,
      "openWorldHint": false,
    ]
  }

  static var definitions: [[String: Any]] {
    [
      definition(
        "list_meetings", title: "Listar reuniões",
        description: "Lista as reuniões salvas pelo Timbro neste Mac, da mais nova para a mais "
          + "antiga: id, título, data, duração, origem, falantes, se foi revisada e o nome do "
          + "arquivo.",
        properties: [
          "limit": integer("Quantas devolver (padrão 30).", minimum: 1, maximum: 200),
          "offset": integer("Quantas pular, para ver as mais antigas.", minimum: 0),
        ]),
      definition(
        "read_meeting", title: "Ler reunião",
        description: "Devolve o Markdown de uma reunião: front matter e transcrição, com quem "
          + "falou e quando. Reuniões longas vêm em partes: a resposta diz o offset da próxima.",
        properties: [
          "id": [
            "type": "string", "description": "O id ou o nome do arquivo, como em list_meetings.",
          ],
          "offset": integer("De que caractere continuar (padrão 0).", minimum: 0),
        ], required: ["id"]),
      definition(
        "search_meetings", title: "Buscar nas reuniões",
        description: "Procura palavras nas reuniões salvas, sem diferenciar maiúsculas nem "
          + "acentos. Uma fala casa quando tem todas as palavras. Devolve reunião, horário, "
          + "falante e trecho.",
        properties: [
          "query": ["type": "string", "description": "As palavras a procurar."],
          "limit": integer("Quantos trechos devolver (padrão 20).", minimum: 1, maximum: 100),
        ], required: ["query"]),
    ]
  }

  private static func definition(
    _ name: String, title: String, description: String, properties: [String: Any],
    required: [String] = []
  ) -> [String: Any] {
    var schema: [String: Any] = [
      "type": "object", "properties": properties, "additionalProperties": false,
    ]
    if !required.isEmpty { schema["required"] = required }
    var annotations = readOnly
    annotations["title"] = title
    return [
      "name": name, "title": title, "description": description, "inputSchema": schema,
      "annotations": annotations,
    ]
  }

  private static func integer(_ description: String, minimum: Int, maximum: Int? = nil)
    -> [String: Any]
  {
    var schema: [String: Any] = ["type": "integer", "description": description, "minimum": minimum]
    if let maximum { schema["maximum"] = maximum }
    return schema
  }

  // MARK: Chamada

  /// O resultado de `tools/call`. Uma ferramenta que não existe é erro do protocolo; o que dá
  /// errado numa que existe (argumento, pasta, reunião) volta com `isError`, para o modelo ler.
  func call(_ name: String, arguments: [String: Any]) throws -> [String: Any] {
    let run: (ToolArguments) throws -> [String]
    switch name {
    case "list_meetings": run = list
    case "read_meeting": run = read
    case "search_meetings": run = search
    default: throw RPCError.invalidParams("ferramenta desconhecida")
    }
    Log.mcp.info("Ferramenta \(name, privacy: .public)")
    do {
      return Self.result(try run(ToolArguments(arguments)), isError: false)
    } catch let error as ToolError {
      return Self.result([error.message], isError: true)
    } catch MeetingLibraryError.folderMissing {
      return Self.result(
        [
          "A pasta de destino das reuniões não existe: nenhuma reunião foi salva ainda, ou a "
            + "pasta mudou. Confira em Timbro › Configurações › Arquivos."
        ], isError: true)
    } catch MeetingLibraryError.folderUnreadable {
      return Self.result(
        [
          "Sem acesso à pasta de destino das reuniões. Confira em Timbro › Configurações › "
            + "Arquivos e, se o macOS perguntar, permita que o app da IA acesse a pasta."
        ],
        isError: true)
    }
  }

  private static func result(_ texts: [String], isError: Bool) -> [String: Any] {
    ["content": texts.map { ["type": "text", "text": $0] }, "isError": isError]
  }

  // MARK: list_meetings

  private func list(_ arguments: ToolArguments) throws -> [String] {
    try arguments.expect(["limit", "offset"])
    let limit = try arguments.integer("limit", in: 1...200) ?? 30
    let offset = try arguments.integer("offset", in: 0...Int.max) ?? 0
    let meetings = try library.meetings()
    return [
      try Self.json([
        "total": meetings.count, "offset": offset,
        "meetings": meetings.dropFirst(offset).prefix(limit).map(Self.summary),
      ])
    ]
  }

  private static func summary(_ meeting: Meeting) -> [String: Any] {
    let markdown = meeting.main.markdown
    var summary: [String: Any] = [
      "id": meeting.id, "title": meeting.main.title, "date": markdown.date,
      "duration": markdown.duration, "source": markdown.source, "speakers": markdown.speakers,
      "reviewed": markdown.reviewed, "file": meeting.main.name,
    ]
    if !meeting.otherFiles.isEmpty { summary["other_files"] = meeting.otherFiles }
    return summary
  }

  // MARK: read_meeting

  private func read(_ arguments: ToolArguments) throws -> [String] {
    try arguments.expect(["id", "offset"])
    let id = try arguments.string("id")
    let offset = try arguments.integer("offset", in: 0...Int.max) ?? 0
    let text = try file(id: id).text
    let total = text.count
    guard offset < total else {
      throw ToolError(message: "O offset passou do fim: o arquivo tem \(total) caracteres.")
    }
    var page = text.dropFirst(offset).prefix(pageCharacters)
    if page.endIndex < text.endIndex, let newline = page.lastIndex(where: \.isNewline) {
      // Corta no fim de uma linha, para nenhuma fala sair pela metade.
      page = page[...newline]
    }
    guard page.endIndex < text.endIndex else { return [String(page)] }
    let next = offset + page.count
    return [
      String(page),
      "Parte da reunião: caracteres \(offset) a \(next) de \(total). Para continuar, chame "
        + "read_meeting com o mesmo id e offset=\(next).",
    ]
  }

  /// O arquivo pedido: pelo id da sessão, o que vale; pelo nome, aquele. O nome só é comparado
  /// com os arquivos reconhecidos, nunca vira caminho.
  private func file(id: String) throws -> MeetingFile {
    let files = try library.files()
    let found =
      UUID(uuidString: id).flatMap { session in
        MeetingLibrary.meetings(from: files).first { $0.main.markdown.sessionID == session }?.main
      } ?? files.first { $0.name == id }
    guard let found else {
      throw ToolError(
        message: "Não há reunião com esse id. Use list_meetings para ver as reuniões salvas.")
    }
    return found
  }

  // MARK: search_meetings

  private func search(_ arguments: ToolArguments) throws -> [String] {
    try arguments.expect(["query", "limit"])
    let query = try arguments.string("query")
    let limit = try arguments.integer("limit", in: 1...100) ?? 20
    let matches = MeetingSearch.matches(for: query, in: try library.meetings())
    return [
      try Self.json([
        "query": query, "total_matches": matches.count, "truncated": matches.count > limit,
        "matches": matches.prefix(limit).map(Self.entry),
      ])
    ]
  }

  private static func entry(_ match: MeetingMatch) -> [String: Any] {
    var entry: [String: Any] = [
      "id": match.meeting.id, "title": match.meeting.main.title,
      "date": match.meeting.main.markdown.date, "file": match.meeting.main.name,
      "text": match.text,
    ]
    if let time = match.time { entry["time"] = time }
    if let speaker = match.speaker { entry["speaker"] = speaker }
    return entry
  }

  private static func json(_ object: [String: Any]) throws -> String {
    let data = try JSONSerialization.data(
      withJSONObject: object, options: [.sortedKeys, .withoutEscapingSlashes])
    return String(decoding: data, as: UTF8.self)
  }
}

/// O que deu errado numa ferramenta, em palavras que o modelo e a pessoa entendem. Nunca leva
/// caminho de arquivo.
struct ToolError: Error {
  let message: String
}

/// Os argumentos de uma chamada, conferidos contra o esquema.
struct ToolArguments {
  private let values: [String: Any]

  init(_ values: [String: Any]) {
    self.values = values
  }

  func expect(_ names: Set<String>) throws {
    guard Set(values.keys).isSubset(of: names) else {
      throw ToolError(
        message: "Argumento desconhecido. Esta ferramenta aceita: "
          + names.sorted().joined(separator: ", ") + ".")
    }
  }

  func integer(_ name: String, in range: ClosedRange<Int>) throws -> Int? {
    guard let value = values[name], !(value is NSNull) else { return nil }
    guard let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID(),
      let integer = Int(exactly: number.doubleValue), range.contains(integer)
    else {
      let upper = range.upperBound == Int.max ? "" : " até \(range.upperBound)"
      throw ToolError(
        message: "\"\(name)\" precisa ser um número inteiro de \(range.lowerBound)\(upper).")
    }
    return integer
  }

  func string(_ name: String) throws -> String {
    guard let value = values[name] as? String,
      !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    else { throw ToolError(message: "Falta o argumento \"\(name)\".") }
    return value
  }
}
