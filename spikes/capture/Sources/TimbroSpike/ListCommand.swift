import CoreAudio
import Foundation

enum ListCommand {
    static func run(_ args: [String]) throws {
        let parsed = try Arguments(args, flagNames: ["json"])
        try parsed.checkKnown([], flagNames: ["json"])
        let devices = HAL.devices()
        let processes = HAL.audioProcesses().sorted { ($0.isRunningOutput ? 0 : 1, $0.appName, $0.pid) < ($1.isRunningOutput ? 0 : 1, $1.appName, $1.pid) }

        if parsed.flag("json") {
            struct Out: Encodable {
                struct Mic: Encodable { var uid: String; var name: String; var channels: Int; var sampleRate: Double; var transport: String; var isDefault: Bool }
                struct Proc: Encodable { var pid: Int32; var bundleID: String; var app: String; var executable: String; var playing: Bool; var recording: Bool; var firefox: Bool }
                var microphones: [Mic]
                var defaultOutput: String
                var processes: [Proc]
            }
            let out = Out(
                microphones: devices.filter { $0.inputChannels > 0 }.map { .init(uid: $0.uid, name: $0.name, channels: $0.inputChannels, sampleRate: $0.sampleRate, transport: $0.transport, isDefault: $0.isDefaultInput) },
                defaultOutput: devices.first(where: { $0.isDefaultOutput })?.name ?? "?",
                processes: processes.map { .init(pid: $0.pid, bundleID: $0.bundleID, app: $0.appName, executable: $0.executableName, playing: $0.isRunningOutput, recording: $0.isRunningInput, firefox: $0.isFirefox) })
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            print(String(decoding: try encoder.encode(out), as: UTF8.self))
            return
        }

        print("Microfones")
        for d in devices where d.inputChannels > 0 {
            let mark = d.isDefaultInput ? "*" : " "
            print("  \(mark) \(d.name)")
            print("      uid: \(d.uid) · \(d.inputChannels) canal(is) · \(Int(d.sampleRate)) Hz · \(d.transport)\(d.isDefaultInput ? " · padrão" : "")")
        }
        if let out = devices.first(where: { $0.isDefaultOutput }) {
            print("\nSaída de som padrão: \(out.name) (\(out.transport))")
        }

        print("\nProcessos de áudio (▶ = tocando som agora, ● = usando o microfone)")
        if processes.isEmpty { print("  nenhum") }
        let pidWidth = max(5, processes.map { String($0.pid).count }.max() ?? 5)
        for p in processes {
            let state = (p.isRunningOutput ? "▶" : "·") + (p.isRunningInput ? "●" : " ")
            let star = p.isFirefox ? "◆ " : "  "
            let pid = String(p.pid).padding(toLength: pidWidth, withPad: " ", startingAt: 0)
            let bundle = (p.bundleID.isEmpty ? "(sem bundle ID)" : p.bundleID)
            let label = p.appName == p.executableName ? p.appName : "\(p.appName) › \(p.executableName)"
            print("  \(star)\(state) PID \(pid)  \(bundle)  [\(label)]")
        }

        let firefox = processes.filter { $0.isFirefox }
        print("")
        if firefox.isEmpty {
            print("Firefox: nenhum processo de áudio. Abra o Meet (ou qualquer vídeo) e rode de novo.")
        } else {
            let playing = firefox.filter { $0.isRunningOutput }
            print("Firefox: \(firefox.count) processo(s) com cliente de áudio, \(playing.count) tocando som agora" +
                  (playing.isEmpty ? "." : " (PID \(playing.map { String($0.pid) }.joined(separator: ", "))).") )
            if playing.count >= 2 {
                print("  → Há mais de um processo tocando: o tap por PID pode isolar a aba do Meet.")
            } else if playing.count == 1 {
                print("  → Só um processo toca som. Com o vídeo e o Meet tocando juntos, isso indica que as abas dividem o processo de áudio.")
            }
        }
    }
}
