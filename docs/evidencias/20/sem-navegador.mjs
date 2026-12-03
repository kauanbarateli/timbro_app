// Verificação do ticket 20 sem navegador: o `background.js` que vai no pacote do Chrome, rodando
// num `node:vm` como um service worker, com `connectNative` abrindo o `timbro-bridge` de verdade,
// que fala com o Timbro de verdade (cópia isolada, `--fake-session`, socket próprio). O que é de
// mentira é só a API `chrome` e as abas; vínculo, queda da ponte, sono do service worker e retomada
// passam pelo app. Não substitui o roteiro nos navegadores de verdade (verificar-navegador.mjs).
//
//   make build
//   node docs/evidencias/20/sem-navegador.mjs        # escreve sem-navegador.md
//
// A cópia mostra o ícone flutuante na tela por alguns segundos. Não toca som.
import { spawn } from "node:child_process";
import { readFileSync, rmSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { createContext, runInContext } from "node:vm";

import { buildExtension, CHROME_ID, deletePreferences, frame, here, HOST, isolate, MEET_URL, readFrames, report, requireBuild, sleep, startApp, until, workFolder } from "./comum.mjs";

const BRANDS = {
  chrome: ["Not)A;Brand", "Chromium", "Google Chrome"],
  chromium: ["Not)A;Brand", "Chromium"],
};

/** O Chrome ou o Chromium de mentira em volta do service worker. Cada vida dele é um contexto novo. */
function fakeBrowser(flavor, { extensionDir, bridge, socket }) {
  const manifest = JSON.parse(readFileSync(join(extensionDir, "manifest.json"), "utf8"));
  const stores = { session: {}, local: {} };
  const tabs = new Map();
  const ports = [];
  const sent = []; // extensão → ponte
  const received = []; // ponte → extensão
  const toContent = [];
  const errors = [];
  let life = null;
  let lastError;

  const clone = (value) => (value === undefined ? value : JSON.parse(JSON.stringify(value)));
  const event = () => {
    const listeners = [];
    return { listeners, addListener: (listener) => void listeners.push(listener) };
  };
  const area = (store) => ({
    get: async (key) => (key in store ? { [key]: clone(store[key]) } : {}),
    set: async (values) => void Object.assign(store, clone(values)),
  });

  function connectNative(owner, name) {
    if (name !== HOST) throw new Error(`host inesperado: ${name}`);
    // O Chrome chama o host com a origem da extensão como argumento.
    const child = spawn(bridge, [`chrome-extension://${CHROME_ID}/`], { env: { ...process.env, TIMBRO_BRIDGE_SOCKET: socket }, stdio: ["pipe", "pipe", "ignore"] });
    const port = { child, open: true, onMessage: event(), onDisconnect: event() };
    port.postMessage = (message) => {
      if (!port.open) throw new Error("Attempting to use a disconnected port object");
      sent.push(clone(message));
      child.stdin.write(frame(message));
    };
    port.disconnect = () => {
      port.open = false;
      child.stdin.end();
    };
    child.stdin.on("error", () => undefined);
    readFrames(child.stdout, (message) => {
      received.push(message);
      if (port.open && life === owner) for (const listener of port.onMessage.listeners) listener(clone(message));
    });
    child.on("exit", () => {
      if (!port.open || life !== owner) return;
      port.open = false;
      lastError = { message: "Native host has exited." };
      for (const listener of port.onDisconnect.listeners) listener(port);
      lastError = undefined;
    });
    owner.ports.push(port);
    ports.push(port);
    return port;
  }

  function start() {
    const own = { onMessage: event(), onStartup: event(), onRemoved: event(), onUpdated: event(), timers: new Set(), ports: [] };
    life = own;
    const chrome = {
      runtime: {
        id: CHROME_ID,
        getURL: (path) => `chrome-extension://${CHROME_ID}/${path}`,
        getManifest: () => clone(manifest),
        get lastError() {
          return lastError;
        },
        onMessage: own.onMessage,
        onStartup: own.onStartup,
        sendMessage: async () => {
          throw new Error("Could not establish connection. Receiving end does not exist.");
        },
        connectNative: (name) => connectNative(own, name),
      },
      storage: { session: area(stores.session), local: area(stores.local) },
      permissions: { contains: async () => true },
      tabs: {
        get: async (id) => {
          if (!tabs.has(id)) throw new Error(`No tab with id: ${id}.`);
          return { ...tabs.get(id) };
        },
        query: async () => [...tabs.values()].map((tab) => ({ ...tab })),
        sendMessage: async (tabId, message) => void toContent.push({ tabId, message: clone(message) }),
        onRemoved: own.onRemoved,
        onUpdated: own.onUpdated,
      },
      action: { setBadgeBackgroundColor: async () => undefined, setBadgeTextColor: async () => undefined, setBadgeText: async () => undefined },
    };
    const context = createContext({
      chrome,
      navigator: { userAgentData: { brands: BRANDS[flavor].map((brand) => ({ brand })) } },
      crypto,
      URL,
      console: { debug: () => undefined, info: () => undefined, warn: () => undefined, error: (...args) => void errors.push(args.map(String).join(" ")) },
      setTimeout: (callback, ms) => {
        const id = setTimeout(() => {
          own.timers.delete(id);
          callback();
        }, ms);
        own.timers.add(id);
        return id;
      },
      clearTimeout: (id) => {
        own.timers.delete(id);
        clearTimeout(id);
      },
    });
    runInContext(readFileSync(join(extensionDir, "background.js"), "utf8"), context, { filename: "background.js" });
  }

  /** O navegador adormece o service worker: as portas fecham (a ponte sai) e os timers somem. */
  function terminate() {
    if (!life) return;
    for (const port of life.ports) {
      port.open = false;
      port.child.kill();
    }
    for (const id of life.timers) clearTimeout(id);
    life = null;
  }

  /** Acorda o service worker se preciso e entrega a mensagem, como um popup ou um script de conteúdo. */
  function send(message, sender = {}) {
    if (!life) start();
    const listeners = life.onMessage.listeners;
    return new Promise((resolve) => {
      let waiting = false;
      for (const listener of listeners) {
        if (listener(clone(message), sender, (reply) => resolve(clone(reply))) === true) waiting = true;
      }
      if (!waiting) resolve(undefined);
    });
  }

  return {
    sent,
    received,
    toContent,
    errors,
    ports,
    start,
    terminate,
    send,
    openTab: (id, url) => void tabs.set(id, { id, url, title: "Reunião de teste" }),
    fromContent: (tabId, message) => send(message, { tab: { id: tabId } }),
    reload(tabId) {
      if (!life) start();
      for (const listener of life.onUpdated.listeners) listener(tabId, { status: "loading" }, { ...tabs.get(tabId) });
    },
    popupState: (tabId) => send({ type: "popup.state", tabId }),
    last: (list, type) => [...list].reverse().find((m) => m.type === type),
  };
}

requireBuild();
const work = workFolder();
const socket = join(work, "p.sock");
const log = report();
let app;
const browsers = [];

try {
  const extensionDir = buildExtension(work);
  const copy = isolate(work);
  app = startApp({ work, ...copy, socket, extraEnv: { TIMBRO_CLICK_THROUGH: "1" } });
  await app.ready();

  for (const [flavor, label, bundleID] of [
    ["chrome", "Chrome", "com.google.Chrome"],
    ["chromium", "Chromium", "org.chromium.Chromium"],
  ]) {
    log.heading(`Pacote do ${label}`);
    const browser = fakeBrowser(flavor, { extensionDir, bridge: copy.bridge, socket });
    browsers.push(browser);
    const requests = () => browser.sent.filter((m) => m.type === "link.request");
    const acks = (linkId) => browser.received.filter((m) => m.type === "link.ack" && m.linkId === linkId).length;
    const speaking = (name) => ({ type: "content.signal", draft: { kind: "speaking", name, state: "start", observedAt: Date.now() } });
    const appSignals = async () => (await app.dump()).bridge.signals;
    const extensionLine = async () => (await app.dump()).settings.integrations.extension;
    browser.openTab(7, MEET_URL);

    browser.start();
    await until("o status do app", () => browser.last(browser.received, "status"));
    log.note("O hello diz qual é o navegador, e o app responde pela ponte de verdade", browser.sent[0]?.browser === flavor && browser.last(browser.received, "status").app === "idle", `hello.browser=${browser.sent[0]?.browser}`);
    await app.waitState("a extensão conectada", (s) => s.settings.integrations.extension === `Conectada · ${label}`);
    log.note(`Configurações › Integrações mostra "Conectada · ${label}"`, true);

    app.session("choose-firefox");
    app.session("start");
    await until("a gravação do Firefox", () => browser.last(browser.received, "status")?.sourceBrowser === "firefox");
    await sleep(1_500);
    log.note("Gravando o áudio do Firefox, a extensão não vincula sozinha", requests().length === 0, `${requests().length} pedidos`);
    await app.finishRecording();

    app.session(`choose-app:${bundleID}`);
    app.session("start");
    const first = await until("o pedido de vínculo", () => requests()[0]);
    await until("o link.ack", () => acks(first.linkId) === 1);
    const linkId = first.linkId;
    const linked = await app.waitState("o vínculo no painel", (s) => s.bridge.panelLine === `Meet vinculado · ${label}` && s);
    log.note(`Gravando o áudio do ${label}, a aba vincula sozinha`, true, linked.bridge.panelLine);
    const snapshot = await browser.popupState(7);
    log.note("O popup recebe o vínculo por sendResponse", snapshot?.link?.linkId === linkId && snapshot.bridge === "connected");

    await browser.fromContent(7, { type: "content.ready", url: MEET_URL, namesObserver: true });
    const before = await appSignals();
    await browser.fromContent(7, speaking("Ana"));
    await browser.fromContent(7, speaking("Bruno"));
    await until("os sinais no app", async () => (await appSignals()) === before + 2);
    log.note("Os sinais do script de conteúdo chegam à sessão do app", true, `${before} → ${before + 2}`);

    app.session("pause");
    await until("collect=false", () => browser.last(browser.received, "collect")?.enabled === false);
    app.session("resume");
    await until("collect=true", () => browser.last(browser.received, "collect")?.enabled === true);
    log.note("Pausar e retomar no app chegam à extensão (collect)", true);

    browser.toContent.length = 0;
    browser.reload(7);
    await browser.fromContent(7, { type: "content.ready", url: MEET_URL, namesObserver: true });
    await until("o observe.start da aba recarregada", () => browser.toContent.some((m) => m.message.type === "observe.start"));
    await browser.fromContent(7, speaking("Ana"));
    await until("o sinal depois da recarga", async () => (await appSignals()) === before + 3);
    log.note("Recarregar a aba mantém o vínculo, sem pedido novo", requests().length === 1);

    // Uma ponte nova: o app entrega a ela o vínculo que ficou à espera, e o `collect` passa a sair por lá.
    const readopted = async () => {
      await until("o status com o mesmo vínculo", () => browser.received.at(-1)?.type === "status" && browser.received.at(-1).linkId === linkId, 40_000);
      await app.waitState("o vínculo no painel", (s) => s.bridge.panelLine === `Meet vinculado · ${label}`);
      const heard = browser.received.length;
      app.session("pause");
      await until("collect=false pela ponte nova", () => browser.received.slice(heard).some((m) => m.type === "collect" && m.enabled === false));
      app.session("resume");
      await until("collect=true pela ponte nova", () => browser.received.slice(heard).some((m) => m.type === "collect" && m.enabled === true));
      await sleep(300);
    };

    browser.ports.at(-1).child.kill("SIGKILL");
    await app.waitState("o app perder a extensão", (s) => s.settings.integrations.extension === "Não conectada", 5_000).catch(() => undefined);
    await until("uma ponte nova", () => browser.ports.length === 2, 40_000);
    await readopted();
    await browser.fromContent(7, speaking("Ana"));
    await until("o sinal depois da queda", async () => (await appSignals()) === before + 4);
    log.note("A ponte cai: a extensão reconecta sozinha, e o app devolve a ela o mesmo vínculo", browser.ports.length === 2 && requests().length === 1, `${browser.ports.length} portas, ${requests().length} pedido de vínculo`);

    browser.terminate();
    await app.waitState("o app perder a extensão", (s) => s.settings.integrations.extension === "Não conectada" && s.bridge.panelLine !== `Meet vinculado · ${label}`);
    log.note("O service worker adormece: o app vê a extensão sair", true);
    await browser.fromContent(7, speaking("Bruno"));
    await until("uma ponte nova depois de acordar", () => browser.ports.length === 3, 20_000);
    await readopted();
    const woken = await appSignals();
    await browser.fromContent(7, speaking("Ana"));
    await until("o sinal depois de acordar", async () => (await appSignals()) === woken + 1);
    const seqs = browser.sent.filter((m) => m.type === "signal").map((m) => m.seq);
    log.note("Um sinal da aba o acorda: reconecta, retoma o mesmo vínculo e não repete o seq", seqs.every((seq, i) => i === 0 || seq > seqs[i - 1]), `seq ${seqs.join(", ")}`);
    log.note("O vínculo no app é o mesmo do começo", (await extensionLine()) === `Conectada · ${label}` && requests().every((m) => m.linkId === linkId), `${requests().length} pedido, um linkId`);

    app.session("stop");
    await until("o vínculo revogado", () => browser.last(browser.received, "link.revoked")?.reason === "session_ended", 30_000);
    await app.finishRecording();
    const ended = await browser.popupState(7);
    log.note("Encerrar a gravação revoga o vínculo", ended?.link === null);
    log.note("O service worker não registrou nenhum erro", browser.errors.length === 0, browser.errors.join(" / "));

    browser.terminate();
    await app.waitState("o app perder a extensão", (s) => s.settings.integrations.extension === "Não conectada");
  }
} catch (error) {
  log.note("A verificação chegou ao fim", false, error.message);
  const browser = browsers.at(-1);
  const tail = (list) => list.slice(-8).map((m) => JSON.stringify(m)).join("\n    ");
  if (browser) console.log(`  portas: ${browser.ports.length}\n  enviadas:\n    ${tail(browser.sent)}\n  recebidas:\n    ${tail(browser.received)}\n  erros: ${browser.errors.join(" / ")}`);
} finally {
  for (const browser of browsers) browser.terminate();
  await app?.stop();
  deletePreferences();
  rmSync(work, { recursive: true, force: true });
}

const macos = (await import("node:child_process")).execFileSync("sw_vers", ["-productVersion"], { encoding: "utf8" }).trim();
writeFileSync(
  join(here, "sem-navegador.md"),
  log.markdown(
    "Ponte e extensão do Chrome sem navegador (ticket 20)",
    `Execução: ${new Date().toISOString()} · macOS ${macos} · Node ${process.version}\n\nO \`background.js\` do pacote do Chrome roda num \`node:vm\` com uma API \`chrome\` de mentira; o \`timbro-bridge\` e o Timbro (build Debug, cópia isolada, \`--fake-session\`) são os de verdade. Nomes e código de reunião são inventados. Gerado por \`sem-navegador.mjs\`.`,
  ),
);
console.log(`\n${log.failures() === 0 ? "Tudo certo." : `${log.failures()} falha(s).`}`);
process.exit(log.failures() === 0 ? 0 : 1);
