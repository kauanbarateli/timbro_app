// Gera os PNG do ícone do Chrome e do Chromium a partir de icons-chrome/timbro.svg. Os PNG ficam
// versionados; rode só quando o SVG mudar:
//   DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift Extension/scripts/render-chrome-icons.swift
import AppKit

let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
let folder = root.appendingPathComponent("icons-chrome", isDirectory: true)
guard let source = NSImage(contentsOf: folder.appendingPathComponent("timbro.svg")) else {
  FileHandle.standardError.write(Data("Não consegui ler icons-chrome/timbro.svg.\n".utf8))
  exit(1)
}

for side in [16, 32, 48, 128] {
  guard
    let bitmap = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8, samplesPerPixel: 4,
      hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
    let context = NSGraphicsContext(bitmapImageRep: bitmap)
  else { exit(1) }
  NSGraphicsContext.saveGraphicsState()
  NSGraphicsContext.current = context
  context.imageInterpolation = .high
  source.draw(in: NSRect(x: 0, y: 0, width: side, height: side))
  NSGraphicsContext.restoreGraphicsState()
  guard let png = bitmap.representation(using: .png, properties: [:]) else { exit(1) }
  do {
    try png.write(to: folder.appendingPathComponent("timbro-\(side).png"))
  } catch {
    FileHandle.standardError.write(Data("Não consegui escrever o PNG de \(side) px.\n".utf8))
    exit(1)
  }
  print("icons-chrome/timbro-\(side).png")
}
