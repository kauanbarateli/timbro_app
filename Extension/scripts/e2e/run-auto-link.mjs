// E2E do vínculo automático (D8): o Timbro de verdade (build Debug, `--fake-session`), o `timbro-bridge` instalado e a
// extensão aberta pelo próprio `make ext-run`, num perfil temporário.
//
// NENHUMA REUNIÃO DE VERDADE: todo o tráfego do Firefox de teste passa por um proxy deste script, que atende
// `meet.google.com` com uma página de teste local e recusa o resto. O Firefox roda sem janela (MOZ_HEADLESS) e mudo
// (`media.volume_scale` 0), e o "som" da aba é uma onda fraca (cerca de −60 dBFS), só para o navegador marcá-la como
// tocando: com o volume zerado, nada sai no fone.
//
// Pré-requisitos: `make build` e `make install-host` (a ponte instalada repassa os quadros como estão). Usa um socket só
// dele (TIMBRO_BRIDGE_SOCKET) e para se aparecer um Timbro que não é o dele, porque as notificações de depuração chegam a
// todos. Só encerra o que abriu.
//
//   node Extension/scripts/e2e/run-auto-link.mjs
//
// Salva o relatório e as imagens do popup em docs/evidencias/11/vinculo-automatico/.
import { execFileSync, spawn } from "node:child_process";
import { existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import http from "node:http";
import https from "node:https";
import net, { createServer } from "node:net";
import { homedir, tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

import { Marionette } from "./marionette.mjs";

const root = join(dirname(fileURLToPath(import.meta.url)), "..", "..", "..");
const evidence = join(root, "docs", "evidencias", "11", "vinculo-automatico");
const appBinary = join(root, "build", "DerivedData", "Build", "Products", "Debug", "Timbro.app", "Contents", "MacOS", "Timbro");
const manifestPath = join(homedir(), "Library", "Application Support", "Mozilla", "NativeMessagingHosts", "com.kauanbarateli.timbro.json");
const GECKO_ID = "timbro@kauanbarateli";
const MEET_A = "https://meet.google.com/abc-defg-hij";
const MEET_B = "https://meet.google.com/xyz-wxyz-abc";
const PAGE_MARK = "Teste local do Timbro";

const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));
/** Os descendentes de um processo. O pnpm abre outro grupo, então encerrar o grupo do `make` não alcança o Firefox. */
function descendants(root) {
  const rows = execFileSync("ps", ["-axo", "pid=,ppid="], { encoding: "utf8" }).trim().split("\n").map((line) => line.trim().split(/\s+/).map(Number));
  const found = [root];
  for (const parent of found) found.push(...rows.filter(([, ppid]) => ppid === parent).map(([pid]) => pid));
  return found.slice(1);
}
function fail(message) {
  console.error(message);
  process.exit(2);
}
if (!existsSync(appBinary)) fail("Falta o app: rode `make build`.");
if (!existsSync(manifestPath)) fail("Falta o host: rode `make install-host`.");
const manifest = JSON.parse(readFileSync(manifestPath, "utf8"));
if (manifest.description !== "Ponte do Timbro" || !existsSync(manifest.path)) fail(`O manifesto instalado não é uma ponte do Timbro que funciona (${manifest.description}).`);

const timbroPids = () => {
  try {
    return execFileSync("pgrep", ["-x", "Timbro"], { encoding: "utf8" }).trim().split("\n").filter(Boolean).map(Number);
  } catch {
    return [];
  }
};
if (timbroPids().length > 0) fail(`Já existe um Timbro aberto (pid ${timbroPids().join(", ")}). As notificações de depuração chegariam a ele.`);

mkdirSync(evidence, { recursive: true });
const work = mkdtempSync(join(tmpdir(), "timbro-va-"));
const socketPath = join(work, "p.sock");
if (Buffer.byteLength(socketPath) > 100) fail(`Caminho de socket longo demais para o macOS: ${socketPath}`);

const results = [];
const note = (name, ok, detail = "") => {
  results.push({ name, ok: Boolean(ok), detail });
  console.log(`${ok ? "OK    " : "FALHOU"} ${name}${detail ? ` · ${detail}` : ""}`);
  return ok;
};
const heading = (title) => {
  results.push({ heading: title });
  console.log(`\n── ${title}`);
};
async function until(description, predicate, ms = 15_000) {
  const limit = Date.now() + ms;
  let last;
  while (Date.now() < limit) {
    last = await predicate();
    if (last) return last;
    await sleep(150);
  }
  throw new Error(`${description}: não aconteceu em ${ms} ms`);
}
const freePort = () =>
  new Promise((resolve, reject) => {
    const server = createServer();
    server.once("error", reject);
    server.listen(0, "127.0.0.1", () => {
      const { port } = server.address();
      server.close(() => resolve(port));
    });
  });

// ── a página de teste no lugar do Meet ──────────────────────────────────────────────────────────────────────────────

/** Um segundo de onda a 33 unidades de 16 bits (cerca de −60 dBFS). Abaixo de uns −72 dBFS o Firefox a toma por silêncio. */
function almostSilentWav() {
  const rate = 8000;
  const data = Buffer.alloc(rate * 2);
  for (let i = 0; i < rate; i++) data.writeInt16LE(Math.round(33 * Math.sin((2 * Math.PI * 440 * i) / rate)), i * 2);
  const header = Buffer.alloc(44);
  header.write("RIFF", 0);
  header.writeUInt32LE(36 + data.length, 4);
  header.write("WAVEfmt ", 8);
  header.writeUInt32LE(16, 16);
  header.writeUInt16LE(1, 20);
  header.writeUInt16LE(1, 22);
  header.writeUInt32LE(rate, 24);
  header.writeUInt32LE(rate * 2, 28);
  header.writeUInt16LE(2, 32);
  header.writeUInt16LE(16, 34);
  header.write("data", 36);
  header.writeUInt32LE(data.length, 40);
  return Buffer.concat([header, data]);
}

const page = (code) => `<!doctype html><html lang="pt-BR"><head><meta charset="utf-8"><title>${PAGE_MARK} · ${code}</title></head>
<body><h1>${PAGE_MARK}</h1><p>Página local no lugar de uma reunião (${code}). Nada daqui vai ao Google.</p>
<audio id="tom" loop preload="auto" src="data:audio/wav;base64,${almostSilentWav().toString("base64")}"></audio></body></html>`;

const certKey = join(work, "chave.pem");
const certFile = join(work, "certificado.pem");
execFileSync("openssl", ["req", "-x509", "-newkey", "rsa:2048", "-nodes", "-days", "1", "-subj", "/CN=meet.google.com", "-addext", "subjectAltName=DNS:meet.google.com", "-keyout", certKey, "-out", certFile], { stdio: "ignore" });
const pages = https.createServer({ key: readFileSync(certKey), cert: readFileSync(certFile) }, (request, response) => {
  response.writeHead(200, { "content-type": "text/html; charset=utf-8", "cache-control": "no-store" });
  response.end(page((request.url ?? "/").replace(/^\/|\?.*$/g, "") || "inicio"));
});
const pagesPort = await freePort();
await new Promise((resolve) => pages.listen(pagesPort, "127.0.0.1", resolve));

const refused = new Set();
const sockets = new Set();
const proxy = http.createServer((request, response) => {
  refused.add(request.headers.host ?? "?");
  response.writeHead(502).end();
});
proxy.on("connect", (request, client, head) => {
  client.on("error", () => undefined);
  if (request.url !== "meet.google.com:443") {
    refused.add(request.url);
    client.end("HTTP/1.1 502 Bad Gateway\r\n\r\n");
    return;
  }
  const upstream = net.connect(pagesPort, "127.0.0.1", () => {
    client.write("HTTP/1.1 200 Connection Established\r\n\r\n");
    upstream.write(head);
    upstream.pipe(client).pipe(upstream);
  });
  upstream.on("error", () => client.destroy());
  for (const socket of [client, upstream]) sockets.add(socket);
});
const proxyPort = await freePort();
await new Promise((resolve) => proxy.listen(proxyPort, "127.0.0.1", resolve));

// ── o app ───────────────────────────────────────────────────────────────────────────────────────────────────────────
const developerDir = process.env.DEVELOPER_DIR ?? "/Applications/Xcode.app/Contents/Developer";
const debugTool = join(work, "timbro-debug");
execFileSync("swiftc", [join(root, "docs", "evidencias", "01", "timbro-debug.swift"), "-o", debugTool], { env: { ...process.env, DEVELOPER_DIR: developerDir }, stdio: "ignore" });

const app = spawn(appBinary, ["--fake-session"], { env: { ...process.env, TIMBRO_BRIDGE_SOCKET: socketPath }, stdio: "ignore" });
const appExited = new Promise((resolve) => app.once("exit", resolve));

function command(...args) {
  const strangers = timbroPids().filter((pid) => pid !== app.pid);
  if (strangers.length > 0) throw new Error(`apareceu outro Timbro (pid ${strangers.join(", ")}): nada mais é enviado`);
  execFileSync(debugTool, args, { stdio: "ignore" });
}
let dumps = 0;
async function dump() {
  const file = join(work, `estado-${++dumps}.json`);
  command("dump-state", file);
  for (let i = 0; i < 40; i++) {
    if (existsSync(file)) {
      try {
        return JSON.parse(readFileSync(file, "utf8"));
      } catch {
        /* ainda escrevendo */
      }
    }
    await sleep(100);
  }
  throw new Error("dump-state não respondeu");
}
const untilApp = (description, predicate, ms = 15_000) =>
  until(description, async () => {
    const state = await dump();
    return predicate(state) ? state : false;
  }, ms);
const isLinked = (state) => /^linked/.test(state.bridge.presence);
const isUnlinked = (state) => state.bridge.presence === "none";
async function session(action, expected) {
  command("session", action);
  await untilApp(`sessão ${expected}`, (state) => state.session.state === expected, 30_000);
}
const startRecording = () => session("start", "recording");
async function endRecording() {
  await session("stop", "saved");
  await session("dismiss", "ready");
}

// ── o Firefox, pelo `make ext-run` ──────────────────────────────────────────────────────────────────────────────────
let firefox = null;
let m = null;
let firefoxPid = null;
let makeLog = "";

async function openFirefox() {
  const marionettePort = await freePort();
  firefox = spawn("make", ["ext-run"], {
    cwd: root,
    detached: true, // grupo próprio: é o que este script encerra no fim
    stdio: ["ignore", "pipe", "pipe"],
    env: {
      ...process.env,
      TIMBRO_BRIDGE_SOCKET: socketPath,
      MOZ_HEADLESS: "1",
      MOZ_REMOTE_ALLOW_SYSTEM_ACCESS: "1",
      WEB_EXT_ARGS: "-marionette",
      WEB_EXT_PREF: `marionette.port=${marionettePort}`,
      WEB_EXT_NO_INPUT: "true",
      WEB_EXT_NO_RELOAD: "true",
    },
  });
  for (const stream of [firefox.stdout, firefox.stderr]) stream.on("data", (chunk) => (makeLog += chunk));
  m = new Marionette(marionettePort);
  await m.conectar();
  await m.enviar("WebDriver:NewSession", { acceptInsecureCerts: true }); // o certificado da página local é do próprio script
}

const unwrap = (r) => r?.value ?? r;
const script = (code, args = []) => m.executar(code, args);
const chrome = async (code, args = []) => {
  await m.enviar("Marionette:SetContext", { value: "chrome" });
  try {
    return await script(code, args);
  } finally {
    await m.enviar("Marionette:SetContext", { value: "content" });
  }
};
const switchTo = (handle) => m.enviar("WebDriver:SwitchToWindow", { handle });
const handles = async () => unwrap(await m.enviar("WebDriver:GetWindowHandles"));
const currentURL = async () => String(unwrap(await m.enviar("WebDriver:GetCurrentURL")));
const asyncScript = async (code) => unwrap(await m.enviar("WebDriver:ExecuteAsyncScript", { script: code, args: [], sandbox: "default", newSandbox: true }));

let popupHandle = null;
let popupBase = null;
/** Roda código com o `browser` da extensão, na aba do popup. */
async function ext(code) {
  await switchTo(popupHandle);
  const raw = await asyncScript(`const done = arguments[arguments.length - 1]; const browser = window.wrappedJSObject.browser;
    (async () => { ${code} })().then((v) => done(JSON.stringify(v ?? null))).catch((e) => done(JSON.stringify('ERR ' + e)));`);
  return JSON.parse(raw);
}
const tabId = (url) => ext(`return (await browser.tabs.query({})).find((t) => (t.url ?? '').startsWith('${url}'))?.id ?? null;`);
const audible = (id) => ext(`return (await browser.tabs.get(${id})).audible;`);
const linkIdOf = (id) => ext(`return (await browser.storage.session.get('timbro.links'))['timbro.links']?.links?.['${id}']?.linkId ?? null;`);
const badge = (id) => ext(`return await browser.action.getBadgeText({ tabId: ${id} });`);

async function openPopup() {
  const url = await chrome(
    `const url = WebExtensionPolicy.getByID(arguments[0]).getURL("popup.html");
     gBrowser.selectedTab = gBrowser.addTab(url, { triggeringPrincipal: Services.scriptSecurityManager.getSystemPrincipal() });
     return url;`,
    [GECKO_ID],
  );
  await sleep(800);
  for (const handle of await handles()) {
    await switchTo(handle);
    if ((await currentURL()) === url) {
      popupHandle = handle;
      popupBase = url;
      return;
    }
  }
  throw new Error("a aba do popup não apareceu");
}

async function waitLoaded() {
  for (let i = 0; i < 60; i++) {
    if ((await script("return document.readyState")) === "complete") return;
    await sleep(250);
  }
}
async function openTab(url) {
  await switchTo(popupHandle);
  const { handle } = unwrap(await m.enviar("WebDriver:NewWindow", { type: "tab" }));
  await switchTo(handle);
  await m.enviar("WebDriver:Navigate", { url });
  await waitLoaded();
  const title = await script("return document.title");
  if (!title.startsWith(PAGE_MARK)) throw new Error(`a aba ${url} não é a página local: "${title}"`);
  return handle;
}
async function reload(handle) {
  await switchTo(handle);
  await m.enviar("WebDriver:Refresh");
  await waitLoaded();
}
async function closeTab(handle) {
  await switchTo(handle);
  await m.enviar("WebDriver:CloseWindow");
  await switchTo(popupHandle);
}
async function play(handle) {
  await switchTo(handle);
  const result = await asyncScript(`const done = arguments[arguments.length - 1]; document.getElementById('tom').play().then(() => done('ok')).catch((e) => done('ERR ' + e));`);
  if (result !== "ok") throw new Error(`a página não tocou: ${result}`);
}
async function stopPlaying(handle) {
  await switchTo(handle);
  await script("document.getElementById('tom').pause()");
}

/** Aponta o popup para uma aba do navegador e espera ele desenhar. */
async function pointPopupAt(id) {
  await switchTo(popupHandle);
  await script("window.location.href = arguments[0]", [`${popupBase}?tab=${id}`]);
  await sleep(500);
  await until("popup desenhado", async () => (await script("const p = document.getElementById('pref'); return p !== null && !p.hidden")) === true);
}
const popup = () =>
  script(`const text = (id) => { const e = document.getElementById(id); return e.hidden ? null : e.textContent; };
    return { state: document.getElementById('panel').dataset.state, title: text('title'), button: text('primary'), autoLink: document.getElementById('auto-link').checked };`);
async function waitPopup(state, ms = 15_000) {
  let last;
  try {
    return await until(`popup em ${state}`, async () => ((last = await popup()), last.state === state ? last : false), ms);
  } catch (error) {
    throw new Error(`${error.message} (final: ${JSON.stringify(last)})`);
  }
}
async function click(selector) {
  const found = unwrap(await m.enviar("WebDriver:FindElement", { using: "css selector", value: selector }));
  await m.enviar("WebDriver:ElementClick", { id: Object.values(found)[0] });
  await sleep(400);
}
async function shot(name) {
  const found = unwrap(await m.enviar("WebDriver:FindElement", { using: "css selector", value: "#panel" }));
  const png = unwrap(await m.enviar("WebDriver:TakeScreenshot", { id: Object.values(found)[0], full: false, hash: false, scroll: true }));
  writeFileSync(join(evidence, `${name}.png`), Buffer.from(png, "base64"));
}
/** Dá ao automático tempo de agir e confere que ele não agiu. */
async function staysUnlinked(ms = 3000) {
  const deadline = Date.now() + ms;
  while (Date.now() < deadline) {
    if (!isUnlinked(await dump())) return false;
    await sleep(300);
  }
  return true;
}

const step = async (name, fn) => {
  try {
    await fn();
  } catch (error) {
    note(name, false, String(error.message ?? error));
    if (popupHandle) await switchTo(popupHandle).catch(() => undefined);
  }
};

try {
  await until("socket da ponte", () => existsSync(socketPath));
  await until("app responde", async () => Boolean(await dump().catch(() => null)));
  command("session", "choose-firefox");

  await openFirefox();
  const profile = await chrome("return Services.dirsvc.get('ProfD', Ci.nsIFile).path");
  if (profile.includes("/Library/Application Support/Firefox/")) throw new Error(`perfil que não é temporário: ${profile}`);
  await chrome(
    `Services.prefs.setStringPref("network.proxy.ssl", "127.0.0.1"); Services.prefs.setIntPref("network.proxy.ssl_port", arguments[0]);
     Services.prefs.setStringPref("network.proxy.http", "127.0.0.1"); Services.prefs.setIntPref("network.proxy.http_port", arguments[0]);
     Services.prefs.setIntPref("network.proxy.type", 1);
     Services.prefs.setStringPref("media.volume_scale", "0.0"); Services.prefs.setIntPref("media.autoplay.default", 0);
     Services.prefs.setIntPref("extensions.background.idle.timeout", 5000);`,
    [proxyPort],
  );
  firefoxPid = await chrome("return Services.appinfo.processID");

  heading("Preparo");
  const policy = await chrome("const p = WebExtensionPolicy.getByID(arguments[0]); return p ? { name: p.name, version: p.extension.version } : null", [GECKO_ID]);
  note("`make ext-run` abriu o Firefox sem janela, num perfil temporário, com a extensão como complemento temporário", policy?.name === "Timbro", JSON.stringify(policy));

  let meetA = (await handles())[0];
  await switchTo(meetA);
  await m.enviar("WebDriver:Navigate", { url: MEET_A });
  await waitLoaded();
  note("meet.google.com é atendido pela página de teste local", (await script("return document.title")).startsWith(PAGE_MARK), await script("return document.title"));
  await openPopup();
  let idA = await tabId(MEET_A);
  await pointPopupAt(idA);

  await step("Sem gravação", async () => {
    const view = await waitPopup("sem-gravacao");
    note("Com o app ocioso nada é vinculado, e a chave \"Vincular automaticamente\" vem ligada", view.autoLink === true && isUnlinked(await dump()), JSON.stringify(view));
    await shot("01-sem-gravacao");
  });

  heading("Uma aba de reunião");
  await step("Vínculo automático", async () => {
    await startRecording();
    const state = await untilApp("vínculo sem clique", isLinked);
    await switchTo(popupHandle);
    const view = await waitPopup("vinculada");
    note("Iniciar a gravação com o Firefox como origem vincula sozinho a única aba de reunião, sem clique", state.bridge.panelLine === "Meet vinculado · Firefox", `${view.title} · ${state.bridge.panelLine}`);
    note("A aba vinculada ganha o selo", (await badge(idA)) === "●");
    await switchTo(popupHandle);
    await shot("02-vinculada-sozinha");
  });
  await step("Recarga", async () => {
    const before = await linkIdOf(idA);
    await reload(meetA);
    await sleep(1500);
    const after = await linkIdOf(idA);
    note("Recarregar a aba mantém o mesmo vínculo", before !== null && before === after && isLinked(await dump()), `linkId igual: ${before === after}`);
  });
  await step("Desvincular à mão", async () => {
    await pointPopupAt(idA);
    await waitPopup("vinculada");
    await click("#primary");
    await untilApp("sem vínculo", isUnlinked);
    command("session", "pause");
    await sleep(800);
    command("session", "resume");
    await reload(meetA);
    await play(meetA);
    const stayed = await staysUnlinked();
    await stopPlaying(meetA);
    await switchTo(popupHandle);
    const view = await waitPopup("pronto");
    note("Desvincular durante a gravação não revincula sozinho: nem na pausa e retomada, nem na recarga, nem quando a aba toca", stayed && view.button === "Vincular esta aba", JSON.stringify(view));
    await shot("03-desvinculada-pede-clique");
  });
  await step("Sessão seguinte", async () => {
    await endRecording();
    await startRecording();
    await untilApp("vínculo na sessão nova", isLinked);
    note("A gravação seguinte volta a vincular sozinha", true);
  });
  await step("Fechar a aba", async () => {
    await closeTab(meetA);
    await untilApp("link.close", isUnlinked);
    note("Fechar a aba vinculada encerra o vínculo no app (link.close)", true);
    meetA = await openTab(MEET_A);
    idA = await tabId(MEET_A);
    await untilApp("vínculo da aba nova", isLinked);
    note("Uma reunião aberta com a gravação já em curso é vinculada ao carregar", (await badge(idA)) === "●");
    await endRecording();
  });

  heading("Duas abas de reunião");
  let meetB = null;
  let idB = null;
  await step("Sem som", async () => {
    meetB = await openTab(MEET_B);
    idB = await tabId(MEET_B);
    note("Nenhuma das duas abas está tocando", (await audible(idA)) === false && (await audible(idB)) === false);
    await startRecording();
    const stayed = await staysUnlinked();
    await pointPopupAt(idB);
    const viewB = await waitPopup("pronto");
    await pointPopupAt(idA);
    const viewA = await waitPopup("pronto");
    note("Duas abas sem som: não vincula nenhuma, e o popup das duas segue pedindo o clique", stayed && viewA.button === "Vincular esta aba" && viewB.button === "Vincular esta aba", JSON.stringify(viewB));
    await shot("04-duas-sem-som");
  });
  await step("Uma começa a tocar", async () => {
    await play(meetB);
    await until("aba marcada como tocando", async () => (await audible(idB)) === true);
    await untilApp("vínculo da que toca", isLinked);
    await sleep(300);
    note("Quando uma das duas começa a tocar, é ela que fica vinculada", (await badge(idB)) === "●" && (await badge(idA)) !== "●", `selo B=${await badge(idB)} A=${await badge(idA)}`);
    await endRecording();
  });
  await step("Uma já tocando", async () => {
    await until("aba ainda tocando", async () => (await audible(idB)) === true);
    await startRecording();
    await untilApp("vínculo da que toca", isLinked);
    await sleep(300);
    note("Duas abas, uma já tocando no começo da gravação: vincula a que toca", (await badge(idB)) === "●" && (await badge(idA)) !== "●", `selo B=${await badge(idB)} A=${await badge(idA)}`);
    await pointPopupAt(idB);
    await waitPopup("vinculada");
    await shot("05-duas-a-que-toca");
    await endRecording();
    await stopPlaying(meetB);
    await closeTab(meetB);
  });

  heading("Preferência e origem");
  await step("Volta a uma aba só, sem gravação", async () => {
    // Se um passo acima parou no meio, estes começam do mesmo ponto assim mesmo.
    if ((await dump()).session.state === "recording") await endRecording();
    if (meetB && (await handles()).includes(meetB)) await closeTab(meetB);
  });
  await step("Preferência desligada", async () => {
    await pointPopupAt(idA);
    await click("#auto-link");
    note("A chave desliga pelo clique no popup", (await popup()).autoLink === false && (await ext("return (await browser.storage.local.get('timbro.autoLink'))['timbro.autoLink'];")) === false);
    await startRecording();
    const stayed = await staysUnlinked();
    await pointPopupAt(idA);
    const view = await waitPopup("pronto");
    note("Preferência desligada: a gravação não vincula, e o popup pede o clique", stayed && view.button === "Vincular esta aba" && view.autoLink === false, JSON.stringify(view));
    await shot("06-preferencia-desligada");
    await click("#auto-link");
    await untilApp("vínculo ao religar", isLinked);
    await switchTo(popupHandle);
    await waitPopup("vinculada");
    note("Religar a chave durante a gravação vincula na hora", true);
    await endRecording();
  });
  await step("Só microfone", async () => {
    await session("start-mic-only", "recording");
    const stayed = await staysUnlinked();
    await switchTo(popupHandle);
    const view = await waitPopup("pronto");
    note("Gravação sem o Firefox como origem (só microfone): não vincula sozinho", stayed, JSON.stringify(view));
    await endRecording();
  });
} catch (error) {
  note("O roteiro parou", false, String(error.stack ?? error));
  console.error(makeLog.slice(-3000));
} finally {
  // Só o que este script abriu: o `make ext-run` e os descendentes dele (o Firefox de teste entre eles) e o app.
  m?.fechar();
  const spawned = firefox ? descendants(firefox.pid) : [];
  for (const target of [firefox ? -firefox.pid : null, firefoxPid, ...spawned]) {
    if (target === null) continue;
    try {
      process.kill(target, "SIGTERM");
    } catch {
      /* já saiu */
    }
  }
  app.kill("SIGTERM");
  await Promise.race([appExited, sleep(8000)]);
  await sleep(1500);
  for (const pid of [firefoxPid, ...spawned, app.pid]) {
    if (!pid) continue;
    try {
      process.kill(pid, 0);
      process.kill(pid, "SIGKILL");
    } catch {
      /* encerrou */
    }
  }
  for (const socket of sockets) socket.destroy();
  proxy.close();
  pages.close();
  pages.closeAllConnections();
  rmSync(work, { recursive: true, force: true });
}

const checks = results.filter((r) => !r.heading);
const failed = checks.filter((r) => !r.ok).length;
const report = [
  "# E2E do vínculo automático",
  "",
  `Gerado por \`node Extension/scripts/e2e/run-auto-link.mjs\`: ${checks.length - failed} de ${checks.length} verificações.`,
  "",
  "O Timbro de verdade (build Debug, `--fake-session`, socket próprio), o `timbro-bridge` instalado e a extensão aberta pelo `make ext-run`, sem janela, num perfil temporário. `meet.google.com` é atendido por uma página de teste local atrás de um proxy do script, que recusa todo o resto: nenhuma reunião, nenhum pedido ao Google. As abas tocam com o volume do Firefox de teste em zero.",
  "",
  ...results.map((r) => (r.heading ? `\n## ${r.heading}\n` : `- ${r.ok ? "OK" : "**FALHOU**"} · ${r.name}${r.detail ? ` · \`${r.detail.replace(/`/g, "'")}\`` : ""}`)),
  "",
].join("\n");
writeFileSync(join(evidence, "e2e.md"), report);
console.log(`\n${checks.length - failed} de ${checks.length}. Relatório em ${join(evidence, "e2e.md")}`);
console.log(`Pedidos recusados pelo proxy (nada saiu para a rede): ${[...refused].join(", ") || "nenhum"}`);
process.exit(failed === 0 ? 0 : 1);
