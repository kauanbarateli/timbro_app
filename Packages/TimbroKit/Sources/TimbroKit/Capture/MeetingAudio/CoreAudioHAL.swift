import AppKit
import CoreAudio
import Darwin
import Foundation

/// Acesso mínimo ao Core Audio (HAL) para achar os processos de áudio e a saída padrão. Portado
/// da Prova A (`spikes/capture`).
enum CoreAudioHAL {
  static let system = AudioObjectID(kAudioObjectSystemObject)

  static func address(
    _ selector: AudioObjectPropertySelector,
    scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal,
    element: AudioObjectPropertyElement = kAudioObjectPropertyElementMain
  ) -> AudioObjectPropertyAddress {
    AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: element)
  }

  static func read<T>(
    _ object: AudioObjectID, _ selector: AudioObjectPropertySelector,
    scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal, initial: T
  ) -> T? {
    var address = address(selector, scope: scope)
    var size = UInt32(MemoryLayout<T>.size)
    var value = initial
    let status = withUnsafeMutablePointer(to: &value) {
      AudioObjectGetPropertyData(object, &address, 0, nil, &size, $0)
    }
    return status == noErr ? value : nil
  }

  static func readArray<T>(
    _ object: AudioObjectID, _ selector: AudioObjectPropertySelector,
    scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal, as: T.Type
  ) -> [T] {
    var address = address(selector, scope: scope)
    var size: UInt32 = 0
    guard AudioObjectGetPropertyDataSize(object, &address, 0, nil, &size) == noErr, size > 0
    else { return [] }
    let count = Int(size) / MemoryLayout<T>.stride
    return [T](unsafeUninitializedCapacity: count) { buffer, initialized in
      var actual = size
      let status = AudioObjectGetPropertyData(
        object, &address, 0, nil, &actual, buffer.baseAddress!)
      initialized = status == noErr ? Int(actual) / MemoryLayout<T>.stride : 0
    }
  }

  static func readString(
    _ object: AudioObjectID, _ selector: AudioObjectPropertySelector,
    scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
  ) -> String? {
    var address = address(selector, scope: scope)
    var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
    var value: Unmanaged<CFString>?
    let status = AudioObjectGetPropertyData(object, &address, 0, nil, &size, &value)
    guard status == noErr, let value else { return nil }
    return value.takeRetainedValue() as String
  }

  // MARK: Dispositivos

  static var defaultOutputID: AudioObjectID {
    read(system, kAudioHardwarePropertyDefaultOutputDevice, initial: AudioObjectID(0)) ?? 0
  }

  static func deviceUID(_ id: AudioObjectID) -> String? {
    readString(id, kAudioDevicePropertyDeviceUID)
  }
  static func deviceName(_ id: AudioObjectID) -> String? {
    readString(id, kAudioObjectPropertyName)
  }

  // MARK: Processos de áudio

  struct AudioProcess: Equatable {
    var objectID: AudioObjectID
    var pid: pid_t
    var bundleID: String
    var isRunningOutput: Bool
    var executablePath: String

    var executableName: String { (executablePath as NSString).lastPathComponent }
  }

  static func pidPath(_ pid: pid_t) -> String {
    var buffer = [CChar](repeating: 0, count: 4 * Int(MAXPATHLEN))
    let length = proc_pidpath(pid, &buffer, UInt32(buffer.count))
    guard length > 0 else { return "" }
    return String(
      decoding: buffer.prefix(while: { $0 != 0 }).map { UInt8(bitPattern: $0) }, as: UTF8.self)
  }

  /// Os processos que abriram áudio no Mac, com o app a que pertencem. Não pede permissão.
  static func audioProcesses() -> [AudioProcess] {
    readArray(system, kAudioHardwarePropertyProcessObjectList, as: AudioObjectID.self).compactMap {
      id in
      guard let pid = read(id, kAudioProcessPropertyPID, initial: pid_t(0)) else { return nil }
      return AudioProcess(
        objectID: id, pid: pid,
        bundleID: readString(id, kAudioProcessPropertyBundleID) ?? "",
        isRunningOutput: (read(id, kAudioProcessPropertyIsRunningOutput, initial: UInt32(0)) ?? 0)
          != 0,
        executablePath: pidPath(pid))
    }
  }

  /// Caminho do bundle `.app` de um bundle ID, se o app estiver instalado.
  static func appBundlePath(bundleID: String) -> String? {
    if let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first,
      let url = running.bundleURL
    {
      return url.path
    }
    return NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)?.path
  }

  /// Processos de áudio que pertencem ao app: mesmo bundle ID, bundle ID filho ou executável
  /// dentro do bundle. A Prova A mostrou que o Firefox toca tudo por um único processo, e que o
  /// WhatsApp pode usar mais de um.
  static func audioProcesses(ofApp bundleID: String) -> [AudioProcess] {
    let bundlePath = appBundlePath(bundleID: bundleID)
    return audioProcesses().filter { process in
      if process.bundleID == bundleID || process.bundleID.hasPrefix(bundleID + ".") { return true }
      if let bundlePath, process.executablePath.hasPrefix(bundlePath + "/") { return true }
      return false
    }
  }
}
