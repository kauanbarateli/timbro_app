// O contrato v1 contra as extensões empacotadas: o mesmo roteiro roda com o `background.js` do Firefox e com o do
// Chrome (como Google Chrome e como Chromium), num navegador de mentira (fake-browser.ts). Toda mensagem que a extensão
// manda à ponte é conferida contra o esquema de Protocol/.
import { execFileSync } from "node:child_process";
import { createHash } from "node:crypto";
import { existsSync, mkdtempSync, readFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { JSDOM } from "jsdom";
import { afterAll, afterEach, beforeAll, beforeEach, describe, expect, it } from "vitest";

import { CHROME_ID, FakeBrowser, type Flavor } from "./fake-browser";
import { IDS, MEET_URL, status } from "./helpers";
import { connected, linkRecord, NOW } from "./popup-cases";
import { fixtureJSON, validateFromExtension } from "./schema";

const root = join(dirname(fileURLToPath(import.meta.url)), "..");
const manifestOf = (name: string) => JSON.parse(readFileSync(join(root, "manifests", `${name}.json`), "utf8")) as Record<string, any>;

let outRoot = "";
const extensionDir = (flavor: Flavor) => join(outRoot, flavor === "firefox" ? "dist" : "dist-chrome");

beforeAll(() => {
  // Numa pasta à parte: o teste de empacotamento recria dist/ ao mesmo tempo.
  outRoot = mkdtempSync(join(tmpdir(), "timbro-built-"));
  execFileSync(process.execPath, [join(root, "scripts", "build.mjs"), `--out-root=${outRoot}`], { stdio: "pipe" });
}, 60_000);
afterAll(() => rmSync(outRoot, { recursive: true, force: true }));

const OTHER_MEET = "https://meet.google.com/zzz-yyyy-xxx";

describe.each(["firefox", "chrome", "chromium"] as const)("extensão empacotada no %s", (flavor) => {
  let browser: FakeBrowser;
  beforeEach(() => {
    browser = new FakeBrowser(flavor, extensionDir(flavor));
    browser.open({ id: 7, url: MEET_URL, title: "Revisão" });
  });
  afterEach(() => {
    for (const message of browser.ports.flatMap((port) => port.posted)) {
      const { ok, errors } = validateFromExtension(message);
      expect(ok, `${JSON.stringify(message)} ${errors}`).toBe(true);
    }
    expect(browser.errors).toEqual([]);
  });

  const recording = (linkId: string | null = null, source: string = flavor) => status("recording", IDS.session, linkId, source);
  const ack = (linkId: unknown) => ({ v: 1, type: "link.ack", linkId, sessionId: IDS.session, collect: true, captionText: true });
  const speaking = (name = "Ana") => ({ type: "content.signal", draft: { kind: "speaking", name, state: "start", observedAt: browser.clock.time } });
  const requests = () => browser.ports.flatMap((port) => port.posted).filter((m) => m.type === "link.request");
  const popupState = () => browser.send({ type: "popup.state", tabId: 7 }) as Promise<Record<string, any>>;

  /** Background ligado, gravando o áudio deste navegador, com a aba 7 já vinculada sozinha. */
  async function linked(): Promise<string> {
    browser.startBackground();
    await browser.settle();
    browser.port().hostSends(recording());
    await browser.settle();
    const linkId = browser.port().last("link.request")!.linkId as string;
    browser.port().hostSends(ack(linkId));
    await browser.settle();
    return linkId;
  }

  /** A ponte de um background novo (ou de uma porta nova): o app responde ao hello sem vínculo, e a extensão retoma. */
  async function resume(linkId: string) {
    expect(browser.port().types()).toEqual(["hello"]);
    browser.port().hostSends(recording());
    await browser.settle();
    expect(browser.port().last("link.request")).toMatchObject({ linkId, tabId: 7, meetingCode: "abc-defg-hij" });
    browser.port().hostSends(ack(linkId));
    await browser.settle();
  }

  it("abre a porta com o hello do próprio navegador", async () => {
    browser.startBackground();
    await browser.settle();
    expect(browser.port().posted).toEqual([{ v: 1, type: "hello", browser: flavor, extensionVersion: browser.manifest.version }]);
  });

  it("vincula sozinha a aba da reunião quando o app grava o áudio deste navegador", async () => {
    const linkId = await linked();
    expect(requests()).toHaveLength(1);
    expect(browser.toContent).toContainEqual({ tabId: 7, message: { type: "observe.start", collect: true, captionText: true } });
    expect(browser.badges.get(7)).toBe("●");
    expect((await popupState()).link.linkId).toBe(linkId);
  });

  it("não vincula sozinha quando o áudio vem de outro navegador", async () => {
    browser.startBackground();
    await browser.settle();
    for (const other of ["firefox", "chrome", "chromium"].filter((name) => name !== flavor)) {
      browser.port().hostSends(recording(null, other));
      await browser.settle();
    }
    expect(requests()).toEqual([]);
  });

  it("o popup recebe resposta: estado, vínculo por clique e desvínculo", async () => {
    browser.startBackground();
    await browser.settle();
    browser.port().hostSends(status("recording"));
    expect(await popupState()).toMatchObject({ bridge: "connected", app: "recording", link: null });

    const linking = browser.send({ type: "popup.link", tabId: 7 });
    await browser.settle();
    browser.port().hostSends(ack(browser.port().last("link.request")!.linkId));
    expect(await linking).toEqual({ ok: true });

    expect(await browser.send({ type: "popup.unlink", tabId: 7 })).toEqual({ ok: true });
    expect(browser.port().last("link.close")).toMatchObject({ reason: "user" });
    expect(await browser.send({ type: "popup.setAutoLink", enabled: false })).toEqual({ ok: true });
  });

  it("os sinais do script de conteúdo seguem com seq crescente", async () => {
    const linkId = await linked();
    await browser.fromContent(7, speaking("Ana"));
    await browser.fromContent(7, speaking("Bernardo"));
    await browser.settle();
    const signals = browser.port().posted.filter((m) => m.type === "signal");
    expect(signals.map((m) => [m.linkId, m.seq, m.name])).toEqual([
      [linkId, 1, "Ana"],
      [linkId, 2, "Bernardo"],
    ]);
  });

  it("recarregar a aba retoma o envio sem pedido novo", async () => {
    await linked();
    browser.toContent.length = 0;
    browser.load(7, MEET_URL);
    await browser.fromContent(7, { type: "content.ready", url: MEET_URL, namesObserver: true });
    await browser.settle();
    expect(browser.toContent).toContainEqual({ tabId: 7, message: { type: "observe.start", collect: true, captionText: true } });
    expect(requests()).toHaveLength(1);
    expect(browser.port().last("link.close")).toBeUndefined();
  });

  it("ir para outra reunião encerra o vínculo e pega a nova", async () => {
    const linkId = await linked();
    browser.load(7, OTHER_MEET);
    await browser.settle();
    expect(browser.port().last("link.close")).toMatchObject({ linkId, reason: "navigated" });
    expect(browser.port().last("link.request")).toMatchObject({ meetingCode: "zzz-yyyy-xxx" });
  });

  it("sair do Meet encerra o vínculo, mesmo com o endereço escondido da extensão", async () => {
    const linkId = await linked();
    browser.load(7, "https://example.com/");
    await browser.settle();
    expect(browser.port().last("link.close")).toMatchObject({ linkId, reason: "navigated" });
    expect(requests()).toHaveLength(1);
  });

  it("fechar a aba encerra o vínculo", async () => {
    const linkId = await linked();
    browser.close(7);
    await browser.settle();
    expect(browser.port().last("link.close")).toMatchObject({ linkId, reason: "tab_closed" });
  });

  it("a ponte cai: reconecta depois da espera e retoma o mesmo vínculo", async () => {
    const linkId = await linked();
    await browser.fromContent(7, speaking());
    await browser.settle();
    browser.port().hostExits();
    expect(await popupState()).toMatchObject({ bridge: "disconnected", bridgeDetail: flavor === "firefox" ? null : "Native host has exited." });
    browser.clock.advance(1_000);
    await browser.settle();
    expect(browser.ports).toHaveLength(2);
    await resume(linkId);
    await browser.fromContent(7, speaking());
    await browser.settle();
    expect(browser.port().last("signal")!.seq).toBe(2);
  });

  it("o background adormece e um sinal da aba o acorda: reconecta, retoma e não repete o seq", async () => {
    const linkId = await linked();
    await browser.fromContent(7, speaking());
    await browser.settle();
    browser.terminateBackground();
    browser.clock.advance(300_000);

    await browser.fromContent(7, speaking());
    await browser.settle();
    expect(browser.ports).toHaveLength(2);
    await resume(linkId);
    await browser.fromContent(7, speaking("Bernardo"));
    await browser.settle();
    const seq = browser.port().last("signal")!.seq as number;
    expect(seq).toBeGreaterThan(1);
  });

  it("o popup que acorda o background já encontra o vínculo guardado", async () => {
    const linkId = await linked();
    browser.terminateBackground();
    const snapshot = await popupState();
    expect(snapshot.link.linkId).toBe(linkId);
    await browser.settle();
    await resume(linkId);
    expect((await popupState()).bridge).toBe("connected");
  });

  it("a aba que mudou de reunião enquanto o background dormia é encerrada ao acordar", async () => {
    const linkId = await linked();
    browser.terminateBackground();
    browser.load(7, OTHER_MEET);
    await browser.settle();
    browser.port().hostSends(recording());
    await browser.settle();
    expect(browser.port().posted).toContainEqual({ v: 1, type: "link.close", linkId, reason: "navigated" });
  });

  it("o observador de nomes da aba continua conhecido depois de o background acordar", async () => {
    browser.startBackground();
    await browser.fromContent(7, { type: "content.ready", url: MEET_URL, namesObserver: true });
    await browser.settle();
    browser.port().hostSends(recording());
    await browser.settle();
    browser.port().hostSends(ack(browser.port().last("link.request")!.linkId));
    await browser.settle();
    browser.terminateBackground();
    expect((await popupState()).namesObserver).toBe(true);
  });

  it("a preferência do vínculo automático vale depois de o background acordar", async () => {
    browser.startBackground();
    await browser.send({ type: "popup.setAutoLink", enabled: false });
    browser.terminateBackground();
    expect((await popupState()).autoLink).toBe(false);
    await browser.settle();
    browser.port().hostSends(recording());
    await browser.settle();
    expect(requests()).toEqual([]);
  });

  it("ao abrir o navegador, o background sobe e se apresenta à ponte", async () => {
    browser.startUp();
    await browser.settle();
    expect(browser.port().types()).toEqual(["hello"]);
  });

  it("sem a ponte instalada mostra 'Ponte indisponível' e só o Reconectar tenta de novo", async () => {
    browser.bridgeInstalled = false;
    browser.startBackground();
    await browser.settle();
    browser.clock.advance(120_000);
    await browser.settle();
    expect(browser.ports).toHaveLength(1);
    expect((await popupState()).bridge).toBe("unavailable");
    browser.bridgeInstalled = true;
    await browser.send({ type: "popup.reconnect" });
    await browser.settle();
    expect(browser.ports).toHaveLength(2);
    expect(browser.port().types()).toEqual(["hello"]);
  });

  it.runIf(flavor !== "firefox").each(["Access to the specified native messaging host is forbidden.", "Failed to start native messaging host."])(
    "ponte registrada para outro ID ou que não abre ('%s') também é 'Ponte indisponível'",
    async (reason) => {
      browser.startBackground();
      await browser.settle();
      browser.port().hostExits(reason);
      browser.clock.advance(120_000);
      await browser.settle();
      expect(browser.ports).toHaveLength(1);
      expect(await popupState()).toMatchObject({ bridge: "unavailable", bridgeDetail: reason });
    },
  );

  it("o hello é o da fixture do contrato para este navegador", async () => {
    if (flavor === "chromium") return; // o contrato só tem fixtures de Firefox e Chrome
    browser.startBackground();
    await browser.settle();
    const fixture = fixtureJSON(`hello-${flavor}`);
    expect({ ...browser.port().posted[0], extensionVersion: fixture.extensionVersion }).toEqual(fixture);
  });
});

// ── popup e script de conteúdo empacotados ─────────────────────────────────

/** Roda um arquivo empacotado numa página, com a API de extensão do navegador pedido. */
function page(flavor: Flavor, file: "popup.js" | "content.js", runtime: Record<string, unknown>) {
  const html = file === "popup.js" ? readFileSync(join(extensionDir(flavor), "popup.html"), "utf8") : "<!doctype html><body></body>";
  const dom = new JSDOM(html, { url: "https://meet.google.com/abc-defg-hij", runScripts: "outside-only", pretendToBeVisual: true });
  const messages: unknown[] = [];
  const api = {
    runtime: {
      id: flavor === "firefox" ? "timbro@kauanbarateli" : CHROME_ID,
      getURL: (path: string) => `${flavor === "firefox" ? "moz-extension://0f9e8d7c" : `chrome-extension://${CHROME_ID}`}/${path}`,
      onMessage: { addListener: () => undefined },
      sendMessage: async (message: unknown) => void messages.push(message),
      ...runtime,
    },
    tabs: { query: async () => [{ id: 7, url: MEET_URL }] },
    permissions: { request: async () => true },
  };
  const window = dom.window as unknown as Record<string, unknown> & { eval(code: string): void; close(): void };
  window[flavor === "firefox" ? "browser" : "chrome"] = api;
  if (flavor !== "firefox") {
    const brands = flavor === "chrome" ? ["Chromium", "Google Chrome"] : ["Chromium"];
    Object.defineProperty(dom.window.navigator, "userAgentData", { value: { brands: brands.map((brand) => ({ brand })) } });
  }
  return { dom, messages, run: () => window.eval(readFileSync(join(extensionDir(flavor), file), "utf8")), close: () => window.close() };
}

const tick = () => new Promise((resolve) => setTimeout(resolve, 0));

describe.each([
  ["firefox", "Firefox"],
  ["chrome", "Chrome"],
  ["chromium", "Chromium"],
] as const)("popup e conteúdo empacotados no %s", (flavor, label) => {
  it("o popup fala do navegador em uso e desenha o estado que o background responde", async () => {
    const popup = page(flavor, "popup.js", { sendMessage: async () => connected({ link: linkRecord(), now: NOW }) });
    popup.run();
    for (let i = 0; i < 5; i += 1) await tick();
    const doc = popup.dom.window.document;
    expect(doc.getElementById("auto-link-hint")!.textContent).toBe(`Ao gravar o áudio do ${label} no Timbro, vincula a aba da reunião.`);
    expect(doc.getElementById("title")!.textContent).toBe("Vinculada à gravação");
    popup.close();
  });

  it("o script de conteúdo se apresenta ao background", async () => {
    const content = page(flavor, "content.js", {});
    content.run();
    await tick();
    expect(content.messages).toContainEqual({ type: "content.ready", url: MEET_URL, namesObserver: true });
    content.close();
  });

  it("uma cópia órfã, depois de a extensão recarregar, não derruba a página", () => {
    const content = page(flavor, "content.js", {
      sendMessage: () => {
        throw new Error("Extension context invalidated.");
      },
    });
    expect(() => content.run()).not.toThrow();
    content.close();
  });
});

// ── manifestos ─────────────────────────────────────────────────────────────

describe("manifesto do Chrome e do Chromium", () => {
  const chrome = manifestOf("chrome");
  const firefox = manifestOf("firefox");

  it("é MV3 com service worker, sem nada que só o Firefox entende", () => {
    expect(chrome.manifest_version).toBe(3);
    expect(chrome.background).toEqual({ service_worker: "background.js" });
    expect(chrome.browser_specific_settings).toBeUndefined();
    expect(chrome.action.theme_icons).toBeUndefined();
    expect(Number(chrome.minimum_chrome_version)).toBeGreaterThanOrEqual(110);
  });

  it("a key fixa o ID da extensão carregada sem empacotar", () => {
    const der = Buffer.from(chrome.key as string, "base64");
    const id = [...createHash("sha256").update(der).digest("hex").slice(0, 32)].map((c) => "abcdefghijklmnop"[parseInt(c, 16)]).join("");
    expect(id).toBe(CHROME_ID);
    expect(readFileSync(join(root, "README.md"), "utf8")).toContain(CHROME_ID);
  });

  it("o app e os scripts de instalação autorizam a ponte para este mesmo ID", () => {
    const repo = join(root, "..");
    const paths = readFileSync(join(repo, "Packages/TimbroKit/Sources/TimbroKit/Bridge/BridgePaths.swift"), "utf8");
    const scripts = readFileSync(join(repo, "App/Scripts/bridge-hosts.sh"), "utf8");
    expect(paths).toContain(`chromeExtensionID = "${CHROME_ID}"`);
    expect(scripts).toContain(`CHROME_ID="${CHROME_ID}"`);
  });

  it("pede o mesmo que o do Firefox e tem a mesma versão", () => {
    for (const field of ["name", "version", "description", "permissions", "host_permissions", "content_scripts"]) {
      expect(chrome[field], field).toEqual(firefox[field]);
    }
  });

  it("só usa ícones PNG, que o Chrome aceita, e todos vão no pacote", () => {
    const icons = [...Object.values(chrome.icons), ...Object.values(chrome.action.default_icon)] as string[];
    for (const icon of icons) {
      expect(icon.endsWith(".png"), icon).toBe(true);
      expect(existsSync(join(extensionDir("chrome"), icon)), icon).toBe(true);
    }
  });

  it("o pacote do Firefox continua o mesmo: scripts de fundo e ícones SVG", () => {
    const built = JSON.parse(readFileSync(join(extensionDir("firefox"), "manifest.json"), "utf8"));
    expect(built).toEqual(firefox);
    expect(existsSync(join(extensionDir("firefox"), "icons", "timbro-icone-claro.svg"))).toBe(true);
    expect(existsSync(join(extensionDir("firefox"), "icons", "timbro-16.png"))).toBe(false);
  });
});
