import Foundation

/// A AssemblyAI, por HTTP direto (ticket 34): envia o áudio, cria o pedido, consulta o estado e apaga
/// depois. As páginas conferidas estão na evidência 34. A chave vai no cabeçalho `authorization`, sem
/// `Bearer`, e não se deixa imprimir.
public struct AssemblyAI: CloudTranscriber, CustomStringConvertible, CustomDebugStringConvertible,
  CustomReflectable
{
  public static func baseURL(for region: CloudRegion) -> URL {
    switch region {
    case .eu: URL(string: "https://api.eu.assemblyai.com")!
    case .us: URL(string: "https://api.assemblyai.com")!
    }
  }

  /// O item da chave no Keychain, separado do da Anthropic.
  public static let keychainService = "com.kauanbarateli.timbro.assemblyai-api"
  public static let keychainLabel = "Timbro: chave da API da AssemblyAI"

  public static func keychainVault() -> KeychainAPIKeyVault {
    KeychainAPIKeyVault(service: keychainService, label: keychainLabel)
  }

  /// O serviço aceita no máximo tantas palavras numa frase da lista de termos.
  static let maximumWordsPerTerm = 6
  /// E tantos termos no pedido, pelo modelo mais barato.
  static let maximumTerms = 200
  /// Limite de pedidos e servidor ocupado: mais duas tentativas.
  private static let retries = 2
  /// Uma espera pedida maior que esta não é esperada: o motor local assume.
  private static let longestWait: Duration = .seconds(30)
  /// Segundos sem o pedido andar. O prazo da reunião inteira é de quem chama.
  private static let uploadTimeout: TimeInterval = 120
  private static let requestTimeout: TimeInterval = 30

  private let key: String
  public let region: CloudRegion
  public let model: String
  private let baseURL: URL
  private let configuration: URLSessionConfiguration
  /// A espera antes de tentar de novo, quando o servidor não diz quanto: esta, depois o dobro.
  private let backoff: Duration

  /// `configuration` é efêmera por padrão: nada do pedido nem da resposta fica em cache no disco. Os
  /// testes e o modo falso põem um serviço falso nela e, nos testes, outra `baseURL`.
  public init(
    key: String, settings: CloudSettings = CloudSettings(), baseURL: URL? = nil,
    configuration: URLSessionConfiguration = .ephemeral, backoff: Duration = .seconds(2)
  ) {
    self.key = key
    region = settings.region
    model = settings.model
    self.baseURL = baseURL ?? Self.baseURL(for: settings.region)
    self.configuration = configuration
    self.backoff = backoff
  }

  public var description: String { "AssemblyAI(\(region.rawValue), \(model))" }
  public var debugDescription: String { description }
  public var customMirror: Mirror { Mirror(self, children: ["region": region, "model": model]) }

  // MARK: Pedidos

  @concurrent
  public func upload(_ file: URL) async throws -> String {
    var request = request("v2/upload", method: "POST", timeout: Self.uploadTimeout)
    request.setValue("application/octet-stream", forHTTPHeaderField: "content-type")
    guard let audio = try? Data(contentsOf: file) else { throw CloudError.audio }
    request.httpBody = audio
    let reply = try Self.decode(UploadReply.self, from: await call(request, retry: .transient))
    guard !reply.uploadUrl.isEmpty else { throw CloudError.badResponse }
    return reply.uploadUrl
  }

  @concurrent
  public func submit(_ upload: String, job: CloudJob) async throws -> String {
    var request = request("v2/transcript", method: "POST")
    request.setValue("application/json", forHTTPHeaderField: "content-type")
    let terms = Self.keyterms(from: job.terms)
    request.httpBody = try Self.encoder.encode(
      TranscriptRequest(
        audioUrl: upload, speechModels: [model], languageCode: Self.languageCode(job.language),
        speakerLabels: job.separatesVoices, keytermsPrompt: terms.isEmpty ? nil : terms,
        punctuate: true, formatText: true))
    // Um erro de servidor pode ter criado o pedido: repetir cobraria duas vezes. Só o limite de
    // pedidos, que não o criou, é tentado de novo.
    let reply = try Self.decode(
      TranscriptReply.self, from: await call(request, retry: .rateLimitOnly))
    if reply.status == "error" { throw Self.failure(of: reply) }
    guard let id = reply.id, Self.isIdentifier(id) else { throw CloudError.badResponse }
    return id
  }

  @concurrent
  public func status(of request: String) async throws -> CloudStatus {
    guard Self.isIdentifier(request) else { throw CloudError.notFound }
    // Quem consulta decide o que tentar de novo.
    let data = try await call(
      self.request("v2/transcript/\(request)", method: "GET"), retry: .never)
    let reply = try Self.decode(TranscriptReply.self, from: data)
    switch reply.status {
    case "queued", "processing": return .pending
    case "completed": return .completed(try Self.transcript(from: reply))
    case "error": throw Self.failure(of: reply)
    default: throw CloudError.badResponse
    }
  }

  @concurrent
  public func delete(_ request: String) async throws {
    guard Self.isIdentifier(request) else { return }
    do {
      _ = try await call(
        self.request("v2/transcript/\(request)", method: "DELETE"), retry: .transient)
    } catch CloudError.notFound {
      // Já não existe.
    }
  }

  /// Lista um pedido só: não envia áudio e não é cobrado, e o serviço recusa uma chave errada.
  @concurrent
  public func checkAccess() async throws {
    var request = request("v2/transcript", method: "GET")
    request.url?.append(queryItems: [URLQueryItem(name: "limit", value: "1")])
    let reply = try Self.decode(ListReply.self, from: await call(request, retry: .never))
    guard reply.transcripts != nil else { throw CloudError.badResponse }
  }

  private func request(_ path: String, method: String, timeout: TimeInterval = requestTimeout)
    -> URLRequest
  {
    var request = URLRequest(url: baseURL.appending(path: path), timeoutInterval: timeout)
    request.httpMethod = method
    request.setValue(key, forHTTPHeaderField: "authorization")
    return request
  }

  private enum Retry {
    case never, rateLimitOnly, transient

    func covers(_ failure: CloudError) -> Bool {
      switch self {
      case .never: false
      case .rateLimitOnly: failure == .rateLimited
      case .transient: failure == .rateLimited || failure == .unavailable
      }
    }
  }

  private func call(_ request: URLRequest, retry: Retry) async throws -> Data {
    let session = URLSession(configuration: configuration)
    defer { session.invalidateAndCancel() }
    var attempt = 0
    while true {
      do {
        let (data, response) = try await session.data(for: request, delegate: RefusedRedirects())
        guard let response = response as? HTTPURLResponse else { throw CloudError.badResponse }
        if response.statusCode == 200 { return data }
        Log.session.notice("Nuvem: HTTP \(response.statusCode, privacy: .public)")
        let failure = Self.failure(status: response.statusCode, body: data)
        guard attempt < Self.retries, retry.covers(failure) else { throw failure }
        let asked = response.value(forHTTPHeaderField: "retry-after")
          .flatMap(Double.init).map { Duration.seconds(max(0, $0)) }
        attempt += 1
        let wait = asked ?? backoff * attempt
        guard wait <= Self.longestWait else { throw failure }
        try await Task.sleep(for: wait)
      } catch {
        if Task.isCancelled { throw CancellationError() }
        throw CloudError.from(error)
      }
    }
  }

  // MARK: O que o serviço devolve

  /// O erro de um status que não é 200. Do corpo só se olha se fala em saldo: o texto não vai a
  /// lugar nenhum.
  static func failure(status: Int, body: Data) -> CloudError {
    let message = (try? decoder.decode(ErrorReply.self, from: body))?.error ?? ""
    if message.localizedCaseInsensitiveContains("balance") { return .insufficientFunds }
    switch status {
    case 401: return .unauthorized
    case 402: return .insufficientFunds
    case 403: return .forbidden
    case 404: return .notFound
    case 429: return .rateLimited
    case 500...599: return .unavailable
    case 400, 413, 415, 422: return .refused
    default: return .badResponse
    }
  }

  private static func failure(of reply: TranscriptReply) -> CloudError {
    let balance = reply.error?.localizedCaseInsensitiveContains("balance") == true
    return balance ? .insufficientFunds : .failedToTranscribe
  }

  /// Os tempos chegam em milissegundos. Com separação de vozes, cada fala (`utterances`) vira um
  /// turno, e as palavras dela, trechos; sem ela, as palavras da faixa viram trechos. Quem decide é o
  /// que veio: as falas só existem com a separação de vozes (os pedidos daqui não usam vários canais).
  static func transcript(from reply: TranscriptReply) throws -> CloudTranscript {
    let text = reply.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    let segmenter = WordSegmenter()
    var result = CloudTranscript()
    let utterances = reply.utterances ?? []
    if !utterances.isEmpty {
      for utterance in utterances {
        guard let speaker = utterance.speaker, !speaker.isEmpty,
          let span = span(utterance.start, utterance.end)
        else { throw CloudError.badResponse }
        result.turns.append(VoiceTurn(group: speaker, start: span.start, end: span.end))
        let words = try words(utterance.words ?? [])
        if words.isEmpty {
          result.segments.append(
            Segment(start: span.start, end: span.end, text: utterance.text ?? ""))
        } else {
          result.segments += segmenter.segments(from: words)
        }
      }
    } else {
      // Pedidas as vozes, há texto e não veio fala nenhuma: a resposta está incompleta.
      guard reply.speakerLabels != true || text.isEmpty else { throw CloudError.badResponse }
      let words = try words(reply.words ?? [])
      guard !words.isEmpty || text.isEmpty else { throw CloudError.badResponse }
      result.segments = segmenter.segments(from: words)
    }
    result.segments.sort { $0.start < $1.start }
    result.turns.sort { $0.start < $1.start }
    return result
  }

  private static func words(_ words: [TranscriptReply.Word]) throws -> [WordSegmenter.Word] {
    try words.map { word in
      guard let text = word.text, let span = span(word.start, word.end) else {
        throw CloudError.badResponse
      }
      return WordSegmenter.Word(text: text, start: span.start, end: span.end)
    }
  }

  private static func span(_ start: Double?, _ end: Double?) -> (
    start: TimeInterval, end: TimeInterval
  )? {
    guard let start, let end, start.isFinite, end.isFinite, start >= 0, end >= start else {
      return nil
    }
    return (start / 1_000, end / 1_000)
  }

  /// O identificador vai no caminho do endereço: só letras, números, hífen e sublinhado.
  static func isIdentifier(_ text: String) -> Bool {
    !text.isEmpty && text.count <= 100
      && text.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") }
  }

  // MARK: O pedido

  /// O código de idioma do serviço para o BCP 47 das instruções. O português não tem variante.
  static func languageCode(_ identifier: String) -> String {
    let parts = identifier.lowercased().split(whereSeparator: { $0 == "-" || $0 == "_" })
    guard let language = parts.first.map(String.init) else { return "pt" }
    guard language == "en" else { return language }
    switch parts.dropFirst().first(where: { $0.count == 2 }) {
    case "us": return "en_us"
    case "gb": return "en_uk"
    case "au": return "en_au"
    default: return "en"
    }
  }

  /// Os termos que o serviço aceita: frases de até seis palavras, até o limite.
  static func keyterms(from terms: [String]) -> [String] {
    Array(
      terms.filter {
        !$0.isEmpty && $0.split(whereSeparator: \.isWhitespace).count <= maximumWordsPerTerm
      }.prefix(maximumTerms))
  }

  private struct TranscriptRequest: Encodable {
    var audioUrl: String
    var speechModels: [String]
    var languageCode: String
    var speakerLabels: Bool
    var keytermsPrompt: [String]?
    var punctuate: Bool
    var formatText: Bool
  }

  struct UploadReply: Decodable {
    var uploadUrl: String
  }

  struct TranscriptReply: Decodable {
    struct Word: Decodable {
      var text: String?
      var start: Double?
      var end: Double?
    }
    struct Utterance: Decodable {
      var speaker: String?
      var start: Double?
      var end: Double?
      var text: String?
      var words: [Word]?
    }
    var id: String?
    var status: String?
    var error: String?
    var text: String?
    var speakerLabels: Bool?
    var words: [Word]?
    var utterances: [Utterance]?
  }

  private struct ListReply: Decodable {
    struct Item: Decodable {}
    var transcripts: [Item]?
  }

  private struct ErrorReply: Decodable {
    var error: String?
  }

  private static var decoder: JSONDecoder {
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    return decoder
  }

  private static var encoder: JSONEncoder {
    let encoder = JSONEncoder()
    encoder.keyEncodingStrategy = .convertToSnakeCase
    return encoder
  }

  private static func decode<Reply: Decodable>(_ type: Reply.Type, from data: Data) throws -> Reply
  {
    do {
      return try decoder.decode(type, from: data)
    } catch {
      throw CloudError.badResponse
    }
  }
}

extension AssemblyAI {
  /// Com a chave do cofre, lida agora. Pode esperar o macOS: não é para a thread principal.
  public static func resolve(
    _ settings: CloudSettings, vault: any APIKeyVault,
    configuration: URLSessionConfiguration = .ephemeral, backoff: Duration = .seconds(2)
  ) throws -> AssemblyAI {
    let stored: String?
    do {
      stored = try vault.read()
    } catch {
      let status = (error as? KeychainError)?.status ?? 0
      Log.session.error("Nuvem: Keychain \(status, privacy: .public)")
      throw CloudError.keychain
    }
    guard let key = stored, !key.isEmpty else { throw CloudError.missingKey }
    return AssemblyAI(key: key, settings: settings, configuration: configuration, backoff: backoff)
  }
}
