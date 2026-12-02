import Foundation

/// Gera o bipe de prova: 3 pulsos de 1 kHz (200 ms, com rampa de 10 ms), separados por 300 ms, a 48 kHz.
enum BeepCommand {
    static func run(_ args: [String]) throws {
        let parsed = try Arguments(args)
        try parsed.checkKnown(["out"])
        guard let out = parsed.value("out") else { throw CLIError.message("falta --out <arquivo.wav>") }
        let rate = 48_000.0
        var samples: [Float] = [Float](repeating: 0, count: Int(0.3 * rate))
        for _ in 0..<3 {
            let n = Int(0.2 * rate)
            let ramp = Int(0.01 * rate)
            for i in 0..<n {
                var gain: Float = 1
                if i < ramp { gain = Float(i) / Float(ramp) }
                if i >= n - ramp { gain = Float(n - 1 - i) / Float(ramp) }
                samples.append(0.7 * gain * Float(sin(2 * .pi * 1_000 * Double(i) / rate)))
            }
            samples += [Float](repeating: 0, count: Int(0.3 * rate))
        }
        let url = URL(fileURLWithPath: (out as NSString).expandingTildeInPath)
        try Wav.write(samples, rate: rate, to: url)
        print("Bipe gravado em \(url.path) (\(String(format: "%.1f", Double(samples.count) / rate)) s). Mande o arquivo para a outra pessoa tocar no celular, perto do microfone dela.")
    }
}
