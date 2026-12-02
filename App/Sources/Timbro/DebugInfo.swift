#if DEBUG
  import AppKit

  extension NSWindow {
    /// Resumo dos atributos que decidem o comportamento do painel sobre outros apps.
    var debugInfo: [String: Any] {
      var behaviors: [String] = []
      if collectionBehavior.contains(.canJoinAllSpaces) { behaviors.append("canJoinAllSpaces") }
      if collectionBehavior.contains(.fullScreenAuxiliary) {
        behaviors.append("fullScreenAuxiliary")
      }
      if collectionBehavior.contains(.stationary) { behaviors.append("stationary") }
      if collectionBehavior.contains(.ignoresCycle) { behaviors.append("ignoresCycle") }
      return [
        "frame": NSStringFromRect(frame),
        "level": level.rawValue,
        "isVisible": isVisible,
        "isKeyWindow": isKeyWindow,
        "canBecomeKey": canBecomeKey,
        "canBecomeMain": canBecomeMain,
        "nonactivatingPanel": styleMask.contains(.nonactivatingPanel),
        "isFloatingPanel": (self as? NSPanel)?.isFloatingPanel ?? false,
        "hidesOnDeactivate": hidesOnDeactivate,
        "collectionBehavior": behaviors,
      ]
    }
  }
#endif
