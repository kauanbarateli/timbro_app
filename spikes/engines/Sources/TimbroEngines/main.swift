import Foundation

setvbuf(stdout, nil, _IOLBF, 0)
let arguments = Array(CommandLine.arguments.dropFirst())

do {
    guard let command = arguments.first else {
        print(usage)
        exit(0)
    }
    let rest = Array(arguments.dropFirst())
    switch command {
    case "transcribe": try await TranscribeCommand.run(rest)
    case "diarize": try await DiarizeCommand.run(rest)
    case "score": try ScoreCommand.run(rest)
    case "score-diar": try ScoreDiarCommand.run(rest)
    case "help", "--help", "-h": print(usage)
    default:
        printErr("comando desconhecido: \(command)\n")
        printErr(usage)
        exit(2)
    }
} catch {
    printErr("erro: \(error)")
    exit(1)
}
exit(0)
