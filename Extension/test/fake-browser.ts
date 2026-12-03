// Um navegador de mentira para rodar o `background.js` já empacotado, o mesmo que vai na extensão, como o Firefox (event
// page), o Chrome ou o Chromium (service worker) o rodam. Cada vida do background é um contexto novo do `node:vm`: o que
// sobrevive a ela são as abas e o armazenamento, como no navegador.
//
// Diferenças que ele reproduz:
//  - O Firefox expõe `browser`; o Chrome, `chrome`.
//  - `runtime.onMessage`: no Chrome (anterior ao 148) uma promessa devolvida pelo listener não vira resposta; só vale
//    `sendResponse` com `return true`.
//  - Porta nativa que cai: o Firefox põe o motivo em `port.error`; o Chrome, em `runtime.lastError`, só dentro do listener.
//  - Terminar o background fecha as portas dele sem avisar o JavaScript e descarta os timers.
import { readFileSync } from "node:fs";
import { join } from "node:path";
import { createContext, runInContext } from "node:vm";

import { FakeClock } from "./helpers";

export type Flavor = "firefox" | "chrome" | "chromium";

export const CHROME_ID = "iheikmjgdpnljaikoanlfnlngmmhdglk";

const BRANDS: Record<Exclude<Flavor, "firefox">, string[]> = {
  chrome: ["Not)A;Brand", "Chromium", "Google Chrome"],
  chromium: ["Not)A;Brand", "Chromium"],
};

const NOT_INSTALLED: Record<Flavor, string> = {
  firefox: "No such native application com.kauanbarateli.timbro",
  chrome: "Specified native messaging host not found.",
  chromium: "Specified native messaging host not found.",
};

export interface FakeTab {
  id: number;
  url: string;
  title?: string;
  audible?: boolean;
  discarded?: boolean;
}

type Listener = (...args: any[]) => unknown;

class Event {
  listeners: Listener[] = [];
  addListener = (listener: Listener) => void this.listeners.push(listener);
}

const clone = <T>(value: T): T => (value === undefined ? value : (JSON.parse(JSON.stringify(value)) as T));

const isMeet = (url: string) => url.startsWith("https://meet.google.com/");

export class FakeNativePort {
  posted: Record<string, unknown>[] = [];
  open = true;
  readonly onMessage = new Event();
  readonly onDisconnect = new Event();

  constructor(private readonly owner: FakeBrowser) {}

  postMessage = (message: object) => {
    if (!this.open) throw new Error("porta fechada");
    this.posted.push(clone(message) as Record<string, unknown>);
  };
  disconnect = () => {
    this.open = false; // o `disconnect()` local não dispara `onDisconnect`
  };

  /** A ponte repassa uma mensagem do app. */
  hostSends(message: unknown) {
    if (!this.open) throw new Error("a ponte já saiu");
    for (const listener of this.onMessage.listeners) listener(clone(message));
  }

  /** O processo da ponte saiu (ou nem chegou a abrir). */
  hostExits(reason?: string) {
    this.open = false;
    const flavor = this.owner.flavor;
    const message = reason ?? (flavor === "firefox" ? undefined : "Native host has exited.");
    if (flavor !== "firefox") this.owner.lastError = message ? { message } : undefined;
    const port = flavor === "firefox" ? { error: message ? { message } : null } : {};
    for (const listener of this.onDisconnect.listeners) listener(port);
    this.owner.lastError = undefined;
  }

  types = () => this.posted.map((m) => String(m.type));
  last = (type: string) => [...this.posted].reverse().find((m) => m.type === type);
}

interface Life {
  onMessage: Event;
  onStartup: Event;
  onRemoved: Event;
  onUpdated: Event;
  timers: Set<unknown>;
  ports: FakeNativePort[];
}

export class FakeBrowser {
  readonly clock = new FakeClock();
  readonly tabs = new Map<number, FakeTab>();
  readonly session: Record<string, unknown> = {};
  readonly local: Record<string, unknown> = {};
  readonly ports: FakeNativePort[] = [];
  readonly toContent: { tabId: number; message: Record<string, unknown> }[] = [];
  readonly badges = new Map<number, string>();
  readonly errors: unknown[] = [];
  bridgeInstalled = true;
  permission = true;
  lastError: { message: string } | undefined;
  private life: Life | null = null;

  constructor(
    readonly flavor: Flavor,
    /** A pasta com a extensão empacotada para este navegador. */
    private readonly extensionDir: string,
  ) {}

  get manifest(): Record<string, any> {
    return JSON.parse(readFileSync(join(this.extensionDir, "manifest.json"), "utf8"));
  }

  port(): FakeNativePort {
    const port = this.ports[this.ports.length - 1];
    if (!port) throw new Error("nenhuma porta aberta");
    return port;
  }

  /** Liga (ou acorda) o background. Os listeners precisam estar registrados quando a execução do arquivo termina. */
  startBackground(): void {
    if (this.life) throw new Error("o background já está vivo");
    const life: Life = { onMessage: new Event(), onStartup: new Event(), onRemoved: new Event(), onUpdated: new Event(), timers: new Set(), ports: [] };
    this.life = life;
    const context = createContext({
      ...(this.flavor === "firefox" ? { browser: this.api(life) } : { chrome: this.api(life) }),
      navigator: this.flavor === "firefox" ? {} : { userAgentData: { brands: BRANDS[this.flavor].map((brand) => ({ brand })) } },
      crypto,
      URL,
      console: { debug: () => undefined, info: () => undefined, warn: () => undefined, error: (...args: unknown[]) => void this.errors.push(args) },
      setTimeout: (callback: () => void, ms: number) => {
        const id = this.clock.setTimer(() => {
          life.timers.delete(id);
          callback();
        }, ms);
        life.timers.add(id);
        return id;
      },
      clearTimeout: (id: unknown) => {
        life.timers.delete(id);
        this.clock.clearTimer(id);
      },
      __now: this.clock.now,
    });
    runInContext("Date.now = () => __now()", context);
    runInContext(readFileSync(join(this.extensionDir, "background.js"), "utf8"), context, { filename: "background.js" });
  }

  /** O navegador adormece o background: as portas nativas dele fecham (a ponte sai) e os timers somem. */
  terminateBackground(): void {
    const life = this.life;
    if (!life) throw new Error("o background já dorme");
    for (const port of life.ports) port.open = false;
    for (const id of life.timers) this.clock.clearTimer(id);
    this.life = null;
  }

  get asleep(): boolean {
    return this.life === null;
  }

  /** Deixa as promessas do background andarem. */
  async settle(): Promise<void> {
    for (let i = 0; i < 20; i += 1) await new Promise((resolve) => setImmediate(resolve));
  }

  // ── eventos que o navegador entrega ────────────────────────────────────

  /** Acorda o background se preciso e entrega a mensagem, como um popup ou um script de conteúdo a mandam. */
  send(message: unknown, sender: { tab?: { id: number } } = {}): Promise<unknown> {
    const life = this.wake();
    return new Promise((resolve) => {
      let waiting = false;
      for (const listener of life.onMessage.listeners) {
        const result = listener(clone(message), sender, (reply: unknown) => resolve(clone(reply)));
        if (result === true) waiting = true;
        else if (this.flavor === "firefox" && typeof (result as Promise<unknown> | undefined)?.then === "function") {
          waiting = true;
          void (result as Promise<unknown>).then((reply) => resolve(clone(reply)));
        }
      }
      if (!waiting) resolve(undefined);
    });
  }

  fromContent(tabId: number, message: unknown) {
    return this.send(message, { tab: { id: tabId } });
  }

  open(tab: FakeTab) {
    this.tabs.set(tab.id, { ...tab });
  }

  /** A aba carrega `url` (a mesma de antes quer dizer recarregar). */
  load(tabId: number, url: string) {
    const tab = this.tabs.get(tabId)!;
    const changed = tab.url !== url;
    tab.url = url;
    const seen = isMeet(url) ? url : undefined;
    const changeInfo = { status: "loading", ...(changed && seen ? { url: seen } : {}) };
    for (const listener of this.wake().onUpdated.listeners) listener(tabId, changeInfo, this.visible(tab));
  }

  close(tabId: number) {
    this.tabs.delete(tabId);
    for (const listener of this.wake().onRemoved.listeners) listener(tabId, {});
  }

  /** O navegador abriu: no Chrome é o que o `onStartup` registrado garante. */
  startUp() {
    const life = this.wake();
    if (life.onStartup.listeners.length === 0) throw new Error("sem listener de onStartup, o service worker ficaria dormindo");
    for (const listener of life.onStartup.listeners) listener();
  }

  private wake(): Life {
    if (!this.life) this.startBackground();
    return this.life!;
  }

  private visible(tab: FakeTab) {
    return isMeet(tab.url) ? { ...tab } : { ...tab, url: undefined, title: undefined };
  }

  private api(life: Life) {
    const owner = this;
    const area = (store: Record<string, unknown>) => ({
      get: async (key: string) => (key in store ? { [key]: clone(store[key]) } : {}),
      set: async (values: Record<string, unknown>) => void Object.assign(store, clone(values)),
    });
    const scheme = this.flavor === "firefox" ? "moz-extension://0f9e8d7c" : `chrome-extension://${CHROME_ID}`;
    return {
      runtime: {
        id: this.flavor === "firefox" ? "timbro@kauanbarateli" : CHROME_ID,
        getURL: (path: string) => `${scheme}/${path}`,
        getManifest: () => clone(this.manifest),
        get lastError() {
          return owner.lastError;
        },
        onMessage: life.onMessage,
        onStartup: life.onStartup,
        sendMessage: async () => {
          throw new Error("Could not establish connection. Receiving end does not exist.");
        },
        connectNative: (name: string) => {
          if (name !== "com.kauanbarateli.timbro") throw new Error(`host inesperado: ${name}`);
          const port = new FakeNativePort(this);
          this.ports.push(port);
          life.ports.push(port);
          if (!this.bridgeInstalled) {
            queueMicrotask(() => {
              if (this.life === life) port.hostExits(NOT_INSTALLED[this.flavor]);
            });
          }
          return port;
        },
      },
      storage: { session: area(this.session), local: area(this.local) },
      permissions: { contains: async () => this.permission },
      tabs: {
        get: async (tabId: number) => {
          const tab = this.tabs.get(tabId);
          if (!tab) throw new Error(`No tab with id: ${tabId}.`);
          return this.visible(tab);
        },
        query: async () => [...this.tabs.values()].filter((tab) => isMeet(tab.url)).map((tab) => ({ ...tab })),
        sendMessage: async (tabId: number, message: Record<string, unknown>) => void this.toContent.push({ tabId, message: clone(message) }),
        onRemoved: life.onRemoved,
        onUpdated: life.onUpdated,
      },
      action: {
        setBadgeBackgroundColor: async () => undefined,
        setBadgeTextColor: async () => undefined,
        setBadgeText: async ({ tabId, text }: { tabId: number; text: string }) => void this.badges.set(tabId, text),
      },
    };
  }
}
