// Um cliente de Native Messaging: abre o `timbro-bridge` instalado como o Firefox abre (stdin e stdout com
// quadros de 4 bytes de tamanho, na ordem do processador, e JSON em UTF-8) e conversa com ele.
import { spawn } from "node:child_process";

const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

export class NativeClient {
  /** `binary`: o timbro-bridge instalado. `env`: o ambiente do processo (o socket de teste vai aqui). */
  constructor(binary, env) {
    this.inbox = [];
    this.pending = Buffer.alloc(0);
    this.exit = null;
    this.child = spawn(binary, ["/nao/usado/manifest.json", "timbro@kauanbarateli"], { env, stdio: ["pipe", "pipe", "pipe"] });
    this.pid = this.child.pid;
    this.stderr = "";
    this.child.stderr.on("data", (chunk) => (this.stderr += chunk));
    this.child.stdout.on("data", (chunk) => this.#feed(chunk));
    this.child.stdin.on("error", () => undefined); // a ponte pode sair antes de a gente parar de escrever
    this.exited = new Promise((resolve) => this.child.once("exit", (code, signal) => resolve((this.exit = { code, signal }))));
  }

  #feed(chunk) {
    this.pending = Buffer.concat([this.pending, chunk]);
    while (this.pending.length >= 4) {
      const length = this.pending.readUInt32LE(0);
      if (this.pending.length < 4 + length) return;
      this.inbox.push(JSON.parse(this.pending.subarray(4, 4 + length).toString("utf8")));
      this.pending = this.pending.subarray(4 + length);
    }
  }

  send(message) {
    this.sendBody(Buffer.from(JSON.stringify(message), "utf8"));
  }

  sendBody(body) {
    const header = Buffer.alloc(4);
    header.writeUInt32LE(body.length);
    this.child.stdin.write(Buffer.concat([header, body]));
  }

  /** O primeiro quadro que `predicate` aceita, tirado da caixa de entrada. Falha se nenhum chegar em `ms`. */
  async take(description, predicate, ms = 5000) {
    const limit = Date.now() + ms;
    for (;;) {
      const index = this.inbox.findIndex(predicate);
      if (index >= 0) return this.inbox.splice(index, 1)[0];
      if (Date.now() > limit) throw new Error(`${description}: nada em ${ms} ms (caixa: ${JSON.stringify(this.inbox)})`);
      await sleep(25);
    }
  }

  /** Espera `ms` e devolve (e esvazia) o que chegou, para provar que algo NÃO foi enviado. */
  async quiet(ms = 600) {
    await sleep(ms);
    return this.inbox.splice(0);
  }

  drain() {
    return this.inbox.splice(0);
  }

  /** Fecha o stdin, como o Firefox faz ao encerrar a porta, e espera a ponte sair. */
  async close() {
    this.child.stdin.end();
    const result = await Promise.race([this.exited, sleep(4000).then(() => null)]);
    if (result === null) this.child.kill("SIGKILL");
    return result ?? (await this.exited);
  }
}
