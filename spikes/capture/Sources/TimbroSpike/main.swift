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
    case "list": try ListCommand.run(rest)
    case "record": try await RecordCommand.run(rest)
    case "analyze": try AnalyzeCommand.run(rest)
    case "beep": try BeepCommand.run(rest)
    case "selftest": try await SelfTestCommand.run(rest)
    case "status": try StatusCommand.run(rest)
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
