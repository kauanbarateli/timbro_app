// Mede capturas, sem bibliotecas de fora.
//
//   pixels diff <a.png> <b.png> [x,y,largura,altura]   quantos pixels mudaram (na região, em pontos)
//   pixels blue <a.png>                                quantos pixels são do azul de destaque
//   pixels bright <a.png>                              quantos pixels são quase brancos
//   pixels color <a.png> <RRGGBB>                      quantos pixels são dessa cor sRGB (± 3)
//
// As regiões são em pontos de uma captura do painel, com a margem da sombra; a escala vem da
// largura da imagem dividida pela do painel de gravação (346 + 72 pt).
import AppKit

func pixels(_ path: String) -> (width: Int, height: Int, rgba: [UInt8])? {
  guard let data = FileManager.default.contents(atPath: path),
    let image = NSBitmapImageRep(data: data)?.cgImage
  else { return nil }
  let width = image.width
  let height = image.height
  var buffer = [UInt8](repeating: 0, count: width * height * 4)
  guard
    let context = CGContext(
      data: &buffer, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
      space: CGColorSpace(name: CGColorSpace.sRGB)!,
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
  else { return nil }
  context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
  return (width, height, buffer)
}

func fail(_ message: String) -> Never {
  FileHandle.standardError.write(Data("\(message)\n".utf8))
  exit(2)
}

let arguments = Array(CommandLine.arguments.dropFirst())
switch arguments.first {
case "diff":
  guard arguments.count >= 3, let a = pixels(arguments[1]), let b = pixels(arguments[2]),
    a.width == b.width, a.height == b.height
  else { fail("preciso de duas imagens do mesmo tamanho") }
  var columns = 0..<a.width
  var rows = 0..<a.height
  if arguments.count > 3 {
    let region = arguments[3].split(separator: ",").compactMap { Double($0) }
    let scale = Double(a.width) / 418
    columns = Int(region[0] * scale)..<Int((region[0] + region[2]) * scale)
    rows = Int(region[1] * scale)..<Int((region[1] + region[3]) * scale)
  }
  var changed = 0
  for y in rows {
    for x in columns {
      let i = (y * a.width + x) * 4
      if (0..<3).contains(where: { abs(Int(a.rgba[i + $0]) - Int(b.rgba[i + $0])) > 6 }) {
        changed += 1
      }
    }
  }
  print(changed)
case "blue":
  guard arguments.count >= 2, let image = pixels(arguments[1]) else {
    fail("preciso de uma imagem")
  }
  var count = 0
  for i in stride(from: 0, to: image.rgba.count, by: 4) {
    let red = Int(image.rgba[i])
    let green = Int(image.rgba[i + 1])
    let blue = Int(image.rgba[i + 2])
    if blue > 180 && blue - red > 100 && green > 60 { count += 1 }
  }
  print(count)
case "bright":
  guard arguments.count >= 2, let image = pixels(arguments[1]) else {
    fail("preciso de uma imagem")
  }
  var count = 0
  for i in stride(from: 0, to: image.rgba.count, by: 4)
  where (0..<3).allSatisfy({ image.rgba[i + $0] > 230 }) && image.rgba[i + 3] > 250 {
    count += 1
  }
  print(count)
case "color":
  guard arguments.count >= 3, let image = pixels(arguments[1]),
    let value = Int(arguments[2], radix: 16)
  else { fail("preciso de uma imagem e de uma cor RRGGBB") }
  let wanted = [(value >> 16) & 0xFF, (value >> 8) & 0xFF, value & 0xFF]
  var count = 0
  for i in stride(from: 0, to: image.rgba.count, by: 4)
  where (0..<3).allSatisfy({ abs(Int(image.rgba[i + $0]) - wanted[$0]) <= 3 }) {
    count += 1
  }
  print(count)
default:
  fail("uso: pixels diff <a> <b> [região] | blue <a> | bright <a> | color <a> <RRGGBB>")
}
