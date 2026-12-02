import Foundation

/// Durações escritas para o VoiceOver falar: "12 minutos e 48 segundos" no contador do painel, e
/// "12 minutos" no ícone, que não precisa dizer os segundos a cada vez que é lido.
public enum SpokenDuration {
  /// Horas, minutos e segundos, sem as partes zeradas: "1 hora, 1 minuto e 1 segundo".
  public static func precise(_ seconds: TimeInterval) -> String {
    let total = whole(seconds)
    let hours = total / 3600
    let minutes = (total % 3600) / 60
    let secs = total % 60
    var parts: [String] = []
    if hours > 0 { parts.append(unit(hours, "hora", "horas")) }
    if minutes > 0 { parts.append(unit(minutes, "minuto", "minutos")) }
    if secs > 0 || parts.isEmpty { parts.append(unit(secs, "segundo", "segundos")) }
    return join(parts)
  }

  /// Horas e minutos, arredondando para baixo; menos de um minuto vira "menos de 1 minuto".
  public static func approximate(_ seconds: TimeInterval) -> String {
    let total = whole(seconds)
    let hours = total / 3600
    let minutes = (total % 3600) / 60
    var parts: [String] = []
    if hours > 0 { parts.append(unit(hours, "hora", "horas")) }
    if minutes > 0 { parts.append(unit(minutes, "minuto", "minutos")) }
    return parts.isEmpty ? "menos de 1 minuto" : join(parts)
  }

  /// Tempo negativo, infinito ou NaN lê como zero: a fala nunca quebra por um relógio estranho.
  private static func whole(_ seconds: TimeInterval) -> Int {
    guard seconds.isFinite, seconds > 0 else { return 0 }
    return Int(seconds)
  }

  private static func unit(_ count: Int, _ one: String, _ many: String) -> String {
    "\(count) \(count == 1 ? one : many)"
  }

  /// "a", "a e b", "a, b e c".
  private static func join(_ parts: [String]) -> String {
    switch parts.count {
    case 0, 1: parts.first ?? ""
    case 2: "\(parts[0]) e \(parts[1])"
    default: parts.dropLast().joined(separator: ", ") + " e " + parts[parts.count - 1]
    }
  }
}
