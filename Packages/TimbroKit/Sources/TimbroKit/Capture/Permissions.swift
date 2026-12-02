import AVFoundation
import Foundation

public enum Permission: String, Hashable, Sendable, Codable {
  case microphone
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
    }
  }

  public func request(_ permission: Permission) async -> Bool {
    switch permission {
    case .microphone: await AVCaptureDevice.requestAccess(for: .audio)
    }
  }
}
