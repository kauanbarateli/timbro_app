import CaptureCore
import Foundation

/// Confere em ~15 s se as permissões e os caminhos de captura funcionam, antes de gastar uma call:
/// toca um tom baixo com o `afplay` e grava microfone + tap por PID nele.
enum SelfTestCommand {
    static func run(_ args: [String]) async throws {
        let parsed = try Arguments(args)
        try parsed.checkKnown(["mic", "out"])
        let folder = URL(fileURLWithPath: ((parsed.value("out") ?? "~/TimbroProvas/A/_selftest") as NSString).expandingTildeInPath)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let toneURL = folder.appendingPathComponent("tom-440hz.wav")
        try Wav.write(Wav.tone(hz: 440, seconds: 20, amplitude: 0.3), rate: 48_000, to: toneURL)

        let player = Process()
        player.executableURL = URL(fileURLWithPath: "/usr/bin/afplay")
        player.arguments = ["-v", "0.2", toneURL.path]
        try player.run()
        defer { player.terminate() }
        try await Task.sleep(for: .seconds(1))

        print("Autoteste: tom de 440 Hz tocado pelo afplay (PID \(player.processIdentifier)), 7 s de gravação.\n")
        let options = RecordOptions(mic: parsed.value("mic") ?? "default", method: "tap-pid", source: String(player.processIdentifier),
                                    out: folder, minutes: 7.0 / 60, wait: 5, overwrite: true)
        try await Recorder(options: options).run()

        let report = try Analyzer.analyze(folder: folder, windowSeconds: 7)
        print("\nResultado do autoteste")
        if let mic = report.mic {
            if mic.peak == 0 {
                print("  ✗ Microfone: mudo (zero exato). Confira a permissão de Microfone para o app do terminal e o microfone escolhido.")
            } else {
                print("  ✓ Microfone: captura (RMS \(String(format: "%.1f", mic.rmsDbfs)) dBFS, pico \(String(format: "%.3f", mic.peak)))")
            }
        }
        if let remote = report.remote {
            if remote.peak == 0 {
                print("  ✗ Tap de processo: mudo (zero exato). Falta a permissão de Gravação de Áudio do Sistema para o app do terminal,")
                print("    ou ela foi concedida durante esta rodada. Aceite a janela do macOS e rode o autoteste de novo.")
                print("    Se a janela nunca aparecer, rode pelo TimbroSpike.app (scripts/spike-app selftest).")
            } else {
                print("  ✓ Tap de processo: captura (RMS \(String(format: "%.1f", remote.rmsDbfs)) dBFS; esperado perto de -26 dBFS para este tom)")
            }
        }
        if let d = report.durationDifferenceMilliseconds {
            print("  · Diferença de duração entre as faixas: \(String(format: "%.1f", d)) ms")
        }
        print("  ScreenCaptureKit não entra no autoteste: peça a permissão de Gravação de Tela rodando o cenário com `sck`.")
    }
}
