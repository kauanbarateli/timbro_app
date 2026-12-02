// Manda vários ganchos de depuração de um processo só, na ordem e com as pausas pedidas. O
// `timbro-debug.swift` espera meio segundo depois de cada comando, e a saída do painel dura 0,1 s.
//
//   rajada 'a11y|key|escape' 'dump-state|/tmp/estado.json' 'sleep|400' 'click-icon'
//
// Passos: `click-icon`, `session|<ação>`, `a11y|<ação>|<valor>`, `dump-state|<arquivo>` e
// `sleep|<ms>`.
import Foundation

func post(_ command: String, _ info: [AnyHashable: Any] = [:]) {
  DistributedNotificationCenter.default().postNotificationName(
    .init("com.kauanbarateli.timbro.debug.\(command)"), object: nil, userInfo: info,
    deliverImmediately: true)
}

for step in CommandLine.arguments.dropFirst() {
  let parts = step.split(separator: "|", maxSplits: 2).map(String.init)
  switch parts[0] {
  case "sleep":
    RunLoop.current.run(until: Date().addingTimeInterval((Double(parts[1]) ?? 0) / 1000))
  case "click-icon": post("click-icon")
  case "session": post("session", ["action": parts[1]])
  case "a11y": post("a11y", ["action": parts[1], "value": parts[2]])
  case "dump-state": post("dump-state", ["path": parts[1]])
  default:
    FileHandle.standardError.write(Data("passo desconhecido: \(step)\n".utf8))
    exit(2)
  }
}
RunLoop.current.run(until: Date().addingTimeInterval(0.5))
