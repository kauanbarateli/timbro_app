import Foundation

/// Um app que abriu áudio no Mac, para a lista do chip **Áudio da reunião**.
public struct AudioAppListing: Equatable, Sendable, Identifiable {
  public var app: SourceApp
  /// O Core Audio diz que o app tem um fluxo de saída aberto. Não é som audível: o app pode ter o
  /// fluxo aberto e mudo (Prova A, observação 1). Serve só para ordenar a lista.
  public var isOutputOpen: Bool

  public var id: String { app.bundleID }
}

/// Um processo de áudio do Core Audio, no que a lista precisa dele.
struct AudioProcessInfo: Equatable, Sendable {
  var pid: Int32
  var bundleID: String
  var executablePath: String
  var isOutputOpen: Bool
}

/// Os apps que abriram áudio no Mac. Listar não pede permissão.
public enum AudioAppCatalog {
  /// Os apps com processo de áudio agora, com os que têm saída aberta primeiro e depois por
  /// nome. O próprio Timbro e o que não é um app (daemons do sistema) ficam de fora.
  public static func current(
    excluding excluded: Set<String> = Set([Bundle.main.bundleIdentifier].compactMap { $0 })
  ) -> [AudioAppListing] {
    let processes = CoreAudioHAL.audioProcesses().map {
      AudioProcessInfo(
        pid: $0.pid, bundleID: $0.bundleID, executablePath: $0.executablePath,
        isOutputOpen: $0.isRunningOutput)
    }
    return group(processes, excluding: excluded, resolveApp: resolveApp)
  }

  /// Junta os processos por app: um navegador ou o WhatsApp têm vários processos (helpers com
  /// outro bundle ID, dentro do mesmo `.app`) e aparecem uma vez só. `resolveApp` recebe o caminho
  /// do `.app` mais externo e devolve o app, ou `nil` se não houver como ler o bundle.
  static func group(
    _ processes: [AudioProcessInfo], excluding excluded: Set<String>,
    resolveApp: (String) -> SourceApp?
  ) -> [AudioAppListing] {
    var apps: [String: AudioAppListing] = [:]
    var bundlePaths: [String: SourceApp?] = [:]
    for process in processes {
      guard let path = outermostAppPath(of: process.executablePath) else { continue }
      let app: SourceApp?
      if let known = bundlePaths[path] {
        app = known
      } else {
        app = resolveApp(path)
        bundlePaths[path] = app
      }
      guard let app, !excluded.contains(app.bundleID) else { continue }
      if var existing = apps[app.bundleID] {
        existing.isOutputOpen = existing.isOutputOpen || process.isOutputOpen
        apps[app.bundleID] = existing
      } else {
        apps[app.bundleID] = AudioAppListing(app: app, isOutputOpen: process.isOutputOpen)
      }
    }
    return apps.values.sorted {
      if $0.isOutputOpen != $1.isOutputOpen { return $0.isOutputOpen }
      return $0.app.name.localizedStandardCompare($1.app.name) == .orderedAscending
    }
  }

  /// `/Applications/Firefox.app` para `/Applications/Firefox.app/Contents/MacOS/plugin-container`.
  static func outermostAppPath(of executablePath: String) -> String? {
    guard let range = executablePath.range(of: ".app/") else { return nil }
    return String(executablePath[..<range.upperBound].dropLast())
  }

  private static func resolveApp(_ path: String) -> SourceApp? {
    guard let bundle = Bundle(path: path), let bundleID = bundle.bundleIdentifier else {
      return nil
    }
    let info = bundle.infoDictionary ?? [:]
    let localized = bundle.localizedInfoDictionary ?? [:]
    let name =
      (localized["CFBundleDisplayName"] as? String) ?? (info["CFBundleDisplayName"] as? String)
      ?? (localized["CFBundleName"] as? String) ?? (info["CFBundleName"] as? String)
      ?? ((path as NSString).lastPathComponent as NSString).deletingPathExtension
    return SourceApp(bundleID: bundleID, name: name)
  }

}
