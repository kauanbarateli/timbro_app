import Foundation

enum RecordCommand {
    static func run(_ args: [String]) async throws {
        let parsed = try Arguments(args, flagNames: ["sobrescrever"])
        try parsed.checkKnown(["mic", "method", "source", "out", "minutes", "wait"], flagNames: ["sobrescrever"])
        guard let method = parsed.value("method") else { throw CLIError.message("falta --method (tap-app, tap-pid ou sck)") }
        guard let source = parsed.value("source") else { throw CLIError.message("falta --source (bundle ID ou PID)") }
        guard let out = parsed.value("out") else { throw CLIError.message("falta --out <pasta>") }
        var minutes: Double?
        if let m = parsed.value("minutes") {
            guard let value = Double(m), value > 0 else { throw CLIError.message("--minutes precisa ser um número maior que zero") }
            minutes = value
        }
        var wait = 10.0
        if let w = parsed.value("wait") {
            guard let value = Double(w), value >= 0 else { throw CLIError.message("--wait precisa ser um número de segundos") }
            wait = value
        }
        let options = RecordOptions(
            mic: parsed.value("mic") ?? "default", method: method, source: source,
            out: URL(fileURLWithPath: (out as NSString).expandingTildeInPath),
            minutes: minutes, wait: wait, overwrite: parsed.flag("sobrescrever"))
        try await Recorder(options: options).run()
    }
}
