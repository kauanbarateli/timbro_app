import Foundation

/// Tudo de fora de que a sessão depende. Os testes trocam cada peça por uma falsa.
public struct SessionConfiguration: Sendable {
  public var clock: any SessionClock
  public var permissions: any PermissionProvider
  /// Cria a fonte do microfone para o dispositivo escolhido (`nil` é o padrão do sistema).
  public var makeMicrophone: @Sendable (_ deviceUID: String?) -> any AudioSource
  /// Cria a fonte da faixa remota para o app escolhido e o método de captura.
  public var makeMeetingAudio:
    @Sendable (_ app: SourceApp, _ method: CaptureMethod) -> any AudioSource
  /// Como o áudio da origem é capturado. O tap é o padrão e o ScreenCaptureKit a alternativa.
  public var captureMethod: CaptureMethod
  /// Quando e com que frequência a sessão confere se a faixa remota tem som.
  public var levelCheck: LevelCheck
  public var transcriber: any Transcriber
  /// Separa as vozes da faixa remota (ticket 09). `nil` deixa toda a faixa como **Participante 1**.
  public var diarizer: (any Diarizer)?
  /// O nome da outra pessoa numa chamada individual, lido quando o processamento começa, porque a
  /// pessoa pode digitá-lo durante a chamada. Só vale com um único grupo de voz remoto.
  public var otherPersonName: @Sendable () -> String?
  /// `~/Library/Application Support/Timbro/Sessoes`: uma pasta por sessão.
  public var storageRoot: URL
  /// Pasta dos `.md`. Uma função, porque Configurações pode mudá-la com o app aberto.
  public var destination: @Sendable () -> URL
  public var language: Locale
  public var timeZone: TimeZone
  /// Nome do falante do microfone. `nil` usa **Você**.
  public var userName: String?
  /// **Manter áudio**: guarda a pasta da sessão depois de salvar.
  public var keepAudio: Bool
  public var exporter: MarkdownExporter
  public var makeID: @Sendable () -> UUID

  public init(
    clock: any SessionClock = SystemClock(),
    permissions: any PermissionProvider = SystemPermissionProvider(),
    makeMicrophone: @escaping @Sendable (_ deviceUID: String?) -> any AudioSource,
    makeMeetingAudio:
      @escaping @Sendable (_ app: SourceApp, _ method: CaptureMethod) ->
      any AudioSource = { MeetingAudioSources.make(app: $0, method: $1) },
    captureMethod: CaptureMethod = .tapApp,
    levelCheck: LevelCheck = LevelCheck(),
    transcriber: any Transcriber,
    diarizer: (any Diarizer)? = nil,
    otherPersonName: @escaping @Sendable () -> String? = { nil },
    storageRoot: URL,
    destination: @escaping @Sendable () -> URL,
    language: Locale = Locale(identifier: "pt-BR"),
    timeZone: TimeZone = .current,
    userName: String? = nil,
    keepAudio: Bool = false,
    exporter: MarkdownExporter = MarkdownExporter(),
    makeID: @escaping @Sendable () -> UUID = { UUID() }
  ) {
    self.clock = clock
    self.permissions = permissions
    self.makeMicrophone = makeMicrophone
    self.makeMeetingAudio = makeMeetingAudio
    self.captureMethod = captureMethod
    self.levelCheck = levelCheck
    self.transcriber = transcriber
    self.diarizer = diarizer
    self.otherPersonName = otherPersonName
    self.storageRoot = storageRoot
    self.destination = destination
    self.language = language
    self.timeZone = timeZone
    self.userName = userName
    self.keepAudio = keepAudio
    self.exporter = exporter
    self.makeID = makeID
  }
}

/// A checagem de nível da faixa remota (Prova A, observação 2): o tap pode gravar mudo sem dar
/// erro, então a sessão confere, logo depois de iniciar, se chegou algum som.
public struct LevelCheck: Sendable {
  /// Quanto esperar depois de iniciar antes de avisar que a faixa está muda.
  public var delay: Duration
  /// De quanto em quanto tempo confere de novo, até chegar som.
  public var interval: Duration

  public init(delay: Duration = .seconds(4), interval: Duration = .seconds(1)) {
    self.delay = delay
    self.interval = interval
  }
}
