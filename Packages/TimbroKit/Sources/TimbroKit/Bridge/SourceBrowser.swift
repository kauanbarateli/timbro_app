extension SourceApp {
  /// O navegador do contrato que corresponde a este app de origem, ou `nil` para os demais (P13).
  /// É o que vai em `status.sourceBrowser`: a extensão desse navegador pode vincular sozinha (D8).
  var bridgeBrowser: BrowserKind? {
    switch bundleID {
    case "org.mozilla.firefox", "org.mozilla.firefoxdeveloperedition", "org.mozilla.nightly":
      .firefox
    case "com.google.Chrome", "com.google.Chrome.beta", "com.google.Chrome.canary":
      .chrome
    case "org.chromium.Chromium":
      .chromium
    default:
      nil
    }
  }
}
