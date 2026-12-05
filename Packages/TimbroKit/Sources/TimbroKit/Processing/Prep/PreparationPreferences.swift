import Foundation

extension Preferences {
  /// O preparo da cópia que vai ao motor, como as preferências o pedem agora. As chaves não têm
  /// controle em Configurações (veja o `AGENTS.md`).
  public func audioPreparation() -> AudioPreparation {
    AudioPreparation(filter: audioPrepFilter)
  }
}
