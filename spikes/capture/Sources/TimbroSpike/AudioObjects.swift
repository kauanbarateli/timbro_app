import AppKit
import CoreAudio
import Darwin
import Foundation

/// Acesso mínimo às propriedades do Core Audio (HAL) usadas pela prova.
enum HAL {
    static let system = AudioObjectID(kAudioObjectSystemObject)

    static func address(_ selector: AudioObjectPropertySelector,
                        scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal,
                        element: AudioObjectPropertyElement = kAudioObjectPropertyElementMain) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: element)
    }

    static func read<T>(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector,
                        scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal, initial: T) -> T? {
        var addr = address(selector, scope: scope)
        var size = UInt32(MemoryLayout<T>.size)
        var value = initial
        let status = AudioObjectGetPropertyData(object, &addr, 0, nil, &size, &value)
        return status == noErr ? value : nil
    }

    static func readArray<T>(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector,
                             scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal, as: T.Type) -> [T] {
        var addr = address(selector, scope: scope)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(object, &addr, 0, nil, &size) == noErr, size > 0 else { return [] }
        let count = Int(size) / MemoryLayout<T>.stride
        return [T](unsafeUninitializedCapacity: count) { buffer, initialized in
            var actual = size
            let status = AudioObjectGetPropertyData(object, &addr, 0, nil, &actual, buffer.baseAddress!)
            initialized = status == noErr ? Int(actual) / MemoryLayout<T>.stride : 0
        }
    }

    static func readString(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector,
                           scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> String? {
        var addr = address(selector, scope: scope)
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        var value: Unmanaged<CFString>?
        let status = AudioObjectGetPropertyData(object, &addr, 0, nil, &size, &value)
        guard status == noErr, let value else { return nil }
        return value.takeRetainedValue() as String
    }

    // MARK: Dispositivos

    struct Device {
        var id: AudioObjectID
        var uid: String
        var name: String
        var inputChannels: Int
        var outputChannels: Int
        var sampleRate: Double
        var transport: String
        var isDefaultInput: Bool
        var isDefaultOutput: Bool
    }

    static func channelCount(_ device: AudioObjectID, scope: AudioObjectPropertyScope) -> Int {
        var addr = address(kAudioDevicePropertyStreamConfiguration, scope: scope)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(device, &addr, 0, nil, &size) == noErr, size > 0 else { return 0 }
        let raw = UnsafeMutableRawPointer.allocate(byteCount: Int(size), alignment: MemoryLayout<AudioBufferList>.alignment)
        defer { raw.deallocate() }
        guard AudioObjectGetPropertyData(device, &addr, 0, nil, &size, raw) == noErr else { return 0 }
        let list = UnsafeMutableAudioBufferListPointer(raw.assumingMemoryBound(to: AudioBufferList.self))
        return list.reduce(0) { $0 + Int($1.mNumberChannels) }
    }

    static func transportName(_ code: UInt32) -> String {
        switch code {
        case kAudioDeviceTransportTypeBuiltIn: return "integrado"
        case kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE: return "bluetooth"
        case kAudioDeviceTransportTypeUSB: return "usb"
        case kAudioDeviceTransportTypeAggregate: return "agregado"
        case kAudioDeviceTransportTypeVirtual: return "virtual"
        case kAudioDeviceTransportTypeDisplayPort, kAudioDeviceTransportTypeHDMI: return "tela"
        case kAudioDeviceTransportTypeAirPlay: return "airplay"
        default: return "outro"
        }
    }

    static var defaultInputID: AudioObjectID { read(system, kAudioHardwarePropertyDefaultInputDevice, initial: AudioObjectID(0)) ?? 0 }
    static var defaultOutputID: AudioObjectID { read(system, kAudioHardwarePropertyDefaultOutputDevice, initial: AudioObjectID(0)) ?? 0 }

    static func devices() -> [Device] {
        let defIn = defaultInputID, defOut = defaultOutputID
        return readArray(system, kAudioHardwarePropertyDevices, as: AudioObjectID.self).map { id in
            Device(id: id,
                   uid: readString(id, kAudioDevicePropertyDeviceUID) ?? "?",
                   name: readString(id, kAudioObjectPropertyName) ?? "?",
                   inputChannels: channelCount(id, scope: kAudioDevicePropertyScopeInput),
                   outputChannels: channelCount(id, scope: kAudioDevicePropertyScopeOutput),
                   sampleRate: read(id, kAudioDevicePropertyNominalSampleRate, initial: Float64(0)) ?? 0,
                   transport: transportName(read(id, kAudioDevicePropertyTransportType, initial: UInt32(0)) ?? 0),
                   isDefaultInput: id == defIn, isDefaultOutput: id == defOut)
        }
    }

    static func deviceID(forUID uid: String) -> AudioObjectID? {
        var addr = address(kAudioHardwarePropertyTranslateUIDToDevice)
        var cfUID = uid as CFString
        var device = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        let status = withUnsafeMutablePointer(to: &cfUID) {
            AudioObjectGetPropertyData(system, &addr, UInt32(MemoryLayout<CFString>.size), $0, &size, &device)
        }
        return status == noErr && device != kAudioObjectUnknown ? device : nil
    }

    static func deviceUID(_ id: AudioObjectID) -> String? { readString(id, kAudioDevicePropertyDeviceUID) }
    static func deviceName(_ id: AudioObjectID) -> String? { readString(id, kAudioObjectPropertyName) }

    /// Latência informada pelo dispositivo, em segundos (dispositivo + fluxo + folga de segurança + buffer).
    static func inputLatency(_ id: AudioObjectID) -> [String: Double] {
        let rate = read(id, kAudioDevicePropertyNominalSampleRate, initial: Float64(0)) ?? 0
        guard rate > 0 else { return [:] }
        func frames(_ selector: AudioObjectPropertySelector) -> Double {
            Double(read(id, selector, scope: kAudioDevicePropertyScopeInput, initial: UInt32(0)) ?? 0)
        }
        return [
            "deviceLatencyMs": frames(kAudioDevicePropertyLatency) / rate * 1000,
            "safetyOffsetMs": frames(kAudioDevicePropertySafetyOffset) / rate * 1000,
            "bufferMs": frames(kAudioDevicePropertyBufferFrameSize) / rate * 1000,
        ]
    }

    // MARK: Processos de áudio

    struct AudioProcess {
        var objectID: AudioObjectID
        var pid: pid_t
        var bundleID: String
        var isRunning: Bool
        var isRunningOutput: Bool
        var isRunningInput: Bool
        var executablePath: String

        /// Nome do app mais externo (`Firefox` em `/Applications/Firefox.app/.../plugin-container`).
        var appName: String {
            if let r = executablePath.range(of: ".app/") {
                let prefix = executablePath[..<r.lowerBound]
                return String(prefix.split(separator: "/").last ?? "")
            }
            return (executablePath as NSString).lastPathComponent
        }
        var executableName: String { (executablePath as NSString).lastPathComponent }
        var isFirefox: Bool { executablePath.contains("/Firefox.app/") || bundleID.hasPrefix("org.mozilla.") }
    }

    static func pidPath(_ pid: pid_t) -> String {
        var buffer = [CChar](repeating: 0, count: 4 * Int(MAXPATHLEN))
        let n = proc_pidpath(pid, &buffer, UInt32(buffer.count))
        return n > 0 ? String(cString: buffer) : ""
    }

    static func audioProcesses() -> [AudioProcess] {
        readArray(system, kAudioHardwarePropertyProcessObjectList, as: AudioObjectID.self).compactMap { id in
            guard let pid = read(id, kAudioProcessPropertyPID, initial: pid_t(0)) else { return nil }
            return AudioProcess(
                objectID: id, pid: pid,
                bundleID: readString(id, kAudioProcessPropertyBundleID) ?? "",
                isRunning: (read(id, kAudioProcessPropertyIsRunning, initial: UInt32(0)) ?? 0) != 0,
                isRunningOutput: (read(id, kAudioProcessPropertyIsRunningOutput, initial: UInt32(0)) ?? 0) != 0,
                isRunningInput: (read(id, kAudioProcessPropertyIsRunningInput, initial: UInt32(0)) ?? 0) != 0,
                executablePath: pidPath(pid))
        }
    }

    static func processObject(forPID pid: pid_t) -> AudioObjectID? {
        var addr = address(kAudioHardwarePropertyTranslatePIDToProcessObject)
        var qualifier = pid
        var object = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        let status = AudioObjectGetPropertyData(system, &addr, UInt32(MemoryLayout<pid_t>.size), &qualifier, &size, &object)
        return status == noErr && object != kAudioObjectUnknown ? object : nil
    }

    /// Caminho do bundle `.app` de um bundle ID, se o app estiver instalado.
    static func appBundlePath(bundleID: String) -> String? {
        if let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first, let url = running.bundleURL {
            return url.path
        }
        return NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)?.path
    }

    /// Processos de áudio que pertencem ao app: mesmo bundle ID, bundle ID filho ou executável dentro do bundle.
    static func audioProcesses(ofApp bundleID: String) -> [AudioProcess] {
        let bundlePath = appBundlePath(bundleID: bundleID)
        return audioProcesses().filter { p in
            if p.bundleID == bundleID || p.bundleID.hasPrefix(bundleID + ".") { return true }
            if let bundlePath, p.executablePath.hasPrefix(bundlePath + "/") { return true }
            return false
        }
    }
}
