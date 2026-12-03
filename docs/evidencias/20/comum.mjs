// Peças comuns das duas verificações do ticket 20 (sem-navegador.mjs e verificar-navegador.mjs).
//
// O Timbro roda numa cópia isolada (outro nome de executável, outro identificador e outro prefixo
// de depuração, do mesmo tamanho), com `--fake-session` e um socket só dele: as notificações de
// depuração chegam a todo build Debug aberto, e assim os comandos daqui não chegam ao Timbro de
// quem usa a máquina, nem os dele chegam à cópia. Nada toca o microfone, a rede, o som, os
// manifestos nem os perfis de verdade. Só encerra os processos que abriu, pelo PID.
import { execFileSync, spawn } from "node:child_process";
import { existsSync, mkdtempSync, readFileSync, realpathSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

export const here = dirname(fileURLToPath(import.meta.url));
export const root = join(here, "..", "..", "..");
export const CHROME_ID = "iheikmjgdpnljaikoanlfnlngmmhdglk";
export const HOST = "com.kauanbarateli.timbro";
export const MEET_URL = "https://meet.google.com/abc-defg-hij";

const builtApp = join(root, "build", "DerivedData", "Build", "Products", "Debug", "Timbro.app");
const developerDir = process.env.DEVELOPER_DIR ?? "/Applications/Xcode.app/Contents/Developer";
const PREFIX = "timbro.t20vf."; // do mesmo tamanho de "timbro.debug."
const APP_NAME = "TimbroT20";
const BUNDLE_ID = "com.kauanbarateli.timbro.t20vf";
const SUITE = "com.kauanbarateli.timbro.t20-verificacao";

export const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

export function fail(message) {
  console.error(message);
  process.exit(2);
}

/** A pasta de trabalho descartável, com o caminho curto o bastante para um socket. */
export function workFolder() {
  const work = realpathSync(mkdtempSync(join(tmpdir(), "t20-")));
  if (Buffer.byteLength(join(work, "p.sock")) > 100) fail(`Caminho de socket longo demais para o macOS: ${work}`);
  return work;
}

/** O resultado de cada verificação, na tela e para o relatório. */
export function report() {
  const results = [];
  return {
    results,
    heading(title) {
      results.push({ heading: title });
      console.log(`\n── ${title}`);
    },
    note(name, ok, detail = "") {
      results.push({ name, ok: Boolean(ok), detail });
      console.log(`${ok ? "OK    " : "FALHOU"} ${name}${detail ? ` · ${detail}` : ""}`);
      return Boolean(ok);
    },
    failures: () => results.filter((r) => r.ok === false).length,
    markdown(title, preamble) {
      const checks = results.filter((r) => !r.heading);
      const lines = [`# ${title}`, "", preamble, "", `**${checks.filter((r) => r.ok).length} de ${checks.length} verificações passaram.**`, ""];
      for (const r of results) {
        if (r.heading) lines.push("", `## ${r.heading}`, "", "| | Verificação | Detalhe |", "|---|---|---|");
        else lines.push(`| ${r.ok ? "✓" : "✗"} | ${r.name} | ${String(r.detail).replaceAll("|", "\\|")} |`);
      }
      return `${lines.join("\n")}\n`;
    },
  };
}

export async function until(description, predicate, ms = 15_000) {
  const limit = Date.now() + ms;
  let last;
  while (Date.now() < limit) {
    last = await predicate();
    if (last) return last;
    await sleep(200);
  }
  throw new Error(`${description}: não aconteceu em ${ms / 1000} s`);
}

export function requireBuild() {
  if (!existsSync(join(builtApp, "Contents", "MacOS", "Timbro"))) fail("Falta o app: rode `make build`.");
  if (!existsSync(join(root, "Extension", "node_modules"))) fail("Falta a extensão: rode `make test-ext` uma vez.");
}

/** A extensão do Chrome e do Chromium empacotada numa pasta à parte. */
export function buildExtension(work) {
  execFileSync(process.execPath, [join(root, "Extension", "scripts", "build.mjs"), "--browser=chrome", `--out-root=${join(work, "ext")}`], { stdio: "ignore" });
  return join(work, "ext", "dist-chrome");
}

function swapPrefix(source, destination) {
  const data = readFileSync(source);
  const old = Buffer.from("timbro.debug.");
  const fresh = Buffer.from(PREFIX);
  if (old.length !== fresh.length || !data.includes(old)) fail(`Não consegui trocar o prefixo de depuração em ${source}.`);
  for (let at = data.indexOf(old); at >= 0; at = data.indexOf(old, at + 1)) fresh.copy(data, at);
  writeFileSync(destination, data);
}

/** A cópia isolada do app e o gancho de depuração com o prefixo dela. */
export function isolate(work) {
  const copy = join(work, `${APP_NAME}.app`);
  execFileSync("ditto", [builtApp, copy]);
  const executable = join(copy, "Contents", "MacOS", APP_NAME);
  execFileSync("mv", [join(copy, "Contents", "MacOS", "Timbro"), executable]);
  const info = join(copy, "Contents", "Info.plist");
  for (const [key, value] of [["CFBundleExecutable", APP_NAME], ["CFBundleIdentifier", BUNDLE_ID], ["CFBundleName", "Timbro TESTE"]]) {
    execFileSync("plutil", ["-replace", key, "-string", value, info]);
  }
  swapPrefix(executable, executable);
  execFileSync("codesign", ["--force", "--sign", "-", copy], { stdio: "ignore" });

  const hookSource = join(work, "gancho.swift");
  swapPrefix(join(root, "docs", "evidencias", "01", "timbro-debug.swift"), hookSource);
  const hook = join(work, "gancho");
  execFileSync("swiftc", [hookSource, "-o", hook], { env: { ...process.env, DEVELOPER_DIR: developerDir }, stdio: "ignore" });
  return { executable, hook, bridge: join(copy, "Contents", "Helpers", "timbro-bridge") };
}

/** O Timbro de teste, aberto. `command` e `dump` falam só com ele. */
export function startApp({ work, executable, hook, socket, extraEnv = {} }) {
  const app = spawn(executable, ["--fake-session", "--preferences-suite", SUITE], {
    env: { ...process.env, TIMBRO_BRIDGE_SOCKET: socket, TIMBRO_FAKE_FOLDER: join(work, "falso"), ...extraEnv },
    stdio: "ignore",
  });
  const exited = new Promise((resolve) => app.once("exit", resolve));
  let dumps = 0;
  const command = (...args) => execFileSync(hook, args, { stdio: "ignore" });
  async function dump() {
    const file = join(work, `estado-${app.pid}-${++dumps}.json`);
    for (let attempt = 0; attempt < 60; attempt += 1) {
      if (app.exitCode !== null) throw new Error("o Timbro de teste saiu");
      if (attempt % 10 === 0) command("dump-state", file);
      await sleep(100);
      try {
        const state = JSON.parse(readFileSync(file, "utf8"));
        rmSync(file, { force: true });
        return state;
      } catch {
        // ainda não escreveu
      }
    }
    throw new Error("o Timbro de teste não respondeu");
  }
  return {
    pid: app.pid,
    command,
    dump,
    session: (action) => command("session", action),
    ready: () => until("o Timbro de teste abrir", () => dump().catch(() => null), 30_000),
    waitState: (description, predicate, ms) => until(description, async () => predicate(await dump()), ms),
    /** Encerra a gravação em curso, se houver, e fecha o painel do arquivo salvo. */
    async finishRecording() {
      const { state } = (await dump()).session;
      if (state === "ready") return;
      if (state === "recording" || state === "paused") command("session", "stop");
      await until("o arquivo salvo", async () => (await dump()).session.state === "saved", 30_000);
      command("session", "dismiss");
      await until("o Timbro voltar ao repouso", async () => (await dump()).session.state === "ready");
    },
    async stop() {
      if (app.exitCode === null) app.kill();
      await Promise.race([exited, sleep(5_000)]);
      if (app.exitCode === null) app.kill("SIGKILL");
    },
  };
}

export function deletePreferences() {
  try {
    execFileSync("defaults", ["delete", SUITE], { stdio: "ignore" });
  } catch {
    // não chegou a gravar
  }
}

// ── Native Messaging ────────────────────────────────────────────────────────

export function frame(message) {
  const body = Buffer.from(JSON.stringify(message), "utf8");
  const header = Buffer.alloc(4);
  header.writeUInt32LE(body.length, 0);
  return Buffer.concat([header, body]);
}

/** Chama `deliver` para cada mensagem enquadrada que chegar em `stream`. */
export function readFrames(stream, deliver) {
  let pending = Buffer.alloc(0);
  stream.on("data", (chunk) => {
    pending = Buffer.concat([pending, chunk]);
    while (pending.length >= 4 && pending.length >= 4 + pending.readUInt32LE(0)) {
      const length = pending.readUInt32LE(0);
      const message = JSON.parse(pending.subarray(4, 4 + length).toString("utf8"));
      pending = pending.subarray(4 + length);
      deliver(message);
    }
  });
}
