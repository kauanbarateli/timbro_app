import AVFoundation
import CoreGraphics
import Foundation

public enum Permission: String, Hashable, Sendable, Codable {
  case microphone
  /// Gravação do áudio do sistema, que o tap de processo precisa (`NSAudioCaptureUsageDescription`).
  case systemAudio
  /// Gravação de tela e áudio do sistema, que o ScreenCaptureKit precisa.
  case screenRecording
}

public enum PermissionStatus: Equatable, Sendable {
  /// A pessoa ainda não respondeu. Pedir abre o diálogo do macOS.
  case notDetermined
  case granted
  /// Negada ou restrita. O macOS não pergunta de novo: só os Ajustes mudam isso.
  case denied
}

public protocol PermissionProvider: Sendable {
  /// Consulta sem abrir diálogo nenhum.
  func status(for permission: Permission) -> PermissionStatus
  /// Abre o diálogo do macOS se o estado é `notDetermined`.
  func request(_ permission: Permission) async -> Bool
}

/// As permissões de verdade, do macOS.
public struct SystemPermissionProvider: PermissionProvider {
  public init() {}

  public func status(for permission: Permission) -> PermissionStatus {
    switch permission {
    case .microphone:
      switch AVCaptureDevice.authorizationStatus(for: .audio) {
      case .authorized: .granted
      case .notDetermined: .notDetermined
      case .denied, .restricted: .denied
      @unknown default: .denied
      }
    case .systemAudio:
      SystemAudioPermission.status()
    case .screenRecording:
      CGPreflightScreenCaptureAccess() ? .granted : .notDetermined
    }
  }

  public func request(_ permission: Permission) async -> Bool {
    switch permission {
    case .microphone: await AVCaptureDevice.requestAccess(for: .audio)
    case .systemAudio: await SystemAudioPermission.request()
    case .screenRecording: CGRequestScreenCaptureAccess()
    }
  }
}

/// A permissão de gravação de áudio do sistema não tem API pública de consulta: o tap de processo
/// criado sem ela entrega silêncio, sem erro nenhum (Prova A, observação 2). O Timbro consulta o
/// serviço `kTCCServiceAudioCapture` pelo framework TCC do sistema, o mesmo caminho que apps
/// como o AudioCap usam. Sem sandbox nem loja (decisão D2), uma chamada privada é aceitável. Se o
/// símbolo sumir numa versão do macOS, o estado vira `notDetermined` e a checagem de nível do
/// início da gravação avisa que não chegou som.
enum SystemAudioPermission {
  private static let service = "kTCCServiceAudioCapture"

  private typealias Preflight = @convention(c) (CFString, CFDictionary?) -> Int
  private typealias Request =
    @convention(c) (CFString, CFDictionary?, @escaping (Bool) -> Void) -> Void

  private static func symbol(_ name: String) -> UnsafeMutableRawPointer? {
    guard
      let handle = dlopen(
        "/System/Library/PrivateFrameworks/TCC.framework/Versions/A/TCC", RTLD_NOW)
    else { return nil }
    return dlsym(handle, name)
  }

  /// 0 é concedida e 1 é negada. Qualquer outro valor é "ainda não respondeu".
  static func status() -> PermissionStatus {
    guard let pointer = symbol("TCCAccessPreflight") else { return .notDetermined }
    let preflight = unsafeBitCast(pointer, to: Preflight.self)
    switch preflight(service as CFString, nil) {
    case 0: return .granted
    case 1: return .denied
    default: return .notDetermined
    }
  }

  /// Abre o diálogo do macOS. Só o clique em **Iniciar gravação** chega aqui.
  static func request() async -> Bool {
    guard let pointer = symbol("TCCAccessRequest") else { return false }
    let request = unsafeBitCast(pointer, to: Request.self)
    return await withCheckedContinuation { continuation in
      request(service as CFString, nil) { granted in continuation.resume(returning: granted) }
    }
  }
}
