// Dublês para a máquina de estados do vínculo: porta nativa, relógio, armazenamento e abas falsos.
import type { ControllerDeps, NativePort, Persisted } from "../src/link/controller";
import type { BrowserName } from "../src/protocol/messages";

export class FakePort implements NativePort {
  posted: Record<string, unknown>[] = [];
  closed = false;
  private messageListeners: ((message: unknown) => void)[] = [];
  private disconnectListeners: ((port: { error?: { message?: string } | null }) => void)[] = [];

  onMessage = { addListener: (listener: (message: unknown) => void) => void this.messageListeners.push(listener) };
  onDisconnect = {
    addListener: (listener: (port: { error?: { message?: string } | null }) => void) => void this.disconnectListeners.push(listener),
  };

  postMessage(message: object) {
    if (this.closed) throw new Error("porta fechada");
    this.posted.push(message as Record<string, unknown>);
  }
  disconnect() {
    this.closed = true; // disconnect() local não dispara onDisconnect, como no Firefox
  }

  /** O app respondeu. */
  receive(message: unknown) {
    for (const listener of this.messageListeners) listener(message);
  }
  /** A porta caiu (host morreu, manifesto ausente…). */
  drop(error?: string) {
    this.closed = true;
    for (const listener of this.disconnectListeners) listener({ error: error ? { message: error } : null });
  }

  types(): string[] {
    return this.posted.map((m) => String(m.type));
  }
  last(type: string): Record<string, unknown> | undefined {
    return [...this.posted].reverse().find((m) => m.type === type);
  }
}

export class FakeClock {
  time = 1_764_612_000_000;
  private timers = new Map<number, { at: number; fn: () => void }>();
  private next = 1;

  now = () => this.time;
  setTimer = (fn: () => void, ms: number): number => {
    const id = this.next++;
    this.timers.set(id, { at: this.time + ms, fn });
    return id;
  };
  clearTimer = (id: unknown) => void this.timers.delete(id as number);

  /** Avança o relógio disparando, em ordem, os timers que vencem no caminho. */
  advance(ms: number) {
    const target = this.time + ms;
    for (;;) {
      const due = [...this.timers.entries()].filter(([, t]) => t.at <= target).sort((a, b) => a[1].at - b[1].at)[0];
      if (!due) break;
      this.timers.delete(due[0]);
      this.time = Math.max(this.time, due[1].at);
      due[1].fn();
    }
    this.time = target;
  }
  pending() {
    return this.timers.size;
  }
}

export interface Harness {
  deps: ControllerDeps;
  clock: FakeClock;
  ports: FakePort[];
  port: () => FakePort;
  storage: { value: Persisted | undefined };
  content: { tabId: number; message: Record<string, unknown> }[];
  badges: Map<number, boolean>;
  tabs: Map<number, { url: string; title?: string; audible?: boolean; discarded?: boolean }>;
  /** A preferência "Vincular automaticamente" guardada; `undefined` = a pessoa nunca mexeu. */
  autoLinkStored: { value: boolean | undefined };
  connectError: { value: string | null };
  permission: { value: boolean };
}

let counter = 0;

export function harness(overrides: Partial<{ storage: Persisted | undefined; autoLink: boolean; browser: BrowserName }> = {}): Harness {
  const clock = new FakeClock();
  const ports: FakePort[] = [];
  const storage = { value: overrides.storage as Persisted | undefined };
  const content: Harness["content"] = [];
  const badges = new Map<number, boolean>();
  const tabs: Harness["tabs"] = new Map();
  const autoLinkStored = { value: overrides.autoLink as boolean | undefined };
  const connectError = { value: null as string | null };
  const permission = { value: true };

  const deps: ControllerDeps = {
    extensionVersion: "0.1.0",
    browser: overrides.browser ?? "firefox",
    now: clock.now,
    setTimer: clock.setTimer,
    clearTimer: clock.clearTimer,
    uuid: () => `00000000-0000-4000-8000-${String(++counter).padStart(12, "0")}`,
    connectNative: () => {
      if (connectError.value) throw new Error(connectError.value);
      const port = new FakePort();
      ports.push(port);
      return port;
    },
    storage: {
      load: async () => storage.value,
      save: async (value) => void (storage.value = structuredClone(value)),
    },
    hasMeetPermission: async () => permission.value,
    getTab: async (tabId) => tabs.get(tabId) ?? null,
    meetTabs: async () => [...tabs].map(([id, tab]) => ({ id, ...tab })),
    autoLinkPreference: {
      load: async () => autoLinkStored.value,
      save: async (value) => void (autoLinkStored.value = value),
    },
    notifyContent: (tabId, message) => void content.push({ tabId, message: message as unknown as Record<string, unknown> }),
    setBadge: (tabId, on) => void badges.set(tabId, on),
    log: () => undefined,
  };
  return { deps, clock, ports, port: () => ports[ports.length - 1]!, storage, content, badges, tabs, autoLinkStored, connectError, permission };
}

export const IDS = {
  session: "7f9c2e1a-3b4d-4c5e-9f60-1a2b3c4d5e6f",
  otherSession: "11111111-2222-4333-8444-555555555555",
  link: "6f1d2c3a-8b4e-4f5a-9c7d-0e1f2a3b4c5d",
  otherLink: "99999999-8888-4777-8666-555555555555",
};

export const status = (
  app: "idle" | "recording" | "paused" | "processing",
  sessionId: string | null = IDS.session,
  linkId: string | null = null,
  sourceBrowser?: string,
) => ({
  v: 1,
  type: "status",
  app,
  sessionId,
  linkId,
  ...(sourceBrowser ? { sourceBrowser } : {}),
});

export const MEET_URL = "https://meet.google.com/abc-defg-hij";
