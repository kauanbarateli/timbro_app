import Foundation

/// Nome de exibição de um participante (regra 6 da seção 8.3 e P3 a P5 do `Protocol/README.md`).
public enum DisplayName {
  public static let maxLength = 100
  public static let maxParticipants = 100
  public static let maxCaptionLength = 500

  /// Remove os caracteres de controle (sem trocar por espaço), apara as pontas e exige de 1 a 100
  /// pontos de código. `nil` quando o nome não serve.
  public static func normalize(_ raw: String) -> String? {
    var scalars = raw.unicodeScalars.filter { !isControl($0) }[...]
    while let first = scalars.first, isTrimmed(first) { scalars.removeFirst() }
    while let last = scalars.last, isTrimmed(last) { scalars.removeLast() }
    guard (1...maxLength).contains(scalars.count) else { return nil }
    return String(String.UnicodeScalarView(scalars))
  }

  /// O texto da legenda cortado em 500 pontos de código.
  public static func truncatedCaption(_ text: String) -> String {
    String(String.UnicodeScalarView(text.unicodeScalars.prefix(maxCaptionLength)))
  }

  /// Verdadeiro quando o nome já chega como um remetente conforme o envia: a normalização não
  /// muda nada (`Protocol/timbro-bridge.v1.schema.json`, `$defs/name`).
  static func conforms(_ name: String) -> Bool { normalize(name) == name }

  private static func isControl(_ scalar: Unicode.Scalar) -> Bool {
    (0x00...0x1F).contains(scalar.value) || (0x7F...0x9F).contains(scalar.value)
  }

  /// Os espaços que o `trim()` do JavaScript apara, para a extensão e o app concordarem.
  private static func isTrimmed(_ scalar: Unicode.Scalar) -> Bool {
    switch scalar.value {
    case 0x20, 0xA0, 0x1680, 0x2000...0x200A, 0x2028, 0x2029, 0x202F, 0x205F, 0x3000, 0xFEFF:
      true
    default:
      false
    }
  }
}
