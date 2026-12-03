// Roteiro do ticket 20 no Chrome ou no Chromium de verdade: carregar sem empacotar, vínculo,
// recarga, reconexão e persistência, com a versão anotada. É do Kauan: instalar o navegador e os
// poucos cliques dentro dele. O resto o roteiro faz e confere do lado do app.
//
//   make build
//   node docs/evidencias/20/verificar-navegador.mjs chrome      # ou chromium
//   node docs/evidencias/20/verificar-navegador.mjs chrome --so-preparar   # monta e confere sem abrir navegador
//
// NADA DE VERDADE: o navegador abre com um perfil descartável (`--user-data-dir` numa pasta
// temporária), onde também vai o manifesto da ponte; os seus perfis, os seus manifestos e o seu
// Timbro não são tocados. Todo o tráfego passa por um proxy deste roteiro, que atende
// `meet.google.com` com uma página de teste local e recusa o resto. O Timbro é uma cópia isolada,
// com `--fake-session`. Não grava áudio nem toca som.
//
// Por que carregar à mão: o Google Chrome de marca deixou de aceitar `--load-extension` na versão
// 137. O Chromium ainda aceita, mas o que o ticket pede é a extensão carregada sem empacotar que
// **persiste** no modo de desenvolvedor, então os dois seguem o mesmo passo em chrome://extensions.
//
// Escreve docs/evidencias/20/navegadores/<navegador>-<versão>.md.
import { execFileSync, spawn } from "node:child_process";
import { chmodSync, copyFileSync, existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import http from "node:http";
import https from "node:https";
import net from "node:net";
import { homedir } from "node:os";
import { join } from "node:path";
import { createInterface } from "node:readline/promises";

import { buildExtension, CHROME_ID, deletePreferences, fail, frame, here, HOST, isolate, MEET_URL, readFrames, report, requireBuild, sleep, startApp, until, workFolder } from "./comum.mjs";

const BROWSERS = {
  chrome: { label: "Chrome", app: "Google Chrome.app", binary: "Google Chrome", bundleID: "com.google.Chrome" },
  chromium: { label: "Chromium", app: "Chromium.app", binary: "Chromium", bundleID: "org.chromium.Chromium" },
};

const flavor = process.argv[2];
const prepareOnly = process.argv.includes("--so-preparar");
const target = BROWSERS[flavor];
if (!target) fail("Uso: node docs/evidencias/20/verificar-navegador.mjs chrome|chromium [--so-preparar]");

const applications = [process.env.TIMBRO_APPLICATIONS_DIR ?? "/Applications", join(homedir(), "Applications")];
const bundle = applications.map((folder) => join(folder, target.app)).find((path) => existsSync(path));
if (!bundle && !prepareOnly) fail(`O ${target.label} não está instalado. Instale-o (é um passo seu) e rode de novo.`);
const version = bundle ? execFileSync("plutil", ["-extract", "CFBundleShortVersionString", "raw", "-o", "-", join(bundle, "Contents", "Info.plist")], { encoding: "utf8" }).trim() : null;
if (!prepareOnly && !process.stdin.isTTY) fail("O roteiro pergunta coisas: rode num terminal.");

requireBuild();
const work = workFolder();
const socket = join(work, "p.sock");
const profile = join(work, "perfil");
const log = report();
let app;
let browser;
let server;

/** A extensão numa pasta que o seletor do Chrome alcança fácil (as temporárias ficam escondidas). */
const loadFolder = join(homedir(), "TimbroProvas", `extensao-${flavor}-ticket-20`);

/** O manifesto da ponte dentro do perfil descartável: com `--user-data-dir`, é lá que o navegador procura. */
function installBridge(bridge) {
  mkdirSync(join(work, "ponte"), { recursive: true });
  const copy = join(work, "ponte", "timbro-bridge");
  copyFileSync(bridge, copy);
  chmodSync(copy, 0o755);
  const wrapper = join(work, "ponte", "ponte-de-teste.sh");
  writeFileSync(wrapper, `#!/bin/sh\nTIMBRO_BRIDGE_SOCKET='${socket}' exec '${copy}' "$@"\n`);
  chmodSync(wrapper, 0o755);
  const hosts = join(profile, "NativeMessagingHosts");
  mkdirSync(hosts, { recursive: true });
  writeFileSync(join(hosts, `${HOST}.json`), `${JSON.stringify({ name: HOST, description: "Ponte do Timbro (roteiro do ticket 20)", path: wrapper, type: "stdio", allowed_origins: [`chrome-extension://${CHROME_ID}/`] }, null, 2)}\n`);
  return { wrapper, copy };
}

/** Os processos da ponte deste roteiro, e só eles: o caminho está dentro da pasta temporária. */
function bridgePids(copy) {
  try {
    return execFileSync("pgrep", ["-f", copy], { encoding: "utf8" }).trim().split("\n").filter(Boolean).map(Number);
  } catch {
    return [];
  }
}

/** A página no lugar da reunião, por um proxy local que não deixa nada sair do Mac. */
async function startPages() {
  const key = join(work, "chave.pem");
  const certificate = join(work, "certificado.pem");
  execFileSync("openssl", ["req", "-x509", "-newkey", "rsa:2048", "-nodes", "-days", "1", "-subj", "/CN=meet.google.com", "-addext", "subjectAltName=DNS:meet.google.com", "-keyout", key, "-out", certificate], { stdio: "ignore" });
  const page = `<!doctype html><html lang="pt-BR"><head><meta charset="utf-8"><title>Teste local do Timbro</title></head><body><h1>Teste local do Timbro</h1><p>Página local no lugar de uma reunião. Nada daqui vai ao Google.</p></body></html>`;
  const pages = https.createServer({ key: readFileSync(key), cert: readFileSync(certificate) }, (request, response) => {
    response.writeHead(200, { "content-type": "text/html; charset=utf-8", "cache-control": "no-store" });
    response.end(page);
  });
  await new Promise((resolve) => pages.listen(0, "127.0.0.1", resolve));
  const sockets = new Set();
  const proxy = http.createServer((request, response) => response.writeHead(502).end());
  proxy.on("connect", (request, client, head) => {
    sockets.add(client);
    client.on("error", () => undefined);
    if (request.url !== "meet.google.com:443") return void client.end("HTTP/1.1 502 Bad Gateway\r\n\r\n");
    const upstream = net.connect(pages.address().port, "127.0.0.1", () => {
      client.write("HTTP/1.1 200 Connection Established\r\n\r\n");
      upstream.write(head);
      upstream.pipe(client).pipe(upstream);
    });
    sockets.add(upstream);
    upstream.on("error", () => client.destroy());
  });
  await new Promise((resolve) => proxy.listen(0, "127.0.0.1", resolve));
  return {
    port: proxy.address().port,
    close() {
      for (const item of sockets) item.destroy();
      proxy.close();
      pages.closeAllConnections();
      pages.close();
    },
  };
}

function browserArguments(url) {
  return [
    `--user-data-dir=${profile}`,
    `--proxy-server=http://127.0.0.1:${server.port}`,
    // O certificado é o da página de teste; só vale para este perfil descartável.
    "--ignore-certificate-errors",
    "--no-first-run",
    "--no-default-browser-check",
    "--use-mock-keychain",
    "--mute-audio",
    url,
  ];
}

const binary = () => join(bundle, "Contents", "MacOS", target.binary);

function openBrowser(url) {
  const child = spawn(binary(), browserArguments(url), { stdio: "ignore" });
  const exited = new Promise((resolve) => child.once("exit", resolve));
  return {
    child,
    /** Abre outra aba na mesma instância: o segundo processo repassa o endereço e sai. */
    openTab: (address) => void spawn(binary(), browserArguments(address), { stdio: "ignore" }).unref(),
    async close() {
      if (child.exitCode === null) child.kill("SIGTERM");
      await Promise.race([exited, sleep(10_000)]);
      if (child.exitCode === null) child.kill("SIGKILL");
    },
  };
}

const terminal = prepareOnly ? null : createInterface({ input: process.stdin, output: process.stdout });
const pause = (text) => terminal.question(`\n▶ ${text}\n  Enter quando terminar… `);
async function confirm(name, question) {
  const answer = (await terminal.question(`\n? ${question} [s/n] `)).trim().toLowerCase();
  return log.note(name, answer.startsWith("s"), answer.startsWith("s") ? "conferido por você" : `você respondeu "${answer}"`);
}

/** Uma verificação que não aborta o roteiro: o que falhar fica anotado, e os passos seguintes rodam. */
async function check(name, body) {
  try {
    const detail = await body();
    return log.note(name, true, detail ?? "");
  } catch (error) {
    return log.note(name, false, error.message);
  }
}

const connectedLine = `Conectada · ${target.label}`;
const linkedLine = `Meet vinculado · ${target.label}`;
const waitConnected = (ms = 60_000) => app.waitState(`o app ver a extensão (${connectedLine})`, (s) => s.settings.integrations.extension === connectedLine, ms);
const waitLinked = (ms = 30_000) => app.waitState(`o vínculo (${linkedLine})`, (s) => s.bridge.panelLine === linkedLine, ms);

async function startRecording() {
  app.session(`choose-app:${target.bundleID}`);
  app.session("start");
}

try {
  const extension = buildExtension(work);
  const copy = isolate(work);
  const bridge = installBridge(copy.bridge);
  server = await startPages();
  const launchApp = () => startApp({ work, ...copy, socket });
  app = launchApp();
  await app.ready();

  if (prepareOnly) {
    log.heading("Preparação, sem navegador");
    await check("A ponte do perfil descartável fala com o Timbro de teste", async () => {
      const child = spawn(bridge.wrapper, [`chrome-extension://${CHROME_ID}/`], { stdio: ["pipe", "pipe", "ignore"] });
      const messages = [];
      readFrames(child.stdout, (message) => messages.push(message));
      child.stdin.write(frame({ v: 1, type: "hello", browser: flavor, extensionVersion: "0.1.0" }));
      try {
        await until("o status", () => messages.find((m) => m.type === "status"));
        await waitConnected(10_000);
        if (bridgePids(bridge.copy).length !== 1) throw new Error("o processo da ponte não foi achado pelo caminho");
      } finally {
        child.stdin.end();
        child.kill();
      }
      return connectedLine;
    });
    await check("O proxy atende só o meet.google.com", async () => {
      const answer = await new Promise((resolve, reject) => {
        const request = http.request({ host: "127.0.0.1", port: server.port, method: "CONNECT", path: "example.com:443" });
        request.on("connect", (response, tunnel) => {
          tunnel.destroy();
          resolve(response.statusCode);
        });
        request.on("error", reject);
        request.end();
      });
      if (answer !== 502) throw new Error(`respondeu ${answer} para example.com`);
    });
    log.note("A extensão empacotada para o Chrome está pronta para carregar", existsSync(join(extension, "manifest.json")));
  } else {
    rmSync(loadFolder, { recursive: true, force: true });
    mkdirSync(loadFolder, { recursive: true });
    execFileSync("ditto", [extension, loadFolder]);

    log.heading(`${target.label} ${version}`);
    browser = openBrowser("chrome://extensions");
    console.log(`\nAbri o ${target.label} ${version} com um perfil descartável. Nele (se a aba não abrir em chrome://extensions, digite o endereço):\n  1. ligue "Modo do desenvolvedor";\n  2. clique em "Carregar sem compactação";\n  3. escolha a pasta TimbroProvas/${`extensao-${flavor}-ticket-20`} da sua pasta pessoal.\nO roteiro segue sozinho quando a extensão falar com o Timbro de teste (até 5 minutos).`);
    await check("Carregada sem empacotar, a extensão abre a ponte e se apresenta como este navegador", async () => {
      await waitConnected(300_000);
      return connectedLine;
    });
    await confirm("O ID mostrado em chrome://extensions é o fixado pela key", `Em chrome://extensions, o ID do Timbro é ${CHROME_ID} e não há botão "Erros"?`);

    browser.openTab(MEET_URL);
    await sleep(3_000);
    await startRecording();
    await check("Gravando o áudio deste navegador, a aba da reunião vincula sozinha", async () => {
      await waitLinked();
      return linkedLine;
    });
    await confirm("O popup mostra a aba vinculada e fala deste navegador", `Na aba "Teste local do Timbro", o popup do Timbro diz "Vinculada à gravação", e o pé dele diz "…o áudio do ${target.label}…"?`);

    await pause('Recarregue a aba "Teste local do Timbro" (⌘R).');
    await sleep(3_000);
    await check("Recarregar a aba mantém o vínculo", async () => {
      await waitLinked(10_000);
    });

    await check("A ponte cai: o navegador abre outra e o vínculo volta sozinho", async () => {
      const before = bridgePids(bridge.copy);
      if (before.length === 0) throw new Error("não achei o processo da ponte");
      for (const pid of before) process.kill(pid, "SIGKILL");
      await until("uma ponte nova", () => bridgePids(bridge.copy).some((pid) => !before.includes(pid)), 40_000);
      await waitLinked();
      return `pid ${before.join(", ")} → ${bridgePids(bridge.copy).join(", ")}`;
    });

    app.session("pause");
    await sleep(70_000);
    app.session("resume");
    await check("Depois de 70 s em pausa, sem nada na tela, o vínculo continua", async () => {
      await waitLinked();
    });

    await app.finishRecording();
    await app.stop();
    console.log("\nFechei o Timbro de teste por 40 s para a extensão ficar sem ninguém do outro lado…");
    await sleep(40_000);
    app = launchApp();
    await app.ready();
    await check("O app fecha e volta: a extensão reconecta sem clique", async () => {
      await waitConnected(90_000);
    });
    await startRecording();
    await check("Na gravação seguinte, a aba vincula sozinha de novo", async () => {
      await waitLinked();
    });
    await app.finishRecording();

    await pause('Em chrome://extensions, clique em ↻ (recarregar) no Timbro. Depois recarregue a aba "Teste local do Timbro" (⌘R): o Chrome não põe o script de conteúdo em abas que já estavam abertas.');
    await check("Recarregar a extensão e a aba: ela reconecta", async () => {
      await waitConnected();
    });
    await startRecording();
    await check("…e a aba volta a vincular", async () => {
      await waitLinked();
    });
    await app.finishRecording();

    await browser.close();
    await app.waitState("o app perder a extensão", (s) => s.settings.integrations.extension === "Não conectada", 15_000).catch(() => undefined);
    browser = openBrowser(MEET_URL);
    await check("Fechar e reabrir o navegador: a extensão continua carregada e conecta sozinha", async () => {
      await waitConnected(60_000);
    });
    await startRecording();
    await check("…e a aba vincula na gravação seguinte", async () => {
      await waitLinked();
    });
    await app.finishRecording();
  }
} catch (error) {
  log.note("O roteiro chegou ao fim", false, error.message);
} finally {
  terminal?.close();
  await browser?.close();
  await app?.stop();
  server?.close();
  deletePreferences();
  rmSync(work, { recursive: true, force: true });
  if (!prepareOnly) rmSync(loadFolder, { recursive: true, force: true });
}

if (!prepareOnly) {
  const macos = execFileSync("sw_vers", ["-productVersion"], { encoding: "utf8" }).trim();
  mkdirSync(join(here, "navegadores"), { recursive: true });
  const file = join(here, "navegadores", `${flavor}-${version}.md`);
  writeFileSync(file, log.markdown(`${target.label} ${version} (ticket 20)`, `Execução: ${new Date().toISOString()} · macOS ${macos} · extensão sem empacotar num perfil descartável, ponte no mesmo perfil, Timbro de teste com \`--fake-session\`, página local no lugar do Meet. Gerado por \`verificar-navegador.mjs\`.`));
  console.log(`\nRelatório em docs/evidencias/20/navegadores/${flavor}-${version}.md`);
}
console.log(`\n${log.failures() === 0 ? "Tudo certo." : `${log.failures()} falha(s).`}`);
process.exit(log.failures() === 0 ? 0 : 1);
