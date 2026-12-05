import Foundation

/// Os serviços de transcrição na nuvem (ticket 34). O primeiro, e por ora o único, é a AssemblyAI;
/// outros entram atrás do mesmo `CloudTranscriber`.
public enum CloudService: String, Codable, CaseIterable, Sendable {
  case assemblyAI = "assemblyai"

  public var displayName: String {
    switch self {
    case .assemblyAI: "AssemblyAI"
    }
  }
}

/// Onde o serviço processa e guarda o áudio.
public enum CloudRegion: String, Codable, CaseIterable, Sendable {
  case eu, us

  public var displayName: String {
    switch self {
    case .eu: "União Europeia"
    case .us: "Estados Unidos"
    }
  }

  /// Para o meio de uma frase.
  var inSentence: String {
    switch self {
    case .eu: "na União Europeia"
    case .us: "nos Estados Unidos"
    }
  }
}

/// A nuvem como ela estava ao iniciar a gravação: o serviço, a região e o modelo. Congelada no
/// manifesto da sessão, como o motor local: mudar as Configurações no meio só vale para a próxima.
public struct CloudSettings: Codable, Equatable, Sendable {
  /// O modelo mais barato que cobre pt-BR com separação de vozes.
  public static let defaultModel = "universal-2"
  /// A região padrão: mesmo preço, e o que passa por ela não treina modelos (veja a evidência 34).
  public static let defaultRegion = CloudRegion.eu

  public var service: CloudService
  public var region: CloudRegion
  public var model: String

  public init(
    service: CloudService = .assemblyAI, region: CloudRegion = CloudSettings.defaultRegion,
    model: String = CloudSettings.defaultModel
  ) {
    self.service = service
    self.region = region
    self.model = model
  }
}

/// Uma faixa a transcrever.
public struct CloudJob: Equatable, Sendable {
  /// O idioma de Instruções, em BCP 47. Cada serviço o traduz para o código dele.
  public var language: String
  /// Pedir quem fala em cada trecho. Só a faixa remota: o microfone é sempre **Você**.
  public var separatesVoices: Bool
  /// Os **Nomes e termos preferidos**.
  public var terms: [String]

  public init(language: String, separatesVoices: Bool, terms: [String]) {
    self.language = language
    self.separatesVoices = separatesVoices
    self.terms = terms
  }
}

/// O que o serviço devolve de uma faixa: os trechos com tempo e, quando pediu separação, os turnos
/// por voz, no formato que a montagem já usa (`VoiceTurn`).
public struct CloudTranscript: Codable, Equatable, Sendable {
  public var segments: [Segment]
  public var turns: [VoiceTurn]

  public init(segments: [Segment] = [], turns: [VoiceTurn] = []) {
    self.segments = segments
    self.turns = turns
  }

  /// As falas e as vezes que o serviço leu numa cópia cortada, nos instantes da faixa.
  func restored(by map: TimeMap?) -> CloudTranscript {
    guard let map else { return self }
    return CloudTranscript(
      segments: map.restore(segments),
      turns: turns.map { turn in
        let span = map.restore(start: turn.start, end: turn.end)
        return VoiceTurn(group: turn.group, start: span.start, end: span.end)
      })
  }
}

public enum CloudStatus: Equatable, Sendable {
  /// Na fila ou processando.
  case pending
  case completed(CloudTranscript)
}

/// Um serviço de transcrição na nuvem. Todas as chamadas falham com `CloudError`.
public protocol CloudTranscriber: Sendable {
  /// Envia o áudio e devolve a referência que `submit` usa.
  func upload(_ file: URL) async throws -> String
  /// Cria o pedido de transcrição do áudio enviado e devolve o identificador dele.
  func submit(_ upload: String, job: CloudJob) async throws -> String
  /// O estado do pedido. Um pedido que o serviço não conseguiu transcrever falha com `rejected`.
  func status(of request: String) async throws -> CloudStatus
  /// Apaga no serviço a transcrição e o áudio dela. Um pedido que já não existe vale como apagado.
  func delete(_ request: String) async throws
  /// **Testar**: confere a chave sem enviar áudio e sem gastar.
  func checkAccess() async throws
}

/// Por que a nuvem não serviu. O motivo vai ao painel; o código, ao log. Nada do que o serviço
/// escreveu na resposta fica aqui.
public enum CloudError: Error, Equatable, Sendable, LocalizedError {
  case missingKey
  case keychain
  case unauthorized
  case forbidden
  case rateLimited
  case insufficientFunds
  case unavailable
  case offline
  case timedOut
  case notFound
  /// O serviço recusou o pedido (um parâmetro que ele não aceita).
  case refused
  case badResponse
  /// O pedido foi aceito, mas o serviço não conseguiu transcrever o áudio.
  case failedToTranscribe
  /// A faixa não virou o áudio compactado do envio.
  case audio

  /// A frase do motivo, como o painel a mostra.
  public var errorDescription: String? {
    switch self {
    case .missingKey: "Falta a chave da AssemblyAI."
    case .keychain: "O Keychain não entregou a chave."
    case .unauthorized: "A AssemblyAI recusou a chave."
    case .forbidden: "A AssemblyAI negou o acesso."
    case .rateLimited: "A AssemblyAI limitou os pedidos."
    case .insufficientFunds: "A conta da AssemblyAI está sem saldo."
    case .unavailable: "O serviço está fora do ar."
    case .offline: "Sem conexão com a AssemblyAI."
    case .timedOut: "O tempo esgotou."
    case .notFound: "O pedido sumiu do serviço."
    case .refused: "A AssemblyAI recusou o pedido."
    case .badResponse: "A resposta veio ruim."
    case .failedToTranscribe: "A AssemblyAI não conseguiu transcrever o áudio."
    case .audio: "Não deu para preparar o áudio do envio."
    }
  }

  public var message: String { errorDescription ?? "" }

  /// O código do erro, para o log público.
  var logCode: String {
    switch self {
    case .missingKey: "missingKey"
    case .keychain: "keychain"
    case .unauthorized: "unauthorized"
    case .forbidden: "forbidden"
    case .rateLimited: "rateLimited"
    case .insufficientFunds: "insufficientFunds"
    case .unavailable: "unavailable"
    case .offline: "offline"
    case .timedOut: "timedOut"
    case .notFound: "notFound"
    case .refused: "refused"
    case .badResponse: "badResponse"
    case .failedToTranscribe: "failedToTranscribe"
    case .audio: "audio"
    }
  }

  /// Se vale perguntar de novo pelo mesmo pedido: o problema é do caminho, não dele.
  var isTransient: Bool {
    switch self {
    case .offline, .timedOut, .unavailable, .rateLimited: true
    default: false
    }
  }

  /// O que a rede ou o código lançou, só como categoria.
  static func from(_ error: any Error) -> CloudError {
    switch error {
    case let error as CloudError: error
    case let error as URLError where error.code == .timedOut: .timedOut
    case is URLError: .offline
    default: .badResponse
    }
  }
}
