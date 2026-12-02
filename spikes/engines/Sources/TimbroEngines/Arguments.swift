import Foundation

struct CLIError: Error, CustomStringConvertible {
    let description: String
    init(_ d: String) { description = d }
}

/// Parser mínimo: `--chave valor` e `--bandeira`.
struct Arguments {
    private var values: [String: String] = [:]
    private var flags: Set<String> = []
    var positional: [String] = []

    init(_ args: [String], flagNames: Set<String> = []) throws {
        var i = 0
        while i < args.count {
            let a = args[i]
            if a.hasPrefix("--") {
                let key = String(a.dropFirst(2))
                if flagNames.contains(key) { flags.insert(key) }
                else {
                    guard i + 1 < args.count else { throw CLIError("falta o valor de \(a)") }
                    values[key] = args[i + 1]; i += 1
                }
            } else { positional.append(a) }
            i += 1
        }
    }
    func value(_ key: String) -> String? { values[key] }
    func flag(_ key: String) -> Bool { flags.contains(key) }
    func required(_ key: String) throws -> String {
        guard let v = values[key] else { throw CLIError("falta --\(key)") }
        return v
    }
}

func expand(_ path: String) -> URL { URL(fileURLWithPath: (path as NSString).expandingTildeInPath) }

func printErr(_ s: String) { FileHandle.standardError.write(Data((s + "\n").utf8)) }

let usage = """
timbro-engines · Prova A2 (motor local)

  timbro-engines transcribe --engine <whisperkit|parakeet|apple> --model <nome> --audio <faixa.caf> --out <pasta> [--passes <n>]
      Roda um motor na faixa e grava <pasta>/<faixa>.<motor>.json e .txt (texto, fator de tempo real, memória, tamanho).
      whisperkit: --model large-v3-v20240930_turbo | large-v3-v20240930_turbo_632MB | small | base
      parakeet:   --model v3 | ultra
      apple:      SpeechTranscriber. Só roda com --confirmo-permissao, porque pode abrir o pedido de reconhecimento de fala.

  timbro-engines diarize --engine <offline|lseend> --audio <faixa.caf> --out <pasta>
      Roda a diarização do FluidAudio e grava <pasta>/<faixa>.diar-<engine>.json com os trechos por grupo.

  timbro-engines score --run <resultado.json> --ref <texto.txt> --roteiro <roteiro.json> [--json]
      WER normalizado, S/D/I e acerto de nomes e termos.

  timbro-engines score-diar --hyp <faixa.diar-*.json> --truth <verdade.json>
      Grupos achados e tempo de fala no grupo certo (sobreposição fora da conta).
"""
