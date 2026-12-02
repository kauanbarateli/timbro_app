import AppKit
import SwiftUI

/// `NSHostingView` que aceita o primeiro clique mesmo com a janela inativa. Os painéis do Timbro
/// nunca são a janela principal, então todo clique neles é um "primeiro clique".
final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
