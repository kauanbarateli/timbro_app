import CoreAudio
import Foundation

public struct MicrophoneDevice: Equatable, Sendable, Identifiable {
  /// Identificador estável do dispositivo, que sobrevive a reinícios. É o que a preferência guarda.
  public let uid: String
  public let name: String
  public var id: String { uid }
}

/// Os dispositivos de entrada do Mac. Listar não abre o microfone e não pede permissão.
public enum MicrophoneDevices {
  public static func available() -> [MicrophoneDevice] {
    allDeviceIDs().compactMap { deviceID in
      guard inputChannelCount(of: deviceID) > 0, !isHidden(deviceID),
        let uid = string(kAudioDevicePropertyDeviceUID, of: deviceID),
        let name = string(kAudioObjectPropertyName, of: deviceID)
      else { return nil }
      return MicrophoneDevice(uid: uid, name: name)
    }
  }

  /// O UID do microfone padrão do sistema, se houver.
  public static func defaultUID() -> String? {
    var address = address(kAudioHardwarePropertyDefaultInputDevice)
    var deviceID = AudioDeviceID(0)
    var size = UInt32(MemoryLayout<AudioDeviceID>.size)
    let status = AudioObjectGetPropertyData(
      AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &deviceID)
    guard status == noErr, deviceID != 0 else { return nil }
    return string(kAudioDevicePropertyDeviceUID, of: deviceID)
  }

  static func deviceID(forUID uid: String) -> AudioDeviceID? {
    allDeviceIDs().first { string(kAudioDevicePropertyDeviceUID, of: $0) == uid }
  }

  // MARK: Core Audio

  private static func address(
    _ selector: AudioObjectPropertySelector,
    scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
  ) -> AudioObjectPropertyAddress {
    AudioObjectPropertyAddress(
      mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
  }

  private static func allDeviceIDs() -> [AudioDeviceID] {
    var address = address(kAudioHardwarePropertyDevices)
    var size: UInt32 = 0
    let system = AudioObjectID(kAudioObjectSystemObject)
    guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr, size > 0
    else { return [] }
    var ids = [AudioDeviceID](
      repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.size)
    guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &ids) == noErr else {
      return []
    }
    return ids
  }

  private static func inputChannelCount(of deviceID: AudioDeviceID) -> Int {
    var address = address(
      kAudioDevicePropertyStreamConfiguration, scope: kAudioObjectPropertyScopeInput)
    var size: UInt32 = 0
    guard AudioObjectGetPropertyDataSize(deviceID, &address, 0, nil, &size) == noErr, size > 0
    else { return 0 }
    let raw = UnsafeMutableRawPointer.allocate(
      byteCount: Int(size), alignment: MemoryLayout<AudioBufferList>.alignment)
    defer { raw.deallocate() }
    guard AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, raw) == noErr else {
      return 0
    }
    let list = UnsafeMutableAudioBufferListPointer(
      raw.assumingMemoryBound(to: AudioBufferList.self))
    return list.reduce(0) { $0 + Int($1.mNumberChannels) }
  }

  private static func isHidden(_ deviceID: AudioDeviceID) -> Bool {
    var address = address(kAudioDevicePropertyIsHidden)
    var hidden: UInt32 = 0
    var size = UInt32(MemoryLayout<UInt32>.size)
    guard AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, &hidden) == noErr else {
      return false
    }
    return hidden != 0
  }

  private static func string(_ selector: AudioObjectPropertySelector, of deviceID: AudioDeviceID)
    -> String?
  {
    var address = address(selector)
    var value: Unmanaged<CFString>?
    var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
    let status = withUnsafeMutablePointer(to: &value) {
      AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, $0)
    }
    guard status == noErr, let value else { return nil }
    return value.takeRetainedValue() as String
  }
}
