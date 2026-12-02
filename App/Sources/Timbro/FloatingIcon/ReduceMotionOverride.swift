import AppKit
import SwiftUI

private struct ForcedReduceMotionKey: EnvironmentKey {
  static let defaultValue = false
}

extension EnvironmentValues {
  /// Só o desenvolvimento liga isto (`reduceMotionOverride`): o agente não liga **Reduzir
  /// Movimento** do macOS sem a permissão de acessibilidade.
  fileprivate var forcedReduceMotion: Bool {
    get { self[ForcedReduceMotionKey.self] }
    set { self[ForcedReduceMotionKey.self] = newValue }
  }

  /// **Reduzir Movimento** do macOS, ou o forçado em desenvolvimento. É o que o ícone, a prévia e o
  /// spinner de **Preparando** leem, no lugar de `accessibilityReduceMotion`.
  var iconReduceMotion: Bool { accessibilityReduceMotion || forcedReduceMotion }
}

extension View {
  /// Em desenvolvimento, `TIMBRO_REDUCE_MOTION=1` simula **Reduzir Movimento**. No Release não faz
  /// nada.
  @ViewBuilder
  func reduceMotionOverride() -> some View {
    #if DEBUG
      if DebugReduceMotion.isForced {
        environment(\.forcedReduceMotion, true)
      } else {
        self
      }
    #else
      self
    #endif
  }
}

#if DEBUG
  enum DebugReduceMotion {
    static let isForced = ProcessInfo.processInfo.environment["TIMBRO_REDUCE_MOTION"] == "1"

    /// O que o ícone considera **Reduzir Movimento**: o ajuste do sistema ou o forçado.
    static var isOn: Bool {
      isForced || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }
  }
#endif
