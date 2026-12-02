import Foundation

/// Tudo de fora de que a sessão depende. Os testes trocam cada peça por uma falsa.
public struct SessionConfiguration: Sendable {
  public var clock: any SessionClock
  public var permissions: any PermissionProvider
  /// Cria a fonte do microfone para o dispositivo escolhido (`nil` é o padrão do sistema).
  public var makeMicrophone: @Sendable (_ deviceUID: String?) -> any AudioSource
  public var transcriber: any Transcriber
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
    transcriber: any Transcriber,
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
    self.transcriber = transcriber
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
