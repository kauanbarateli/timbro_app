// Dispara os ganchos de desenvolvimento do Timbro (build Debug), sem permissão de acessibilidade.
//   swift timbro-debug.swift click-icon
//   swift timbro-debug.swift drag-icon <dx> <dy>      # em pontos; dy positivo sobe
//   swift timbro-debug.swift dump-state <arquivo.json>
//   swift timbro-debug.swift session start|stop|retry|dismiss     # age como o painel (ticket 05)
//   swift timbro-debug.swift session pause|resume                 # pausa e retoma a sessão, e avisa o vínculo (ticket 07)
//   swift timbro-debug.swift session mic-drop|mic-sound|sleep|disk-full|disk-ok   # cenário falso (ticket 07)
//   swift timbro-debug.swift session diarization-model-missing|diarization-model-present|install-model   # modelo de vozes falso (ticket 09)
//   swift timbro-debug.swift session diarization-one-voice|diarization-two-voices|set-name:<nome>       # chamada individual (ticket 09)
//   swift timbro-debug.swift session meet-signals                      # sinais do Meet inventados, durante a gravação (ticket 14)
//   swift timbro-debug.swift session recover|discard|acknowledge-notice|export-to:<pasta>              # painéis de recuperação, de pasta indisponível e do aviso (ticket 08)
//   swift timbro-debug.swift session destination-gone|destination-back                                 # a pasta de destino some e volta (ticket 08)
//   swift timbro-debug.swift session review|review-next|review-previous|review-confirm|review-play|review-save   # janela de revisão (ticket 10)
//   swift timbro-debug.swift session review-name:<nome>|review-select:<id>|review-move-first:<id>               # idem
//   swift timbro-debug.swift session review-leave|review-leave-confirm|review-leave-cancel                      # idem
//   swift timbro-debug.swift session organize-retry                    # Tentar de novo na organização que falhou (ticket 24)
//   swift timbro-debug.swift session claude-ok|claude-slow|claude-limit|claude-timeout|claude-logged-out|claude-absent|claude-bad   # o Claude falso, com TIMBRO_FAKE_CLAUDE na abertura
//   swift timbro-debug.swift settings <ação> [valor]   # janela de Configurações (ticket 18): open [aba], close, set-destination <pasta>,
//                                                      # reset-destination, keep-audio on|off, language <id>, own-name <texto>, terms <texto>,
//                                                      # timestamps on|off, bridge-install|bridge-test|bridge-remove, snapshot <arquivo.png>,
//                                                      # appearance claro|escuro|sistema, open-at-login on|off, login-item approval|allow|removed|fail,
//                                                      # login-item-settings (os de início de sessão só com o registrador falso),
//                                                      # claude-refresh|claude-desktop-install|claude-code-install|claude-remove
//                                                      # (ticket 22; só com o conector numa pasta descartável),
//                                                      # organize on|off, organize-refresh (ticket 24),
//                                                      # guidance <texto>, section-add <nome>, section-draft <texto>,
//                                                      # section-submit, section-remove <nome> (ticket 29)
//   swift timbro-debug.swift screens <real|single|two-right|two-left|small|x,y,w,h;x,y,w,h>   # troca os monitores por uma geometria inventada e avisa o app (ticket 19)
//   swift timbro-debug.swift dump-accessibility <arquivo.json>   # a árvore de acessibilidade de cada janela (ticket 19)
//   swift timbro-debug.swift a11y snapshot <icon|controls|review|settings>:<arquivo.png>   # salva a janela como está, com o anel de foco (ticket 19)
//   swift timbro-debug.swift a11y key <tab|backtab|return|space|escape|up|down|left|right|type:texto>   # entrega a tecla à janela que tem o teclado (ticket 19)
//   swift timbro-debug.swift a11y post <tecla>                   # põe a tecla na fila do app: é de lá que um menu aberto a lê (ticket 19)
//   swift timbro-debug.swift a11y press <janela>:<rótulo>        # aciona o elemento com esse rótulo, como o VoiceOver (ticket 19)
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
case "screens":
  info = ["value": args.dropFirst().first ?? "real"]
case "dump-accessibility":
  info = ["path": args.dropFirst().first ?? "/tmp/timbro-acessibilidade.json"]
case "a11y":
  info = ["action": args.dropFirst().first ?? "", "value": args.dropFirst(2).first ?? ""]
default:
  break
}

DistributedNotificationCenter.default().postNotificationName(
  .init("com.kauanbarateli.timbro.debug.\(command)"), object: nil, userInfo: info,
  deliverImmediately: true)
RunLoop.current.run(until: Date().addingTimeInterval(0.5))
