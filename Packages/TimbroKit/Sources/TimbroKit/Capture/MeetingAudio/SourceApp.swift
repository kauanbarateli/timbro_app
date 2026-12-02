import Foundation

/// A **origem**: o app cujo áudio vira a faixa remota, como Firefox ou WhatsApp.
public struct SourceApp: Equatable, Hashable, Sendable, Codable, Identifiable {
  public var bundleID: String
  /// Nome que a pessoa conhece, como o Finder mostra.
  public var name: String

  public var id: String { bundleID }

  public init(bundleID: String, name: String) {
    self.bundleID = bundleID
    self.name = name
  }
}

/// O **escopo da captura**: o que de fato entra na faixa remota. O tap pega todos os processos
/// de áudio do app, então em navegador o som de outras abas entra junto (decisão D13: sem
/// isolamento por aba, grava o app inteiro e avisa).
public struct CaptureScope: Equatable, Sendable {
  public var app: SourceApp
  /// Navegadores tocam todas as abas pelo mesmo processo de áudio.
  public var sharesAudioAcrossTabs: Bool

  public init(app: SourceApp) {
    self.app = app
    sharesAudioAcrossTabs = Self.browserBundleIDs.contains(app.bundleID)
  }

  /// "Todo o áudio do Firefox: outras abas com som entram na gravação".
  public var summary: String {
    let base = "Todo o áudio do \(app.name)"
    return sharesAudioAcrossTabs ? "\(base): outras abas com som entram na gravação" : base
  }

  static let browserBundleIDs: Set<String> = [
    "org.mozilla.firefox", "org.mozilla.firefoxdeveloperedition", "org.mozilla.nightly",
    "com.apple.Safari", "com.apple.SafariTechnologyPreview",
    "com.google.Chrome", "com.google.Chrome.beta", "com.google.Chrome.canary",
    "com.microsoft.edgemac", "com.brave.Browser", "company.thebrowser.Browser",
    "com.operasoftware.Opera", "com.vivaldi.Vivaldi", "org.chromium.Chromium",
  ]
}

/// Como o áudio da origem é capturado (decisão D5, provisória até os cenários com chamada).
public enum CaptureMethod: String, Equatable, Sendable, Codable {
  /// Tap de processo do Core Audio, por app. Padrão: pede só a permissão de áudio do sistema.
  case tapApp
  /// ScreenCaptureKit, filtrado por app. Alternativa: pede a permissão de gravação de tela.
  case screenCaptureKit

  /// A permissão que o método precisa para a faixa remota.
  public var permission: Permission {
    switch self {
    case .tapApp: .systemAudio
    case .screenCaptureKit: .screenRecording
    }
  }
}

/// Aviso sobre uma fonte durante a gravação.
public enum SourceWarning: Equatable, Sendable {
  /// O app escolhido ainda não entregou som nenhum. Pode ser que ninguém tenha falado, que o app
  /// não esteja tocando, ou que a permissão de áudio do sistema não tenha valido.
  case meetingAudioSilent(appName: String)

  /// O microfone ficou 3 s sem entregar buffers. Silêncio não é queda: o microfone entrega
  /// buffers mesmo sem ninguém falando.
  case microphoneStalled

  /// A fonte da reunião ficou 3 s sem entregar buffers, por exemplo porque o app fechou.
  case meetingAudioStalled(appName: String)

  /// O microfone escolhido sumiu e a captura passou a outro dispositivo.
  case microphoneSwitched(deviceName: String)

  /// Texto curto para o painel.
  public var message: String {
    switch self {
    case .meetingAudioSilent(let appName): "Sem áudio do \(appName)"
    case .microphoneStalled: "Microfone sem sinal"
    case .meetingAudioStalled(let appName): "\(appName) sem sinal"
    case .microphoneSwitched: "Microfone trocado"
    }
  }

  /// Explicação mais longa, para a ajuda do painel e o VoiceOver.
  public var explanation: String {
    switch self {
    case .meetingAudioSilent(let appName):
      "O Timbro não ouviu som do \(appName) ainda. Confira se a chamada está tocando e se o Timbro tem a permissão de áudio do sistema."
    case .microphoneStalled:
      "O Timbro ficou 3 segundos sem receber áudio do microfone. O trecho fica anotado como lacuna e a gravação continua."
    case .meetingAudioStalled(let appName):
      "O Timbro ficou 3 segundos sem receber áudio do \(appName). O trecho fica anotado como lacuna e a gravação continua."
    case .microphoneSwitched(let deviceName):
      "O microfone escolhido não está mais disponível. O Timbro passou a gravar com \(deviceName)."
    }
  }

  /// Verdadeiro se a faixa da reunião está sem som ou sem sinal: o painel não afirma que o áudio
  /// da reunião está ativo.
  var affectsMeetingAudio: Bool {
    switch self {
    case .meetingAudioSilent, .meetingAudioStalled: true
    case .microphoneStalled, .microphoneSwitched: false
    }
  }

  /// Verdadeiro se o microfone não está entregando.
  var affectsMicrophone: Bool { self == .microphoneStalled }
}
