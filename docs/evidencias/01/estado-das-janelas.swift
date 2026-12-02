// Imprime o app da frente e as janelas na tela dos donos pedidos, sem permissões especiais do
// macOS (a lista de janelas não traz títulos, só dono, nível, posição e se está na tela).
//   swift estado-das-janelas.swift [dono ...]      # padrão: Timbro
import AppKit
import CoreGraphics

let owners = CommandLine.arguments.count > 1 ? Array(CommandLine.arguments.dropFirst()) : ["Timbro"]
let windows = CGWindowListCopyWindowInfo([.optionAll], kCGNullWindowID) as? [[String: Any]] ?? []

if let front = NSWorkspace.shared.frontmostApplication {
  print(
    "App da frente: \(front.localizedName ?? "?") (\(front.bundleIdentifier ?? "?")), pid \(front.processIdentifier)"
  )
}

for owner in owners {
  for w in windows where (w[kCGWindowOwnerName as String] as? String) == owner {
    // Só as janelas na tela e maiores que 20 pt: barras de menu e janelas ocultas não interessam.
    let onscreen = (w[kCGWindowIsOnscreen as String] as? Bool) ?? false
    guard onscreen, let b = w[kCGWindowBounds as String] as? [String: CGFloat],
      (b["Height"] ?? 0) > 20
    else { continue }
    print(
      "  \(owner): nível \(w[kCGWindowLayer as String] ?? "?"), "
        + "posição \(Int(b["X"] ?? 0)),\(Int(b["Y"] ?? 0)), "
        + "tamanho \(Int(b["Width"] ?? 0))x\(Int(b["Height"] ?? 0))"
    )
  }
}
