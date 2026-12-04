// Monta uma imagem com a prancha de um lado e a captura do outro, para o ticket 35.
//
//   swift comparar.swift <saida.png> "<rótulo>|<png>[|x,y,l,a]" ["<rótulo>|<png>[|x,y,l,a]" ...]
//
// Cada argumento vira um quadro, da esquerda para a direita, em pixels do PNG de origem; o recorte
// (a partir do canto de cima) isola a janela dentro da prancha. Nada é reescalado.
import AppKit

struct Tile {
  var title: String
  var image: CGImage
}

func fail(_ message: String) -> Never {
  FileHandle.standardError.write(Data((message + "\n").utf8))
  exit(1)
}

func tile(_ argument: String) -> Tile {
  let parts = argument.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
  guard parts.count >= 2, let data = FileManager.default.contents(atPath: parts[1]),
    let rep = NSBitmapImageRep(data: data), var image = rep.cgImage
  else { fail("não li \(argument)") }
  if parts.count > 2 {
    let v = parts[2].split(separator: ",").compactMap { Double($0) }
    guard v.count == 4, let cropped = image.cropping(to: CGRect(x: v[0], y: v[1], width: v[2], height: v[3]))
    else { fail("recorte inválido em \(argument)") }
    image = cropped
  }
  return Tile(title: parts[0], image: image)
}

let arguments = Array(CommandLine.arguments.dropFirst())
guard arguments.count >= 2 else { fail("uso: comparar.swift <saida.png> <quadro> [<quadro> ...]") }
let tiles = arguments.dropFirst().map(tile)

let margin = 24
let gap = 24
let labelHeight = 28
let width = tiles.reduce(margin * 2) { $0 + $1.image.width } + gap * (tiles.count - 1)
let height = margin * 2 + labelHeight + (tiles.map { $0.image.height }.max() ?? 0)

guard
  let space = CGColorSpace(name: CGColorSpace.sRGB),
  let context = CGContext(
    data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
else { fail("não criei o desenho") }

context.setFillColor(CGColor(srgbRed: 0.84, green: 0.84, blue: 0.85, alpha: 1))
context.fill(CGRect(x: 0, y: 0, width: width, height: height))

var x = margin
NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
for item in tiles {
  let top = height - margin
  (item.title as NSString).draw(
    at: NSPoint(x: x, y: top - 20),
    withAttributes: [
      .font: NSFont.systemFont(ofSize: 14, weight: .semibold),
      .foregroundColor: NSColor.black,
    ])
  let y = top - labelHeight - item.image.height
  context.draw(item.image, in: CGRect(x: x, y: y, width: item.image.width, height: item.image.height))
  x += item.image.width + gap
}

guard let result = context.makeImage(),
  let png = NSBitmapImageRep(cgImage: result).representation(using: .png, properties: [:])
else { fail("não gerei o PNG") }
try png.write(to: URL(fileURLWithPath: arguments[0]))
