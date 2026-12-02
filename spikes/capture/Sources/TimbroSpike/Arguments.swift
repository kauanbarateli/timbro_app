import Foundation

/// Opções `--nome valor` e `--sinalizador`. Sem dependências externas.
struct Arguments {
    private(set) var positional: [String] = []
    private var options: [String: [String]] = [:]
    private var flags: Set<String> = []

    init(_ args: [String], flagNames: Set<String> = []) throws {
        var i = 0
        while i < args.count {
            let a = args[i]
            if a.hasPrefix("--") {
                let name = String(a.dropFirst(2))
                if flagNames.contains(name) {
                    flags.insert(name)
                } else {
                    guard i + 1 < args.count else { throw CLIError.message("falta o valor de --\(name)") }
                    options[name, default: []].append(args[i + 1])
                    i += 1
                }
            } else {
                positional.append(a)
            }
            i += 1
        }
    }

    func value(_ name: String) -> String? { options[name]?.last }
    func values(_ name: String) -> [String] { options[name] ?? [] }
    func flag(_ name: String) -> Bool { flags.contains(name) }

    func checkKnown(_ known: Set<String>, flagNames: Set<String> = []) throws {
        for name in options.keys where !known.contains(name) { throw CLIError.message("opção desconhecida: --\(name)") }
        for name in flags where !flagNames.contains(name) { throw CLIError.message("opção desconhecida: --\(name)") }
    }
}

enum CLIError: Error, CustomStringConvertible {
    case message(String)
    var description: String { if case .message(let m) = self { return m } else { return "" } }
}

func printErr(_ text: String) {
    FileHandle.standardError.write(Data((text + "\n").utf8))
}

let usage = """
timbro-spike · Prova A (captura em duas faixas)

  timbro-spike list [--json]
      Lista microfones e processos de áudio (bundle ID, PID, se estão tocando som agora).
      Os processos do Firefox ficam destacados.

  timbro-spike record --mic <uid|default> --method <tap-app|tap-pid|sck> --source <bundle ID ou PID>
                      --out <pasta> [--minutes <n>] [--wait <s>] [--sobrescrever]
      Grava microfone.caf, remota.caf, linha-do-tempo.json e niveis.csv.
      Teclas: p pausa e continua, q encerra. Sem terminal: SIGUSR1 alterna a pausa, SIGINT encerra.
      tap-app: todos os processos de áudio do app (bundle ID). tap-pid: um processo (PID).
      sck: ScreenCaptureKit com filtro por app, só áudio (bundle ID ou PID).

  timbro-spike analyze <pasta> [--janela <s>] [--trecho <de>-<até>]... [--json]
      Duração de cada faixa, nível por trecho e defasagem do bipe entre as faixas.

  timbro-spike beep --out <arquivo.wav>
      Gera o bipe de prova (3 pulsos de 1 kHz) para tocar no celular da outra pessoa.

  timbro-spike selftest [--mic <uid|default>] [--out <pasta>]
      Em ~15 s confere permissões e captura: toca um tom com o afplay e grava microfone + tap por PID.

  timbro-spike status
      Mostra o estado das permissões de Microfone e de Gravação de Tela sem pedir nada ao macOS.
"""
