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
  /// A vigília de quedas: 3 s sem buffers.
  public var stallCheck: StallCheck
  /// O espaço em disco: 500 MB para começar, e abaixo de 200 MB a gravação encerra.
  public var diskCheck: DiskCheck
  /// O repouso do Mac.
  public var powerEvents: any PowerEvents
  /// De quanto em quanto tempo, durante a gravação, o manifesto é regravado com o tempo gravado e
  /// as lacunas até ali. Se o app cair, é o que a recuperação (ticket 08) encontra.
  public var manifestRefresh: Duration
  /// O motor padrão, a Apple, e o que a sessão usa quando o Parakeet não está disponível.
  public var transcriber: any Transcriber
  /// O motor Parakeet (ticket 23), usado quando as instruções congeladas da sessão o escolhem. Sem
  /// ele, ou sem o modelo no disco, a sessão transcreve pela Apple e avisa no painel.
  public var parakeet: (any Transcriber)?
  /// Transcreve cada faixa enquanto grava (ticket 28), quando as instruções congeladas escolhem a
  /// Apple. `nil` transcreve só ao parar, como o Parakeet.
  public var liveTranscriber: (any StreamingTranscriber)?
  /// `processing.liveTranscription`, lido ao iniciar uma gravação e ao recuperar uma. Vale também
  /// para a separação das vozes durante a gravação.
  public var transcribesLive: @Sendable () -> Bool
  /// Os tamanhos e prazos da transcrição ao vivo.
  public var liveLimits: LiveTranscriptionLimits
  /// Separa as vozes da faixa remota (ticket 09). `nil` deixa toda a faixa como **Participante 1**.
  public var diarizer: (any Diarizer)?
  /// Separa as vozes enquanto grava, em janelas (ticket 33). `nil` separa só ao parar. Só vale com
  /// o `diarizer`, que continua sendo o recuo.
  public var windowDiarizer: (any WindowDiarizer)?
  /// As janelas, os prazos e as regras de ligação da separação durante a gravação.
  public var diarizationLimits: LiveDiarizationLimits
  /// O nome da outra pessoa numa chamada individual, lido quando o processamento começa, porque a
  /// pessoa pode digitá-lo durante a chamada. Só vale com um único grupo de voz remoto.
  public var otherPersonName: @Sendable () -> String?
  /// Atrasos, limiares e pesos da sugestão de nomes a partir dos sinais do Meet (ticket 14).
  public var attributionRules: AttributionRules
  /// `~/Library/Application Support/Timbro/Sessoes`: uma pasta por sessão.
  public var storageRoot: URL
  /// Pasta dos `.md`. Uma função, porque Configurações pode mudá-la com o app aberto.
  public var destination: @Sendable () -> URL
  /// O idioma de quando não há `instructions`.
  public var language: Locale
  public var timeZone: TimeZone
  /// O nome do falante do microfone de quando não há `instructions`. `nil` usa **Você**.
  public var userName: String?
  /// As instruções do modo Local (idioma, nome, termos e formato), lidas quando a gravação começa e
  /// congeladas no manifesto da sessão (especificação, seção 7). Uma função, porque Configurações
  /// pode mudá-las com o app aberto. Sem ela, valem `language` e `userName`.
  public var instructions: (@Sendable () -> LocalInstructions)?
  /// Lê **Manter áudio** quando a decisão é tomada, não quando o app abre.
  public var keepAudioProvider: @Sendable () -> Bool
  /// **Manter áudio** (D16): guarda a pasta da sessão depois de salvar. Lido na hora de usar.
  public var keepAudio: Bool {
    get { keepAudioProvider() }
    set { keepAudioProvider = { newValue } }
  }
  public var exporter: MarkdownExporter
  public var makeID: @Sendable () -> UUID
  /// Organiza a reunião salva com o Claude (especificação, seção 11.1). `nil` não organiza.
  public var organizer: MeetingOrganizer?
  /// **Organizar com o Claude**, lido quando a reunião é salva e de novo na vez dela.
  public var organizesWithClaude: @Sendable () -> Bool
  /// A transcrição na nuvem (ticket 34). `nil`, ou com ela desligada ao iniciar, é tudo local.
  public var cloud: CloudConfiguration?
  /// O modelo que limpa a transcrição no Mac (ticket 42), quando a reunião é salva sem a
  /// organização pelo Claude e a opção estava ligada ao gravar. `nil` não limpa.
  public var cleanupModel: (any CleanupModel)?
  /// O preparo da cópia de cada faixa que vai ao motor (ticket 40), lido quando uma faixa vai ser
  /// transcrita. O padrão não faz nada.
  public var preparation: @Sendable () -> AudioPreparation

  public init(
    clock: any SessionClock = SystemClock(),
    permissions: any PermissionProvider = SystemPermissionProvider(),
    makeMicrophone: @escaping @Sendable (_ deviceUID: String?) -> any AudioSource,
    makeMeetingAudio:
      @escaping @Sendable (_ app: SourceApp, _ method: CaptureMethod) ->
      any AudioSource = { MeetingAudioSources.make(app: $0, method: $1) },
    captureMethod: CaptureMethod = .tapApp,
    levelCheck: LevelCheck = LevelCheck(),
    stallCheck: StallCheck = StallCheck(),
    diskCheck: DiskCheck? = nil,
    powerEvents: any PowerEvents = SystemPowerEvents(),
    manifestRefresh: Duration = .seconds(15),
    transcriber: any Transcriber,
    parakeet: (any Transcriber)? = nil,
    liveTranscriber: (any StreamingTranscriber)? = nil,
    transcribesLive: @escaping @Sendable () -> Bool = { true },
    liveLimits: LiveTranscriptionLimits = LiveTranscriptionLimits(),
    diarizer: (any Diarizer)? = nil,
    windowDiarizer: (any WindowDiarizer)? = nil,
    diarizationLimits: LiveDiarizationLimits = LiveDiarizationLimits(),
    otherPersonName: @escaping @Sendable () -> String? = { nil },
    attributionRules: AttributionRules = AttributionRules(),
    storageRoot: URL,
    destination: @escaping @Sendable () -> URL,
    language: Locale = Locale(identifier: "pt-BR"),
    timeZone: TimeZone = .current,
    userName: String? = nil,
    instructions: (@Sendable () -> LocalInstructions)? = nil,
    keepAudio: Bool = false,
    keepAudioProvider: (@Sendable () -> Bool)? = nil,
    exporter: MarkdownExporter = MarkdownExporter(),
    makeID: @escaping @Sendable () -> UUID = { UUID() },
    organizer: MeetingOrganizer? = nil,
    organizesWithClaude: @escaping @Sendable () -> Bool = { true },
    cloud: CloudConfiguration? = nil,
    cleanupModel: (any CleanupModel)? = nil,
    preparation: @escaping @Sendable () -> AudioPreparation = { AudioPreparation() }
  ) {
    self.clock = clock
    self.permissions = permissions
    self.makeMicrophone = makeMicrophone
    self.makeMeetingAudio = makeMeetingAudio
    self.captureMethod = captureMethod
    self.levelCheck = levelCheck
    self.stallCheck = stallCheck
    self.diskCheck = diskCheck ?? .volume(of: storageRoot)
    self.powerEvents = powerEvents
    self.manifestRefresh = manifestRefresh
    self.transcriber = transcriber
    self.parakeet = parakeet
    self.liveTranscriber = liveTranscriber
    self.transcribesLive = transcribesLive
    self.liveLimits = liveLimits
    self.diarizer = diarizer
    self.windowDiarizer = windowDiarizer
    self.diarizationLimits = diarizationLimits
    self.otherPersonName = otherPersonName
    self.attributionRules = attributionRules
    self.storageRoot = storageRoot
    self.destination = destination
    self.language = language
    self.timeZone = timeZone
    self.userName = userName
    self.instructions = instructions
    self.keepAudioProvider = keepAudioProvider ?? { keepAudio }
    self.exporter = exporter
    self.makeID = makeID
    self.organizer = organizer
    self.organizesWithClaude = organizesWithClaude
    self.cloud = cloud
    self.cleanupModel = cleanupModel
    self.preparation = preparation
  }
}

extension SessionConfiguration {
  /// As instruções do modo Local de agora: as de Configurações, ou, sem elas, o idioma e o nome
  /// fixos da configuração. Com o Parakeet, levam o modelo que está em uso, para a gravação
  /// terminar com ele (ticket 31).
  func frozenInstructions() -> LocalInstructions {
    var frozen =
      instructions?()
      ?? LocalInstructions(language: language.identifier(.bcp47), ownName: userName ?? "")
    frozen.parakeetModel =
      frozen.engine == .parakeet
      ? (parakeet as? any ParakeetTranscribing)?.versionForNewRecording : nil
    return frozen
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

/// A vigília de quedas: uma fonte que fica `timeout` sem entregar buffers caiu (especificação,
/// seção 6). Silêncio não é queda, porque o microfone e o tap entregam buffers mesmo calados.
public struct StallCheck: Sendable {
  /// Quanto tempo sem buffers é uma queda, em segundos de horário de host.
  public var timeout: TimeInterval
  /// De quanto em quanto tempo a sessão confere.
  public var pollInterval: Duration

  public init(timeout: TimeInterval = 3, pollInterval: Duration = .milliseconds(500)) {
    self.timeout = timeout
    self.pollInterval = pollInterval
  }
}

/// O espaço em disco (especificação, seção 6): o início exige `startMinimum`, a checagem se repete
/// a cada `interval`, e abaixo de `stopBelow` a gravação encerra preservando o trecho.
public struct DiskCheck: Sendable {
  /// Livre exigido para começar, em bytes (500 MB).
  public var startMinimum: Int64
  /// Abaixo disto a gravação encerra, em bytes (200 MB).
  public var stopBelow: Int64
  public var interval: Duration
  /// Bytes livres no volume da pasta das sessões, ou `nil` se não se sabe (aí não bloqueia nada).
  public var freeBytes: @Sendable () -> Int64?

  public init(
    startMinimum: Int64 = 500_000_000, stopBelow: Int64 = 200_000_000,
    interval: Duration = .seconds(60), freeBytes: @escaping @Sendable () -> Int64?
  ) {
    self.startMinimum = startMinimum
    self.stopBelow = stopBelow
    self.interval = interval
    self.freeBytes = freeBytes
  }

  /// O espaço livre do volume onde fica `folder`, mesmo que a pasta ainda não exista.
  public static func volume(of folder: URL) -> DiskCheck {
    DiskCheck(freeBytes: { DiskSpace.freeBytes(at: folder) })
  }
}

enum DiskSpace {
  /// Bytes livres no volume de `url`, subindo até a primeira pasta que existe. Conta o espaço que o
  /// macOS libera sozinho (purgável), o mesmo que o Finder mostra.
  static func freeBytes(at url: URL) -> Int64? {
    var candidate = url
    while !FileManager.default.fileExists(atPath: candidate.path) {
      let parent = candidate.deletingLastPathComponent()
      if parent == candidate { return nil }
      candidate = parent
    }
    let keys: Set<URLResourceKey> = [
      .volumeAvailableCapacityForImportantUsageKey, .volumeAvailableCapacityKey,
    ]
    guard let values = try? candidate.resourceValues(forKeys: keys) else { return nil }
    return values.volumeAvailableCapacityForImportantUsage
      ?? values.volumeAvailableCapacity.map(Int64.init)
  }
}
