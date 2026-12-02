import AppKit
import TimbroKit

/// Diz ao VoiceOver cada transição de estado da sessão (especificação, seção 13.1): gravando,
/// pausado, processando, salvo, permissão, falha. O texto vem de `StateAnnouncement`, que parte do
/// estado e não da pose do ícone, porque a mesma pose (atenção) cobre quatro estados diferentes.
@MainActor
final class AccessibilityAnnouncer {
  struct Entry: Equatable {
    var text: String
    var priority: StateAnnouncement.Priority
    var key: String
  }

  /// Os últimos anúncios, do mais antigo ao mais novo. A verificação em desenvolvimento lê daqui
  /// o que o VoiceOver teria dito, sem o VoiceOver ligado.
  private(set) var history: [Entry] = []
  /// O app abre em `ready`: a abertura não é uma transição e não se anuncia.
  private var lastKey: String? = "ready"

  /// Anuncia, a menos que seja a mesma transição da última (o progresso da transcrição chama isto
  /// várias vezes por segundo com o mesmo estado). Devolve se anunciou.
  @discardableResult
  func announce(_ announcement: StateAnnouncement) -> Bool {
    guard announcement.key != lastKey else { return false }
    lastKey = announcement.key
    history.append(
      Entry(text: announcement.text, priority: announcement.priority, key: announcement.key))
    if history.count > 50 { history.removeFirst(history.count - 50) }
    let level: NSAccessibilityPriorityLevel = announcement.priority == .high ? .high : .medium
    NSAccessibility.post(
      element: NSApp as Any, notification: .announcementRequested,
      userInfo: [.announcement: announcement.text, .priority: level.rawValue])
    return true
  }
}
