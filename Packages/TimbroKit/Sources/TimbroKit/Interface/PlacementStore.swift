import CoreGraphics
import Foundation

/// Guarda a última posição do ícone flutuante entre aberturas do app.
public protocol PlacementStore {
  func load() -> CGPoint?
  func save(_ origin: CGPoint)
}

/// Guarda a posição nas preferências do app (`UserDefaults`).
public struct UserDefaultsPlacementStore: PlacementStore {
  static let key = "floatingIcon.origin"

  private let defaults: UserDefaults

  public init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
  }

  public func load() -> CGPoint? {
    guard
      let stored = defaults.dictionary(forKey: Self.key),
      let x = stored["x"] as? Double,
      let y = stored["y"] as? Double
    else { return nil }
    return CGPoint(x: x, y: y)
  }

  public func save(_ origin: CGPoint) {
    defaults.set(["x": Double(origin.x), "y": Double(origin.y)], forKey: Self.key)
  }
}
