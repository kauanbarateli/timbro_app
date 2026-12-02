// E2E do ticket 11: o Timbro de verdade (build Debug, `--fake-session`), o `timbro-bridge` instalado por
// `make install-host` e, de um lado, um cliente de Native Messaging; do outro, a extensão real num Firefox de perfil novo.
//
// Pré-requisitos: `make install-host` (compila o app e registra o host), `pnpm --dir Extension build` e rede (a aba abre
// meet.google.com/abc-defg-hij, um código falso). O script só encerra o que abriu: o app, o Firefox e as pontes deste
// teste. Para não pisar num Timbro aberto, usa um socket só dele (TIMBRO_BRIDGE_SOCKET) e se recusa a rodar com outro
// Timbro aberto, porque as notificações de depuração chegam a todos.
//
//   node App/Scripts/e2e/run-ponte.mjs
//
// Salva o relatório e as imagens do popup em docs/evidencias/11/.
import { execFileSync, spawn } from "node:child_process";
import { existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, statSync, writeFileSync } from "node:fs";
import { homedir, tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

import { GECKO_ID, launchFirefox } from "../../../Extension/scripts/e2e/launch.mjs";
import { NativeClient } from "./native-client.mjs";

const root = join(dirname(fileURLToPath(import.meta.url)), "..", "..", "..");
const evidence = join(root, "docs", "evidencias", "11");
const appBinary = join(root, "build", "DerivedData", "Build", "Products", "Debug", "Timbro.app", "Contents", "MacOS", "Timbro");
const manifestPath = join(homedir(), "Library", "Application Support", "Mozilla", "NativeMessagingHosts", "com.kauanbarateli.timbro.json");
const MEET = "https://meet.google.com/abc-defg-hij";
const OTHER_MEET = "https://meet.google.com/xyz-wxyz-abc";

const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

// ── pré-requisitos ──────────────────────────────────────────────────────────────────────────────────────────────────
function fail(message, code = 2) {
  console.error(message);
  process.exit(code);
}
if (!existsSync(appBinary)) fail("Falta o app: rode `make build`.");
if (!existsSync(manifestPath)) fail("Falta o host: rode `make install-host`.");
const manifest = JSON.parse(readFileSync(manifestPath, "utf8"));
if (manifest.description !== "Ponte do Timbro" || !manifest.path.endsWith("/Timbro/bin/timbro-bridge")) {
  fail(`O manifesto instalado não é o do ticket 11 (${manifest.description}). Rode \`make install-host\`.`);
}
if (!existsSync(manifest.path)) fail(`O manifesto aponta para ${manifest.path}, que não existe.`);
if (!existsSync(join(root, "Extension", "dist", "manifest.json"))) fail("Falta a extensão compilada: rode `pnpm --dir Extension build`.");

const others = () => {
  try {
    return execFileSync("pgrep", ["-x", "Timbro"], { encoding: "utf8" }).trim().split("\n").filter(Boolean);
  } catch {
    return [];
  }
};
for (let waited = 0; others().length > 0; waited += 5) {
  if (waited >= 180) fail(`Já existe um Timbro aberto (pid ${others().join(", ")}). Feche-o: as notificações de depuração chegariam a ele.`, 3);
  if (waited === 0) console.log("Há um Timbro aberto (de outra sessão?). Esperando ele fechar, por até 3 min…");
  await sleep(5000);
}

mkdirSync(join(evidence, "e2e"), { recursive: true });
const work = mkdtempSync(join(tmpdir(), "timbro-e11-"));
const socketPath = join(work, "p.sock");
if (Buffer.byteLength(socketPath) > 100) fail(`Caminho de socket longo demais para o macOS: ${socketPath}`);
const childEnv = { ...process.env, TIMBRO_BRIDGE_SOCKET: socketPath };

// ── resultados ──────────────────────────────────────────────────────────────────────────────────────────────────────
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

// ── o app ───────────────────────────────────────────────────────────────────────────────────────────────────────────
const developerDir = process.env.DEVELOPER_DIR ?? "/Applications/Xcode.app/Contents/Developer";
const debugTool = join(work, "timbro-debug");
execFileSync("swiftc", [join(root, "docs", "evidencias", "01", "timbro-debug.swift"), "-o", debugTool], { env: { ...process.env, DEVELOPER_DIR: developerDir }, stdio: "ignore" });

const app = { child: null, pid: null, usedPids: [] };
async function startApp() {
  const child = spawn(appBinary, ["--fake-session"], { env: childEnv, stdio: "ignore" });
  app.child = child;
  app.pid = child.pid;
  app.usedPids.push(child.pid);
  app.exited = new Promise((resolve) => child.once("exit", resolve));
  await until("socket da ponte", () => existsSync(socketPath), 15_000);
  await until("app responde ao dump-state", async () => Boolean(await dump().catch(() => null)), 15_000);
}
async function stopApp(signal) {
  app.child.kill(signal);
  await Promise.race([app.exited, sleep(8000)]);
  try {
    process.kill(app.pid, 0);
    process.kill(app.pid, "SIGKILL"); // não saiu: só este pid, que foi o que abrimos
  } catch {
    /* saiu */
  }
}
const command = (...args) => execFileSync(debugTool, args, { stdio: "ignore" });

let dumpCounter = 0;
async function dump() {
  const file = join(work, `estado-${++dumpCounter}.json`);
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
/** Espera o estado do app que `predicate` aceita e o devolve. */
const untilApp = (description, predicate, ms = 15_000) => until(description, async () => {
  const state = await dump();
  return predicate(state) ? state : false;
}, ms);
const isLinked = (state) => /^linked/.test(state.bridge.presence);
const isUnlinked = (state) => state.bridge.presence === "none";

const uuid = () => crypto.randomUUID();
const hello = { v: 1, type: "hello", browser: "firefox", extensionVersion: "0.1.0" };

async function sessionTo(kind, ...args) {
  command("session", ...args);
  return untilApp(`sessão ${kind}`, (s) => s.session.state === kind, 20_000);
}

// ════════════════════════════════════════════════════════════════════════════════════════════════════════════════════
// Parte A · cliente de Native Messaging contra o app e o timbro-bridge de verdade
// ════════════════════════════════════════════════════════════════════════════════════════════════════════════════════
async function partA() {
  heading("A · Cliente de Native Messaging, app e ponte instalada");
  const bridge = () => new NativeClient(manifest.path, childEnv);

  await startApp();
  const mode = statSync(socketPath).mode & 0o777;
  note("O socket da ponte existe com permissão 0600", mode === 0o600, `modo ${mode.toString(8)}`);

  const client = bridge();
  client.send(hello);
  const idle = await client.take("status idle", (m) => m.type === "status");
  note("hello com o app aberto e sem gravação → status idle, sem sessão e sem vínculo", idle.app === "idle" && idle.sessionId === null && idle.linkId === null, JSON.stringify(idle));

  const linkA = uuid();
  const request = (linkId, tabId = 7) => ({ v: 1, type: "link.request", linkId, tabId, meetingCode: "abc-defg-hij", observedAt: Date.now() });
  client.send(request(linkA));
  const reject = await client.take("link.reject", (m) => m.type === "link.reject");
  note("link.request sem gravação → link.reject no_session", reject.reason === "no_session" && reject.linkId === linkA, JSON.stringify(reject));

  await sessionTo("recording", "start");
  const recording = await client.take("status recording", (m) => m.type === "status" && m.app === "recording");
  note("Iniciar a gravação no app → status recording com o id da sessão, sem pedir nada", typeof recording.sessionId === "string" && recording.linkId === null, JSON.stringify(recording));
  const sessionId = recording.sessionId;

  client.send(request(linkA));
  const ack = await client.take("link.ack", (m) => m.type === "link.ack");
  note("link.request na gravação → link.ack com a sessão, collect e captionText ligados", ack.linkId === linkA && ack.sessionId === sessionId && ack.collect === true && ack.captionText === true, JSON.stringify(ack));
  let state = await untilApp("vínculo no painel", isLinked);
  note("O painel passa a dizer \"Meet vinculado · Firefox\"", state.bridge.panelLine === "Meet vinculado · Firefox", `${state.bridge.presence} → ${state.bridge.panelLine}`);

  const signal = (seq, extra) => ({ v: 1, type: "signal", linkId: linkA, sessionId, seq, observedAt: Date.now(), ...extra });
  client.send(signal(1, { kind: "speaking", name: "Ana Teste", state: "start" }));
  client.send(signal(2, { kind: "caption", name: "Ana Teste", text: "Texto de teste da legenda." }));
  client.send(signal(3, { kind: "participants", names: ["Ana Teste", "Bruno Teste", "Bruno Teste"] }));
  client.send(signal(4, { kind: "speaking", name: "Ana Teste", state: "end" }));
  state = await untilApp("4 sinais aceitos", (s) => s.bridge.signals === 4);
  note("Sinais speaking, caption e participants em ordem entram na sessão", state.bridge.signals === 4, `${state.bridge.signals} sinais`);
  client.send(signal(4, { kind: "speaking", name: "Ana Teste", state: "start" }));
  client.send(signal(2, { kind: "speaking", name: "Ana Teste", state: "start" }));
  client.send({ ...signal(9, { kind: "speaking", name: "Ana Teste", state: "start" }), linkId: uuid() });
  await sleep(500);
  state = await dump();
  note("seq repetido ou menor e linkId de outro vínculo são descartados", state.bridge.signals === 4, `${state.bridge.signals} sinais`);

  command("session", "pause");
  const off = await client.take("collect=false", (m) => m.type === "collect");
  note("Pausar → collect enabled=false para o vínculo", off.enabled === false && off.linkId === linkA, JSON.stringify(off));
  const pausedStatus = await client.take("status paused", (m) => m.type === "status" && m.app === "paused");
  note("Pausar → status paused", pausedStatus.linkId === linkA, JSON.stringify(pausedStatus));
  client.send(signal(5, { kind: "speaking", name: "Ana Teste", state: "start" }));
  await sleep(500);
  state = await dump();
  note("Sinal enviado durante a pausa é descartado", state.bridge.signals === 4, `${state.bridge.signals} sinais`);
  command("session", "resume");
  const on = await client.take("collect=true", (m) => m.type === "collect");
  note("Retomar → collect enabled=true", on.enabled === true && on.linkId === linkA, JSON.stringify(on));
  await client.take("status recording", (m) => m.type === "status" && m.app === "recording");
  client.send(signal(6, { kind: "speaking", name: "Bruno Teste", state: "start" }));
  state = await untilApp("sinal depois da retomada", (s) => s.bridge.signals === 5);
  note("Depois de retomar, os sinais voltam a entrar", state.bridge.signals === 5, `${state.bridge.signals} sinais`);

  // um segundo cliente na mesma sessão: o vínculo troca de dono e o primeiro é avisado
  const second = bridge();
  second.send(hello);
  await second.take("status do segundo", (m) => m.type === "status");
  const linkB = uuid();
  second.send(request(linkB, 9));
  await second.take("ack do segundo", (m) => m.type === "link.ack" && m.linkId === linkB);
  const revoked = await client.take("link.revoked relinked_elsewhere", (m) => m.type === "link.revoked");
  note("Outra aba vincula → o vínculo antigo recebe link.revoked relinked_elsewhere", revoked.linkId === linkA && revoked.reason === "relinked_elsewhere", JSON.stringify(revoked));
  note("O segundo cliente fecha: o painel perde a extensão (o vínculo espera pelo mesmo linkId)", (await second.close()).code === 0);
  await untilApp("sem extensão depois da conexão cair", isUnlinked);
  const third = bridge();
  third.send(hello);
  await third.take("status do terceiro", (m) => m.type === "status");
  third.send(request(linkB, 9));
  const readopted = await third.take("ack da retomada", (m) => m.type === "link.ack" && m.linkId === linkB);
  note("A extensão volta com o MESMO linkId → o app aceita e o painel volta a \"Meet vinculado\"", readopted.sessionId === sessionId && isLinked(await untilApp("vínculo de volta", isLinked)));
  third.send({ v: 1, type: "link.close", linkId: linkB, reason: "tab_closed" });
  state = await untilApp("link.close", isUnlinked);
  note("link.close tab_closed → o painel volta a \"Sem extensão\"", state.bridge.panelLine === "Sem extensão", state.bridge.panelLine);

  third.send(request(linkB, 9));
  await third.take("novo ack", (m) => m.type === "link.ack");
  await untilApp("vínculo de novo", isLinked);
  command("session", "stop");
  const revokedAtEnd = await third.take("link.revoked session_ended", (m) => m.type === "link.revoked");
  note("Encerrar a gravação → link.revoked session_ended", revokedAtEnd.linkId === linkB && revokedAtEnd.reason === "session_ended", JSON.stringify(revokedAtEnd));
  const processing = await third.take("status processing", (m) => m.type === "status" && m.app === "processing");
  note("Encerrar a gravação → status processing sem vínculo", processing.linkId === null, JSON.stringify(processing));
  state = await untilApp("vínculo apagado", isUnlinked);
  note("Depois de encerrar o painel não mostra vínculo", state.bridge.panelLine === "Sem extensão");
  await untilApp("sessão salva", (s) => s.session.state === "saved", 30_000);
  const idleAgain = await third.take("status idle", (m) => m.type === "status" && m.app === "idle", 8000);
  note("Salvo e fechado → status idle", idleAgain.sessionId === null, JSON.stringify(idleAgain));
  command("session", "dismiss");
  await untilApp("sessão pronta", (s) => s.session.state === "ready");

  // a ponte: quadro grande demais, quadro sem forma de objeto
  third.drain();
  third.sendBody(Buffer.from("[1,2,3]"));
  const bad = await third.take("bad_frame", (m) => m.type === "bridge.error");
  note("Quadro que não é objeto JSON → bridge.error bad_frame, e a ponte continua", bad.code === "bad_frame");
  third.send({ v: 1, type: "ping" });
  note("…e responde ao ping seguinte", Boolean(await third.take("pong", (m) => m.type === "pong")));
  third.sendBody(Buffer.alloc(70_000, 0x20));
  const big = await third.take("frame_too_large", (m) => m.type === "bridge.error", 8000);
  const exit = await third.close();
  note("Quadro de 70 KB → bridge.error frame_too_large e a ponte encerra", big.code === "frame_too_large" && exit.code !== 0, `saída ${JSON.stringify(exit)}`);

  // o app cai de repente: a ponte responde app_closed; o socket velho é substituído quando o app volta
  const watcher = bridge();
  watcher.send(hello);
  await watcher.take("status do observador", (m) => m.type === "status");
  await stopApp("SIGKILL");
  note("O socket ficou no disco depois do app cair (para provar a substituição)", existsSync(socketPath));
  watcher.send({ v: 1, type: "ping" });
  const closed = await watcher.take("app_closed", (m) => m.type === "bridge.error", 8000);
  note("Com o app fechado, a ponte responde bridge.error app_closed", closed.code === "app_closed", JSON.stringify(closed));
  await startApp();
  watcher.send(hello);
  const back = await watcher.take("status depois de reabrir", (m) => m.type === "status", 8000);
  note("O app reabre sobre o socket velho e a mesma ponte volta a falar com ele", back.app === "idle", JSON.stringify(back));
  note("O socket novo mantém a permissão 0600", (statSync(socketPath).mode & 0o777) === 0o600);
  await watcher.close();
}

// ════════════════════════════════════════════════════════════════════════════════════════════════════════════════════
// Parte B · a extensão real, no Firefox, contra o app e a ponte instalada
// ════════════════════════════════════════════════════════════════════════════════════════════════════════════════════
async function partB() {
  heading("B · Extensão real no Firefox, app e ponte instalada");
  const firefox = await launchFirefox({ env: { TIMBRO_BRIDGE_SOCKET: socketPath }, startUrl: "about:blank" });
  const m = firefox.marionette;
  const ref = (r) => Object.values(r.value ?? r)[0];
  const unwrap = (r) => r?.value ?? r;
  const script = (code, args = []) => m.executar(code, args);
  const asyncScript = async (code) => unwrap(await m.enviar("WebDriver:ExecuteAsyncScript", { script: code, args: [], sandbox: "default", newSandbox: true }));
  const tabs = { meet: null, popup: null };
  const switchTo = (handle) => m.enviar("WebDriver:SwitchToWindow", { handle });
  const currentURL = async () => String(unwrap(await m.enviar("WebDriver:GetCurrentURL")));

  async function waitLoaded() {
    for (let i = 0; i < 60; i++) {
      if ((await script("return document.readyState")) === "complete") return;
      await sleep(500);
    }
  }
  async function openExtensionPage(path) {
    await m.enviar("Marionette:SetContext", { value: "chrome" });
    const url = await script(
      `const url = WebExtensionPolicy.getByID(arguments[0]).getURL(arguments[1]);
       const tab = gBrowser.addTab(url, { triggeringPrincipal: Services.scriptSecurityManager.getSystemPrincipal() });
       gBrowser.selectedTab = tab;
       return url;`,
      [GECKO_ID, path],
    );
    await m.enviar("Marionette:SetContext", { value: "content" });
    await sleep(800);
    for (const handle of await m.enviar("WebDriver:GetWindowHandles")) {
      await switchTo(handle);
      if ((await currentURL()) === url) return handle;
    }
    throw new Error(`aba ${url} não apareceu`);
  }
  const browserTabs = async () => JSON.parse(await asyncScript(`const done = arguments[arguments.length - 1];
    window.wrappedJSObject.browser.tabs.query({}).then((t) => done(JSON.stringify(t.map((x) => ({ id: x.id, url: x.url }))))).catch((e) => done('ERR ' + e));`));
  const tabIdOf = async (prefix) => (await browserTabs()).find((t) => (t.url ?? "").startsWith(prefix))?.id;
  const ext = (code) => asyncScript(`const done = arguments[arguments.length - 1]; const browser = window.wrappedJSObject.browser; (async () => { ${code} })().then((v) => done(JSON.stringify(v ?? null))).catch((e) => done(JSON.stringify('ERR ' + e)));`).then((v) => JSON.parse(v));

  const popupState = () => script("return document.getElementById('panel').dataset.state");
  const popupTitle = () => script("return document.getElementById('title').textContent");
  const popupDetail = () => script("const d = document.getElementById('detail'); return d.hidden ? null : d.textContent");
  async function waitState(wanted, ms = 15_000) {
    const states = Array.isArray(wanted) ? wanted : [wanted];
    let last = "";
    try {
      return await until(`estado ${states.join(" ou ")}`, async () => ((last = await popupState()), states.includes(last) ? last : false), ms);
    } catch (error) {
      throw new Error(`${error.message} (estado final: ${last} · ${await popupTitle()})`);
    }
  }
  async function clickPrimary() {
    const element = ref(await m.enviar("WebDriver:FindElement", { using: "css selector", value: "#primary" }));
    await m.enviar("WebDriver:ElementClick", { id: element });
  }
  async function shot(name) {
    const element = ref(await m.enviar("WebDriver:FindElement", { using: "css selector", value: "#panel" }));
    const png = unwrap(await m.enviar("WebDriver:TakeScreenshot", { id: element, full: false, hash: false, scroll: true }));
    writeFileSync(join(evidence, "e2e", `${name}.png`), Buffer.from(png, "base64"));
  }
  let popupBaseURL = null;
  const popupBase = async () => (popupBaseURL ??= (await currentURL()).split("?")[0]);
  async function pointPopupAt(tabId) {
    await switchTo(tabs.popup);
    await script("window.location.href = arguments[0]", [`${await popupBase()}?tab=${tabId}`]);
    await sleep(500);
    await until("popup desenhado", async () => (await script("return document.getElementById('title') !== null && document.getElementById('title').textContent.length > 0")) === true);
  }
  async function navigateMeet(url) {
    await switchTo(tabs.meet);
    await m.enviar("WebDriver:Navigate", { url });
    await waitLoaded();
    await switchTo(tabs.popup);
  }
  async function relink() {
    await switchTo(tabs.popup);
    await waitState("pronto");
    await clickPrimary();
    await waitState("vinculada");
  }
  const step = async (name, fn) => {
    try {
      await fn();
    } catch (error) {
      note(name, false, String(error.message ?? error));
      if (tabs.popup) await switchTo(tabs.popup).catch(() => undefined);
    }
  };
  const bridgePids = () =>
    execFileSync("ps", ["-axo", "pid=,ppid=,command="], { encoding: "utf8" })
      .split("\n")
      .map((line) => line.trim().match(/^(\d+)\s+(\d+)\s+(.*)$/))
      .filter((match) => match && Number(match[2]) === firefox.firefoxPid && match[3].includes("/Timbro/bin/timbro-bridge"))
      .map((match) => Number(match[1]));

  try {
    await m.enviar("Marionette:SetContext", { value: "chrome" });
    const policy = await script("const p = WebExtensionPolicy.getByID(arguments[0]); return p ? { version: p.extension.version, name: p.name } : null", [GECKO_ID]);
    await m.enviar("Marionette:SetContext", { value: "content" });
    note("A extensão temporária carregou com o id timbro@kauanbarateli", policy?.name === "Timbro", JSON.stringify(policy));

    // 1. a extensão conecta com o app aberto e sem gravação
    await step("Hello sem gravação", async () => {
      [tabs.meet] = await m.enviar("WebDriver:GetWindowHandles");
      await m.enviar("WebDriver:Navigate", { url: MEET });
      await waitLoaded();
      tabs.popup = await openExtensionPage("popup.html");
      await pointPopupAt(await until("aba do Meet", () => tabIdOf("https://meet.google.com/")));
      const state = await waitState("sem-gravacao");
      note("Com o app aberto e ocioso, o hello da extensão volta como status idle: \"Inicie a gravação no Timbro para vincular.\"", state === "sem-gravacao", await popupTitle());
      const pids = bridgePids();
      note("O Firefox abriu o timbro-bridge instalado (Application Support), um só processo", pids.length === 1, `pid ${pids.join(",")}`);
      const app = await dump();
      note("O painel segue sem vínculo", isUnlinked(app) && app.bridge.panelLine === "Sem extensão", app.bridge.panelLine);
      await shot("sem-gravacao");
    });

    // 2. iniciar a gravação no app leva o popup a Pronto sozinho
    await step("Gravação inicia", async () => {
      await sessionTo("recording", "start");
      const state = await waitState("pronto");
      note("Iniciar a gravação no app → o popup vira \"Pronto para vincular.\" sem recarregar nada", state === "pronto", await popupTitle());
      await shot("pronto");
    });

    // 3. vincular
    await step("Vincular", async () => {
      await clickPrimary();
      await waitState("vinculada");
      const app = await untilApp("vínculo no app", isLinked);
      note("Vincular esta aba → link.ack → \"Vinculada\" no popup e \"Meet vinculado · Firefox\" no painel", app.bridge.panelLine === "Meet vinculado · Firefox", `${await popupTitle()} · ${await popupDetail()} · ${app.bridge.panelLine}`);
      await shot("vinculada");
    });

    // 4. recarregar
    await step("Recarregar", async () => {
      await switchTo(tabs.meet);
      await m.enviar("WebDriver:Refresh");
      await waitLoaded();
      await sleep(1500);
      await switchTo(tabs.popup);
      const app = await dump();
      note("Recarregar a aba mantém o vínculo, no popup e no app", (await popupState()) === "vinculada" && isLinked(app), `${await popupState()} · ${app.bridge.presence}`);
    });

    // 5. pausar e retomar (o gancho de depuração chama Link.pause/resume até a pausa existir, ticket 07)
    await step("Pausa", async () => {
      await navigateMeet(MEET); // zera os ~55 s que o Meet sem login leva para redirecionar
      command("session", "pause");
      const paused = await waitState("pausado", 8000);
      note("Pausar → collect=false chega à extensão: \"Gravação pausada. Sinais suspensos.\"", paused === "pausado" && (await popupTitle()) === "Gravação pausada. Sinais suspensos.", await popupTitle());
      await shot("pausado");
      command("session", "resume");
      note("Retomar → collect=true: volta a \"Vinculada\"", (await waitState("vinculada", 8000)) === "vinculada");
      note("O vínculo no app atravessou a pausa", isLinked(await dump()));
    });

    // 6. a ponte cai (o Firefox a reabre) e a extensão retoma com o mesmo linkId
    await step("Queda da ponte", async () => {
      await navigateMeet(MEET);
      const [pid] = bridgePids();
      process.kill(pid, "SIGKILL"); // o timbro-bridge que o Firefox abriu: filho do nosso Firefox
      const seen = [];
      const deadline = Date.now() + 20_000;
      while (Date.now() < deadline) {
        const s = await popupState();
        if (seen.at(-1) !== s) seen.push(s);
        if (s === "vinculada" && seen.length > 1) break;
        await sleep(100);
      }
      note("A ponte cai e o popup volta sozinho para \"Vinculada\"", seen.at(-1) === "vinculada" && seen.length > 1, `sequência: ${seen.join(" → ")}`);
      const app = await untilApp("vínculo retomado", isLinked);
      const [next] = bridgePids();
      note("O app readotou o vínculo (mesmo linkId) por uma ponte nova", isLinked(app) && next !== undefined && next !== pid, `pid ${pid} → ${next}`);
    });

    // 7. desvincular, navegar, outra aba
    await step("Desvincular", async () => {
      await navigateMeet(MEET);
      await clickPrimary();
      await waitState("pronto");
      note("Desvincular no popup → o painel volta a \"Sem extensão\"", (await untilApp("sem vínculo", isUnlinked)).bridge.panelLine === "Sem extensão");
    });
    await step("Navegar", async () => {
      await navigateMeet(MEET);
      await relink();
      await navigateMeet("https://meet.google.com/landing");
      note("Navegar para fora da reunião → link.close navigated: o painel volta a \"Sem extensão\"", isUnlinked(await untilApp("vínculo encerrado", isUnlinked)));
      await navigateMeet(MEET);
    });
    await step("Outra aba", async () => {
      await relink();
      await m.enviar("WebDriver:NewWindow", { type: "tab", focus: true });
      const second = (await m.enviar("WebDriver:GetWindowHandles")).at(-1);
      await switchTo(second);
      await m.enviar("WebDriver:Navigate", { url: OTHER_MEET });
      await waitLoaded();
      await switchTo(tabs.popup);
      const otherId = await until("segunda aba do Meet", async () => (await browserTabs()).find((t) => t.url === OTHER_MEET)?.id);
      await pointPopupAt(otherId);
      note("Com outra aba vinculada, esta mostra \"Vinculada em outra aba\"", (await waitState("vinculada-em-outra-aba")) === "vinculada-em-outra-aba");
      await clickPrimary();
      await waitState("vinculada");
      note("Vincular na segunda aba move o vínculo no app, sem ficar sem extensão", isLinked(await untilApp("vínculo movido", isLinked)));
      await switchTo(second);
      await m.enviar("WebDriver:CloseWindow");
      await switchTo(tabs.popup);
      note("Fechar a aba vinculada → link.close tab_closed: o painel volta a \"Sem extensão\"", isUnlinked(await untilApp("vínculo encerrado", isUnlinked)));
      await pointPopupAt(await until("primeira aba", () => tabIdOf("https://meet.google.com/abc")));
    });

    // 8. encerrar a gravação com o vínculo ativo
    await step("Encerrar a gravação", async () => {
      await navigateMeet(MEET);
      await relink();
      command("session", "stop");
      const state = await waitState(["sem-gravacao", "pronto"], 10_000);
      const app = await untilApp("vínculo apagado", isUnlinked);
      note("Encerrar a gravação → link.revoked session_ended: o popup perde o vínculo e o painel volta a \"Sem extensão\"", state === "sem-gravacao" && app.bridge.panelLine === "Sem extensão", `${state} · ${app.bridge.panelLine}`);
      await untilApp("sessão salva", (s) => s.session.state === "saved", 30_000);
      command("session", "dismiss");
      await untilApp("sessão pronta", (s) => s.session.state === "ready");
    });

    // 9. o app fecha de vez, reabre e a extensão volta sem clique
    await step("App fechado e reaberto", async () => {
      await navigateMeet(MEET);
      await sessionTo("recording", "start");
      await relink();
      await stopApp("SIGTERM"); // o app sai; a limpeza do socket ao sair normalmente é coberta pelos testes do BridgeServer
      await ext("return await browser.runtime.sendMessage({ type: 'popup.reconnect' });");
      const closed = await waitState("app-fechado", 15_000);
      note("Com o app fechado, o popup mostra \"Abra o Timbro.\" e nenhum botão", closed === "app-fechado" && (await script("return document.getElementById('primary').hidden")) === true, await popupTitle());
      await shot("app-fechado");
      await startApp();
      const recovered = await waitState("sem-gravacao", 20_000);
      note("O app reabre e a extensão volta sozinha (o hello se repete a cada 5 s): \"Inicie a gravação…\"", recovered === "sem-gravacao", await popupTitle());
      await sessionTo("recording", "start");
      await navigateMeet(MEET);
      await relink();
      note("Nova gravação, novo vínculo no app reaberto", isLinked(await untilApp("vínculo no app novo", isLinked)));
      command("session", "stop");
      await untilApp("sessão salva", (s) => s.session.state === "saved", 30_000);
      command("session", "dismiss");
    });
  } catch (error) {
    note("Parte B interrompida", false, String(error.stack ?? error));
  } finally {
    await firefox.stop();
  }
}

try {
  await partA();
} catch (error) {
  note("Parte A interrompida", false, String(error.stack ?? error));
}
try {
  await partB();
} catch (error) {
  note("Parte B interrompida", false, String(error.stack ?? error));
}

// ── encerramento: só o que o teste abriu ─────────────────────────────────────────────────────────────────────────────
try {
  if (app.child && app.child.exitCode === null) await stopApp("SIGTERM");
} catch {
  /* já saiu */
}
for (const pid of app.usedPids) rmSync(join(process.env.TMPDIR ?? "/tmp", `TimbroDebug-${pid}`), { recursive: true, force: true });

const checks = results.filter((r) => !r.heading);
const failed = checks.filter((r) => !r.ok);
const lines = [
  "# E2E da ponte e do vínculo (ticket 11)",
  "",
  `Execução: ${new Date().toISOString()} · macOS ${execFileSync("sw_vers", ["-productVersion"], { encoding: "utf8" }).trim()} · Firefox ${execFileSync(process.env.TIMBRO_FIREFOX_BIN ?? "/Applications/Firefox.app/Contents/MacOS/firefox", ["--version"], { encoding: "utf8" }).trim()}`,
  "",
  "O app é o build Debug com `--fake-session` (microfone, transcrição e pastas falsos); a ponte é o `timbro-bridge` que o `make install-host` copiou; o socket é um caminho temporário, só deste teste (`TIMBRO_BRIDGE_SOCKET`). Nomes e legendas são sintéticos, e o código da reunião é falso.",
  "",
  `**${checks.length - failed.length} de ${checks.length} verificações passaram.**`,
  "",
];
for (const entry of results) {
  if (entry.heading) lines.push("", `## ${entry.heading}`, "", "| | Verificação | Detalhe |", "|---|---|---|");
  else lines.push(`| ${entry.ok ? "✓" : "✗"} | ${entry.name.replaceAll("|", "\\|")} | ${entry.detail.replaceAll("|", "\\|").replaceAll("\n", " ")} |`);
}
lines.push("");
writeFileSync(join(evidence, "e2e.md"), lines.join("\n"));
rmSync(work, { recursive: true, force: true });
console.log(`\n${checks.length - failed.length} de ${checks.length} verificações passaram · relatório em docs/evidencias/11/e2e.md`);
process.exit(failed.length === 0 ? 0 : 1);
