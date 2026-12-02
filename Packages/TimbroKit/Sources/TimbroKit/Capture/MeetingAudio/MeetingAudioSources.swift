import Foundation

/// Escolhe a fonte da faixa remota pelo método de captura.
public enum MeetingAudioSources {
  public static func make(app: SourceApp, method: CaptureMethod) -> any AudioSource {
    switch method {
    case .tapApp: ProcessTapSource(app: app)
    case .screenCaptureKit: ScreenCaptureAudioSource(app: app)
    }
  }
}
