import Foundation
import SpikeHostCore
import Synchronization

// timbro-spike-host: host nativo de prova da Prova B.
//
// Sem argumentos de comando, fala Native Messaging por stdin e stdout (é como o Firefox o abre, passando o
// caminho do manifesto e o ID da extensão). Com um comando, controla o host em execução pela pasta de provas.

let environment = ProcessInfo.processInfo.environment
let baseDirectory =
  environment["TIMBRO_SPIKE_DIR"].map { URL(fileURLWithPath: $0) }
  ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("TimbroProvas/B")
let control = ControlStore(baseDirectory: baseDirectory)
let recorder = Recorder(baseDirectory: baseDirectory)
let pushDirectory = baseDirectory.appendingPathComponent(".push")

func nowMillis() -> Int64 { Int64(Date().timeIntervalSince1970 * 1000) }

func printLine(_ text: String) { print(text) }

let usage = """
  timbro-spike-host cenario <nome>      define o cenário (pasta de destino do sinais.jsonl), ex.: B3
  timbro-spike-host modo <modo>         normal | app_closed | idle
  timbro-spike-host push '<json>'       envia a mensagem à extensão (ex.: collect, link.revoked)
  timbro-spike-host estado              mostra cenário, modo e sessão
  Pasta de dados: \(baseDirectory.path)  (TIMBRO_SPIKE_DIR troca)
  """

/// Comandos do operador. Devolve nil quando os argumentos não são um comando e o processo deve falar stdio.
func runCommand(_ arguments: [String]) -> Int32? {
  guard let command = arguments.first else { return nil }
  switch command {
  case "cenario":
    guard arguments.count == 2 else { printLine(usage); return 2 }
    do { try control.setScenario(arguments[1]) } catch { printLine("erro: \(error)"); return 1 }
    printLine("cenário: \(control.load().scenario)")
    return 0
  case "modo":
    guard arguments.count == 2, let mode = HostMode(rawValue: arguments[1]) else { printLine(usage); return 2 }
    do { try control.setMode(mode) } catch { printLine("erro: \(error)"); return 1 }
    printLine("modo: \(mode.rawValue) (vale a partir da próxima mensagem)")
    return 0
  case "push":
    guard arguments.count == 2, (try? JSONSerialization.jsonObject(with: Data(arguments[1].utf8))) != nil else {
      printLine("erro: informe um JSON válido\n\(usage)")
      return 2
    }
    do {
      try FileManager.default.createDirectory(at: pushDirectory, withIntermediateDirectories: true)
      let name = "\(String(format: "%020lld", nowMillis()))-\(UUID().uuidString)"
      let temporary = pushDirectory.appendingPathComponent("\(name).tmp")
      try Data(arguments[1].utf8).write(to: temporary)
      try FileManager.default.moveItem(at: temporary, to: pushDirectory.appendingPathComponent("\(name).json"))
    } catch { printLine("erro: \(error)"); return 1 }
    printLine("na fila: o host entrega em até 1 s")
    return 0
  case "estado":
    let current = control.load()
    printLine("cenário: \(current.scenario)\nmodo: \(current.mode.rawValue)\nsessão: \(current.sessionId)\npasta: \(baseDirectory.path)")
    return 0
  case "ajuda", "--help", "-h":
    printLine(usage)
    return 0
  default:
    return nil  // o Firefox passa o caminho do manifesto como primeiro argumento
  }
}

/// Escreve quadros no stdout com um trava: a entrega da fila de push roda noutra thread.
final class FrameWriter: Sendable {
  private let lock = Mutex(())

  func send(_ payload: Data) {
    let frame = Framing.encode(payload)
    lock.withLock { _ in
      frame.withUnsafeBytes { buffer in
        var offset = 0
        while offset < buffer.count {
          let written = write(STDOUT_FILENO, buffer.baseAddress! + offset, buffer.count - offset)
          if written < 0 {
            if errno == EINTR { continue }
            exit(0)  // o navegador fechou a porta
          }
          offset += written
        }
      }
    }
  }
}

func runStdio() -> Int32 {
  signal(SIGPIPE, SIG_IGN)
  let writer = FrameWriter()
  var host = SpikeHost(recorder: recorder, control: control)
  var decoder = FrameDecoder(maxPayload: Int(environment["TIMBRO_SPIKE_MAX_FRAME"] ?? "") ?? 16 * 1024 * 1024)

  recorder.appendHostEvent(
    scenario: control.load().scenario, at: nowMillis(), event: "start",
    detail: ["pid": Int(getpid()), "arguments": Array(CommandLine.arguments.dropFirst())])
  for reply in host.startupReplies() { writer.send(reply) }

  // Mensagens que o operador empurra para a extensão (collect, link.revoked…).
  Thread.detachNewThread {
    while true {
      Thread.sleep(forTimeInterval: 0.25)
      guard let names = try? FileManager.default.contentsOfDirectory(atPath: pushDirectory.path) else { continue }
      for name in names.sorted() where name.hasSuffix(".json") {
        let url = pushDirectory.appendingPathComponent(name)
        if let data = try? Data(contentsOf: url) {
          writer.send(data)
          recorder.appendHostEvent(scenario: control.load().scenario, at: nowMillis(), event: "push", detail: ["file": name])
        }
        try? FileManager.default.removeItem(at: url)
      }
    }
  }

  var buffer = [UInt8](repeating: 0, count: 64 * 1024)
  while decoder.failure == nil {
    let count = read(STDIN_FILENO, &buffer, buffer.count)
    if count < 0 {
      if errno == EINTR { continue }
      break
    }
    if count == 0 { break }
    for frame in decoder.feed(Data(buffer[0..<count])) {
      for reply in host.handle(frame: frame) { writer.send(reply) }
    }
  }
  decoder.finish()

  let reason = decoder.failure.map { "\($0)" } ?? "eof"
  recorder.appendHostEvent(scenario: control.load().scenario, at: nowMillis(), event: "exit", detail: ["reason": reason])
  FileHandle.standardError.write(Data("timbro-spike-host: encerrado (\(reason))\n".utf8))
  return decoder.failure == nil ? 0 : 1
}

if let status = runCommand(Array(CommandLine.arguments.dropFirst())) {
  exit(status)
}
exit(runStdio())
