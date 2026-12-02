// Dispara os ganchos de desenvolvimento do Timbro (build Debug), sem permissão de acessibilidade.
//   swift timbro-debug.swift click-icon
//   swift timbro-debug.swift drag-icon <dx> <dy>      # em pontos; dy positivo sobe
//   swift timbro-debug.swift dump-state <arquivo.json>
//   swift timbro-debug.swift session start|stop|retry|dismiss     # age como o painel (ticket 05)
//   swift timbro-debug.swift session pause|resume                 # pausa e retoma a sessão, e avisa o vínculo (ticket 07)
//   swift timbro-debug.swift session mic-drop|mic-sound|sleep|disk-full|disk-ok   # cenário falso (ticket 07)
//   swift timbro-debug.swift session diarization-model-missing|diarization-model-present|install-model   # modelo de vozes falso (ticket 09)
//   swift timbro-debug.swift session diarization-one-voice|diarization-two-voices|set-name:<nome>       # chamada individual (ticket 09)
//   swift timbro-debug.swift settings <ação> [valor]   # janela de Configurações (ticket 18): open [aba], close, set-destination <pasta>,
//                                                      # reset-destination, keep-audio on|off, language <id>, own-name <texto>, terms <texto>,
//                                                      # timestamps on|off, bridge-install|bridge-test|bridge-remove, snapshot <arquivo.png>
import Foundation

let args = Array(CommandLine.arguments.dropFirst())
guard let command = args.first else {
  FileHandle.standardError.write(Data("uso: timbro-debug.swift click-icon | drag-icon dx dy | dump-state arquivo | session start|stop|retry|dismiss|pause|resume\n".utf8))
  exit(2)
}

var info: [AnyHashable: Any] = [:]
switch command {
case "drag-icon":
  info = ["dx": Double(args.dropFirst().first ?? "0") ?? 0, "dy": Double(args.dropFirst(2).first ?? "0") ?? 0]
case "session":
  info = ["action": args.dropFirst().first ?? ""]
case "settings":
  info = ["action": args.dropFirst().first ?? "", "value": args.dropFirst(2).first ?? ""]
case "dump-state":
  info = ["path": args.dropFirst().first ?? "/tmp/timbro-estado.json"]
default:
  break
}

DistributedNotificationCenter.default().postNotificationName(
  .init("com.kauanbarateli.timbro.debug.\(command)"), object: nil, userInfo: info,
  deliverImmediately: true)
RunLoop.current.run(until: Date().addingTimeInterval(0.5))
