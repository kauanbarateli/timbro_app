// Máquina de estados do vínculo e da ponte (especificação, 8.2, 8.3 e 8.5).
//
// Tudo o que toca o navegador entra por `ControllerDeps`, então os testes rodam com porta nativa, relógio,
// armazenamento e abas falsos. O background (src/background.ts) só liga essas dependências às APIs reais.
//
// Regras que esta classe sustenta:
//  - Só se vincula depois do `status` do app: antes dele o popup mostra "Conectando à ponte…".
//  - Um vínculo por vez. O app revoga o anterior; aqui o anterior também é apagado quando o novo recebe `link.ack`.
//  - O vínculo é guardado por aba. Recarregar a aba, reiniciar o background (o service worker do Chrome adormece) ou
//    reconectar a porta retoma o envio sem novo clique, enquanto a sessão do app for a mesma.
//  - Fechar a aba ou navegar para outra reunião envia `link.close`.
//  - Com o app gravando o áudio deste navegador, a extensão vincula sozinha a aba da reunião (D8), salvo com a preferência
//    desligada. Quem desvincula à mão, ou vê o vínculo ir para outra extensão, não é revinculado na mesma sessão.

import { meetingCodeFromURL } from "../meet-url";
import {
  clipCaptionText,
  hello,
  HOST_NAME,
  linkClose,
  linkRequest,
  normalizeName,
  parseFromApp,
  ping,
  signal,
  type AppState,
  type BrowserName,
  type FromApp,
  type LinkCloseReason,
  type SignalDraft,
} from "../protocol/messages";
import { pickMeetingTab, type MeetTab } from "./auto";
import type { BridgeState, LinkFailure, LinkRecord, LinkResult, PopupSnapshot } from "./types";

export interface NativePort {
  postMessage(message: object): void;
  disconnect(): void;
  onMessage: { addListener(listener: (message: unknown) => void): void };
  onDisconnect: { addListener(listener: (port: { error?: { message?: string } | null }) => void): void };
}

/** Do background para o script de conteúdo da aba. */
export type ToContent =
  | { type: "observe.start"; collect: boolean; captionText: boolean }
  | { type: "observe.stop" }
  | { type: "observe.collect"; enabled: boolean };

export interface Persisted {
  links: Record<string, LinkRecord>;
  /** Teto da numeração de `seq`. Depois de reiniciar, a contagem recomeça daqui e nunca repete. */
  seqCeiling: number;
  /** A sessão em que o vínculo automático não age mais: a pessoa desvinculou, ou outra extensão assumiu. */
  autoLinkSkipped?: string | null;
  /** As abas cujo script de conteúdo roda o observador de nomes, que não volta a se apresentar quando o background acorda. */
  namesObservers?: number[];
}

export interface ControllerDeps {
  extensionVersion: string;
  /** Qual navegador é este (src/platform.ts). */
  browser: BrowserName;
  now(): number;
  setTimer(callback: () => void, ms: number): unknown;
  clearTimer(handle: unknown): void;
  uuid(): string;
  connectNative(name: string): NativePort;
  storage: { load(): Promise<Persisted | undefined>; save(value: Persisted): Promise<void> };
  hasMeetPermission(): Promise<boolean>;
  getTab(tabId: number): Promise<{ url?: string } | null>;
  /** As abas do Meet abertas, em todas as janelas. */
  meetTabs(): Promise<MeetTab[]>;
  /** A preferência "Vincular automaticamente". Fica guardada entre reinícios do navegador, ao contrário do vínculo. */
  autoLinkPreference: { load(): Promise<boolean | undefined>; save(value: boolean): Promise<void> };
  notifyContent(tabId: number, message: ToContent): void;
  setBadge(tabId: number, on: boolean): void;
  log(message: string, ...details: unknown[]): void;
}

export const TIMING = {
  helloTimeoutMs: 10_000,
  pingIntervalMs: 25_000,
  pongTimeoutMs: 10_000,
  linkAckTimeoutMs: 8_000,
  appClosedRetryMs: 5_000,
  // O teto fica abaixo dos 30 s sem eventos em que o Chrome adormece o service worker: cada tentativa o mantém acordado.
  reconnectBackoffMs: [1_000, 2_000, 4_000, 8_000, 15_000, 25_000],
  seqBlock: 100,
  persistDelayMs: 3_000,
} as const;

interface Pending {
  tabId: number;
  meetingCode: string;
  /** Quem pediu: o clique no popup, o vínculo automático ou a retomada de um vínculo guardado. */
  origin: "click" | "auto" | "resume";
  timer: unknown;
  resolve(result: LinkResult): void;
}

// A queda antes de qualquer resposta com um destes motivos quer dizer que a ponte não está instalada (ou está quebrada).
// O Firefox diz "No such native application"; o Chrome, "Specified native messaging host not found.", "Access to the
// specified native messaging host is forbidden." ou "Failed to start native messaging host.".
const NO_BRIDGE_INSTALLED = /no such native application|not found|permission|forbidden|failed to start/iu;

export class LinkController {
  private bridge: BridgeState = "idle";
  private bridgeDetail: string | null = null;
  private app: AppState | null = null;
  private appLinkId: string | null = null;
  private appSessionId: string | null = null;
  private sourceBrowser: BrowserName | null = null;
  private autoLinkEnabled = true;
  private autoLinkSkipped: string | null = null;
  private autoLinkRunning = false;
  private autoLinkAgain = false;
  private port: NativePort | null = null;
  private answered = false;
  private lastFailure: LinkFailure | null = null;

  private readonly links = new Map<number, LinkRecord>();
  private readonly pending = new Map<string, Pending>();
  private readonly namesObserver = new Set<number>();
  private pendingCloses: { linkId: string; reason: LinkCloseReason }[] = [];

  private seq = 0;
  private seqCeiling = 0;
  private backoffIndex = 0;

  private helloTimer: unknown = null;
  private pingTimer: unknown = null;
  private pongTimer: unknown = null;
  private reconnectTimer: unknown = null;
  private appClosedTimer: unknown = null;
  private persistTimer: unknown = null;

  private readonly listeners = new Set<() => void>();

  constructor(private readonly deps: ControllerDeps) {}

  // ── ciclo de vida ────────────────────────────────────────────────────────

  async start(): Promise<void> {
    this.autoLinkEnabled = (await this.deps.autoLinkPreference.load()) ?? true;
    await this.restore();
    this.connect();
  }

  onChange(listener: () => void): () => void {
    this.listeners.add(listener);
    return () => void this.listeners.delete(listener);
  }

  snapshot(tabId: number): PopupSnapshot {
    const link = this.links.get(tabId) ?? null;
    const otherTab = [...this.links.keys()].some((id) => id !== tabId);
    return {
      bridge: this.bridge,
      bridgeDetail: this.bridgeDetail,
      app: this.app,
      link: link ? { ...link } : null,
      linkedElsewhere: link === null && (this.appLinkId !== null || otherTab),
      namesObserver: this.namesObserver.has(tabId),
      autoLink: this.autoLinkEnabled,
      lastFailure: this.lastFailure,
      now: this.deps.now(),
    };
  }

  isLinked(tabId: number): boolean {
    return this.links.has(tabId);
  }

  // ── ponte ────────────────────────────────────────────────────────────────

  /** Abre a porta se não houver uma. */
  connect(): void {
    if (this.port) return;
    this.clear("reconnectTimer");
    this.bridge = "connecting";
    this.bridgeDetail = null;
    this.answered = false;
    let port: NativePort;
    try {
      port = this.deps.connectNative(HOST_NAME);
    } catch (error) {
      this.bridge = "unavailable";
      this.bridgeDetail = error instanceof Error ? error.message : String(error);
      this.emit();
      return;
    }
    this.port = port;
    port.onMessage.addListener((raw) => this.onHostMessage(port, raw));
    port.onDisconnect.addListener((p) => this.onPortDisconnect(port, p.error?.message ?? null));
    this.post(this.hello());
    this.helloTimer = this.deps.setTimer(() => this.giveUp(port, "hello_timeout"), TIMING.helloTimeoutMs);
    this.emit();
  }

  /** Botão Reconectar: derruba a porta atual, zera a espera e abre outra. */
  reconnect(): void {
    this.backoffIndex = 0;
    this.closePort();
    this.connect();
  }

  private onHostMessage(port: NativePort, raw: unknown): void {
    if (port !== this.port) return;
    const message = parseFromApp(raw);
    if (!message) {
      this.deps.log("mensagem do app fora do contrato, ignorada");
      return;
    }
    this.answered = true;
    this.clear("helloTimer");
    this.clear("pongTimer");

    switch (message.type) {
      case "status":
        return this.onStatus(message);
      case "link.ack":
        return this.onAck(message);
      case "link.reject":
        return this.onReject(message);
      case "collect": {
        const record = [...this.links.values()].find((r) => r.linkId === message.linkId);
        if (record) this.setCollect(record, message.enabled);
        return;
      }
      case "link.revoked": {
        const record = [...this.links.values()].find((r) => r.linkId === message.linkId);
        if (!record) return;
        if (message.reason === "relinked_elsewhere") this.autoLinkSkipped = record.sessionId;
        this.dropLocal(record.tabId);
        return;
      }
      case "pong":
        return;
      case "bridge.error":
        return this.onBridgeError(message);
    }
  }

  private onStatus(message: Extract<FromApp, { type: "status" }>): void {
    this.clear("appClosedTimer");
    this.bridge = "connected";
    this.bridgeDetail = null;
    this.backoffIndex = 0;
    this.app = message.app;
    this.appLinkId = message.linkId;
    this.appSessionId = message.sessionId;
    this.sourceBrowser = message.sourceBrowser ?? null;
    if (message.app === "recording" || message.app === "paused") {
      if (this.lastFailure === "no_session") this.lastFailure = null;
    }
    this.startPing();
    this.reconcile(message);
    this.flushPendingCloses();
    this.emit();
    void this.autoLink();
  }

  private onBridgeError(message: Extract<FromApp, { type: "bridge.error" }>): void {
    if (message.code === "app_closed") {
      this.bridge = "app_closed";
      this.bridgeDetail = message.code;
      this.app = null;
      this.appLinkId = null;
      this.clear("pingTimer");
      this.failAllPending("app_closed");
      this.clear("appClosedTimer");
      const retry = () => {
        if (!this.port || this.bridge !== "app_closed") return;
        this.post(this.hello());
        this.appClosedTimer = this.deps.setTimer(retry, TIMING.appClosedRetryMs);
      };
      this.appClosedTimer = this.deps.setTimer(retry, TIMING.appClosedRetryMs);
    } else {
      this.deps.log(`bridge.error ${message.code}`);
      this.failAllPending("bridge_error");
    }
    this.emit();
  }

  private onPortDisconnect(port: NativePort, error: string | null): void {
    if (port !== this.port) return;
    this.port = null;
    this.clearTimers();
    this.failAllPending("disconnected");
    this.app = null;
    this.appLinkId = null;
    this.bridgeDetail = error;

    if (!this.answered && error && NO_BRIDGE_INSTALLED.test(error)) {
      this.bridge = "unavailable"; // a ponte não está instalada: só o Reconectar tenta de novo
    } else if (this.bridge === "app_closed") {
      this.appClosedTimer = this.deps.setTimer(() => this.connect(), TIMING.appClosedRetryMs);
    } else {
      this.bridge = "disconnected";
      this.scheduleReconnect();
    }
    this.emit();
  }

  /** Hello ou pong que não voltam: a porta está presa. */
  private giveUp(port: NativePort, reason: "hello_timeout" | "pong_timeout"): void {
    if (port !== this.port) return;
    this.port = null;
    this.clearTimers();
    port.disconnect();
    this.failAllPending("disconnected");
    this.app = null;
    this.appLinkId = null;
    this.bridge = "disconnected";
    this.bridgeDetail = reason;
    this.scheduleReconnect();
    this.emit();
  }

  private scheduleReconnect(): void {
    const steps = TIMING.reconnectBackoffMs;
    const delay = steps[Math.min(this.backoffIndex, steps.length - 1)]!;
    this.backoffIndex += 1;
    this.clear("reconnectTimer");
    this.reconnectTimer = this.deps.setTimer(() => this.connect(), delay);
  }

  private startPing(): void {
    this.clear("pingTimer");
    const port = this.port;
    if (!port) return;
    const tick = () => {
      if (port !== this.port) return;
      this.post(ping());
      this.clear("pongTimer");
      this.pongTimer = this.deps.setTimer(() => this.giveUp(port, "pong_timeout"), TIMING.pongTimeoutMs);
      this.pingTimer = this.deps.setTimer(tick, TIMING.pingIntervalMs);
    };
    this.pingTimer = this.deps.setTimer(tick, TIMING.pingIntervalMs);
  }

  private closePort(): void {
    const port = this.port;
    this.port = null;
    this.clearTimers();
    port?.disconnect();
    this.failAllPending("disconnected");
    this.app = null;
    this.appLinkId = null;
  }

  private hello() {
    return hello(this.deps.extensionVersion, this.deps.browser);
  }

  private post(message: object): boolean {
    if (!this.port) return false;
    try {
      this.port.postMessage(message);
      return true;
    } catch (error) {
      this.deps.log("falha ao enviar à ponte", error);
      return false;
    }
  }

  // ── vincular ─────────────────────────────────────────────────────────────

  async link(tab: { id: number; url?: string | undefined; title?: string | undefined }): Promise<LinkResult> {
    const code = tab.url ? meetingCodeFromURL(tab.url) : null;
    if (!code) return this.fail("not_meet");
    if (this.links.has(tab.id)) return { ok: true };
    if (!(await this.deps.hasMeetPermission())) return this.fail("no_permission");

    if (this.bridge === "app_closed") return this.fail("app_closed");
    if (this.bridge === "disconnected" || this.bridge === "unavailable") return this.fail("disconnected");
    if (this.bridge !== "connected" || !this.port) return this.fail("bridge_not_ready");
    if (this.app !== "recording" && this.app !== "paused") return this.fail("no_session");

    return this.requestLink("click", tab.id, code, tab.title);
  }

  private requestLink(origin: "click" | "auto", tabId: number, meetingCode: string, meetingTitle: string | undefined): Promise<LinkResult> {
    const linkId = this.deps.uuid();
    return new Promise<LinkResult>((resolve) => {
      const timer = this.deps.setTimer(() => this.settle(linkId, this.fail("timeout")), TIMING.linkAckTimeoutMs);
      this.pending.set(linkId, { tabId, meetingCode, origin, timer, resolve });
      this.post(linkRequest({ linkId, tabId, meetingCode, meetingTitle, observedAt: this.deps.now() }));
    });
  }

  // ── vincular sozinho ─────────────────────────────────────────────────────

  async setAutoLink(enabled: boolean): Promise<void> {
    this.autoLinkEnabled = enabled;
    this.emit();
    await this.deps.autoLinkPreference.save(enabled);
    await this.autoLink();
  }

  /**
   * Vincula a aba da reunião quando a gravação em curso tira o áudio deste navegador e há uma aba sem dúvida a escolher.
   * Pode ser chamada a qualquer sinal de mudança (`status` do app, preferência, `tabChanged`): fora dessas condições,
   * não faz nada. Resolve depois de enviar o pedido, sem esperar o `link.ack`.
   */
  async autoLink(): Promise<void> {
    if (this.autoLinkRunning) {
      this.autoLinkAgain = true; // as abas ou o app podem ter mudado desde a consulta em curso
      return;
    }
    this.autoLinkRunning = true;
    try {
      do {
        this.autoLinkAgain = false;
        await this.tryAutoLink();
      } while (this.autoLinkAgain);
    } catch (error) {
      this.deps.log("falha no vínculo automático", error);
    } finally {
      this.autoLinkRunning = false;
    }
  }

  private async tryAutoLink(): Promise<void> {
    if (!this.mayAutoLink()) return;
    const choice = pickMeetingTab(await this.deps.meetTabs());
    // Sem a permissão do site, quem a pede é o clique no popup: fora de um gesto o navegador não pergunta.
    if (!choice || !(await this.deps.hasMeetPermission()) || !this.mayAutoLink()) return;
    void this.requestLink("auto", choice.tab.id, choice.meetingCode, choice.tab.title);
  }

  private mayAutoLink(): boolean {
    return (
      this.autoLinkEnabled &&
      this.bridge === "connected" &&
      this.port !== null &&
      this.app === "recording" &&
      this.sourceBrowser === this.deps.browser &&
      this.appSessionId !== null &&
      this.appSessionId !== this.autoLinkSkipped &&
      this.appLinkId === null &&
      this.links.size === 0 &&
      this.pending.size === 0
    );
  }

  unlink(tabId: number, reason: LinkCloseReason = "user"): void {
    const record = this.links.get(tabId);
    if (!record) return;
    if (reason === "user") this.autoLinkSkipped = record.sessionId; // a escolha vale até o fim da sessão
    this.queueClose(record.linkId, reason);
    this.dropLocal(tabId);
  }

  tabRemoved(tabId: number): void {
    this.unlink(tabId, "tab_closed");
    if (this.namesObserver.delete(tabId)) this.persist();
  }

  /** A aba mudou de endereço. Outra reunião, ou fora do Meet, encerra; recarregar a mesma reunião não. */
  tabNavigated(tabId: number, url: string): void {
    const record = this.links.get(tabId);
    if (record && meetingCodeFromURL(url) !== record.meetingCode) this.unlink(tabId, "navigated");
  }

  /** O script de conteúdo da aba acordou (primeira carga ou recarga). */
  contentReady(tabId: number, info: { url: string; namesObserver: boolean }): void {
    if (info.namesObserver !== this.namesObserver.has(tabId)) {
      if (info.namesObserver) this.namesObserver.add(tabId);
      else this.namesObserver.delete(tabId);
      this.persist();
    }
    const record = this.links.get(tabId);
    if (record) {
      if (meetingCodeFromURL(info.url) !== record.meetingCode) {
        this.unlink(tabId, "navigated");
      } else {
        this.deps.setBadge(tabId, true); // o navegador zera o selo de uma aba que carrega de novo
        this.deps.notifyContent(tabId, { type: "observe.start", collect: record.collect, captionText: record.captionText });
      }
    }
    this.emit();
    void this.tabChanged(info.url); // uma reunião aberta com a gravação já em curso
  }

  /**
   * Uma aba mudou: carregou, trocou de endereço (o Meet troca de página sem recarregar), começou ou parou de tocar som.
   * Só uma aba numa reunião pode decidir o vínculo automático: fechar a aba vinculada, ou sair da reunião nela, encerra
   * o vínculo sem passar na hora para outra.
   */
  async tabChanged(url: string | undefined): Promise<void> {
    if (url && meetingCodeFromURL(url)) await this.autoLink();
  }

  // ── sinais (o ticket 13 produz; aqui só o envio) ─────────────────────────

  /** Envia um sinal da aba vinculada. `false` quando não pode: sem vínculo, coleta suspensa, ponte caída ou nome inválido. */
  sendSignal(tabId: number, draft: SignalDraft): boolean {
    const record = this.links.get(tabId);
    if (!record || !record.collect || this.bridge !== "connected" || !this.port) return false;

    let clean: SignalDraft;
    if (draft.kind === "participants") {
      const names = draft.names.map(normalizeName).filter((n): n is string => n !== null).slice(0, 100);
      clean = { kind: "participants", names, observedAt: draft.observedAt };
    } else {
      const name = normalizeName(draft.name);
      if (name === null) return false;
      if (draft.kind === "speaking") {
        clean = { kind: "speaking", name, state: draft.state, observedAt: draft.observedAt };
      } else {
        const text = record.captionText && draft.text ? clipCaptionText(draft.text) : "";
        clean = { kind: "caption", name, ...(text ? { text } : {}), observedAt: draft.observedAt };
      }
    }

    const seq = this.nextSeq();
    if (!this.post(signal({ linkId: record.linkId, sessionId: record.sessionId, seq }, clean))) return false;
    record.signalsSent += 1;
    if (clean.kind !== "participants") record.lastNameSignalAt = this.deps.now();
    this.persistSoon();
    this.emit();
    return true;
  }

  private nextSeq(): number {
    this.seq += 1;
    if (this.seq > this.seqCeiling) {
      this.seqCeiling = this.seq + TIMING.seqBlock - 1;
      this.persist();
    }
    return this.seq;
  }

  // ── respostas do app ─────────────────────────────────────────────────────

  private onAck(message: Extract<FromApp, { type: "link.ack" }>): void {
    const pending = this.pending.get(message.linkId);
    if (!pending) return;
    for (const tabId of [...this.links.keys()]) if (tabId !== pending.tabId) this.dropLocal(tabId);

    const previous = this.links.get(pending.tabId);
    const record: LinkRecord = {
      tabId: pending.tabId,
      linkId: message.linkId,
      meetingCode: pending.meetingCode,
      sessionId: message.sessionId,
      collect: message.collect,
      captionText: message.captionText,
      linkedAt: previous?.linkedAt ?? this.deps.now(),
      signalsSent: previous?.signalsSent ?? 0,
      lastNameSignalAt: previous?.lastNameSignalAt ?? null,
    };
    this.links.set(record.tabId, record);
    this.appLinkId = record.linkId;
    this.lastFailure = null;
    if (pending.origin === "click") this.autoLinkSkipped = null; // quem vincula de novo à mão retoma o automático
    this.deps.setBadge(record.tabId, true);
    this.deps.notifyContent(record.tabId, { type: "observe.start", collect: record.collect, captionText: record.captionText });
    this.persist();
    this.settle(message.linkId, { ok: true });
    this.emit();
  }

  private onReject(message: Extract<FromApp, { type: "link.reject" }>): void {
    this.lastFailure = message.reason;
    const targets = message.linkId === null ? [...this.pending.keys()] : this.pending.has(message.linkId) ? [message.linkId] : [];
    for (const linkId of targets) {
      const pending = this.pending.get(linkId);
      if (pending?.origin === "resume") this.dropLocal(pending.tabId); // a retomada foi recusada: o vínculo acabou
      this.settle(linkId, { ok: false, reason: message.reason });
    }
    this.emit();
  }

  private settle(linkId: string, result: LinkResult): void {
    const pending = this.pending.get(linkId);
    if (!pending) return;
    this.pending.delete(linkId);
    this.deps.clearTimer(pending.timer);
    pending.resolve(result);
  }

  private failAllPending(reason: LinkFailure): void {
    for (const linkId of [...this.pending.keys()]) {
      const resume = this.pending.get(linkId)?.origin === "resume";
      this.settle(linkId, resume ? { ok: false, reason } : this.fail(reason));
    }
  }

  private fail(reason: LinkFailure): LinkResult {
    this.lastFailure = reason;
    this.emit();
    return { ok: false, reason };
  }

  // ── retomada ─────────────────────────────────────────────────────────────

  /** Confere os vínculos guardados com o que o app diz agora. */
  private reconcile(status: Extract<FromApp, { type: "status" }>): void {
    const active = status.app === "recording" || status.app === "paused";
    for (const record of [...this.links.values()]) {
      if (!active || status.sessionId !== record.sessionId) {
        this.dropLocal(record.tabId); // a sessão do vínculo acabou
      } else if (status.linkId === record.linkId) {
        this.setCollect(record, status.app === "recording");
      } else if (status.linkId === null) {
        if (![...this.pending.values()].some((p) => p.tabId === record.tabId)) this.resume(record);
      } else {
        this.autoLinkSkipped = record.sessionId;
        this.dropLocal(record.tabId); // o app passou para outro vínculo
      }
    }
  }

  /** O app perdeu o vínculo (a ponte reiniciou, por exemplo): repete o pedido com o mesmo `linkId`. */
  private resume(record: LinkRecord): void {
    const timer = this.deps.setTimer(() => this.settle(record.linkId, { ok: false, reason: "timeout" }), TIMING.linkAckTimeoutMs);
    this.pending.set(record.linkId, { tabId: record.tabId, meetingCode: record.meetingCode, origin: "resume", timer, resolve: () => undefined });
    this.post(linkRequest({ linkId: record.linkId, tabId: record.tabId, meetingCode: record.meetingCode, observedAt: this.deps.now() }));
  }

  private async restore(): Promise<void> {
    const saved = await this.deps.storage.load();
    if (!saved) return;
    this.seqCeiling = saved.seqCeiling ?? 0;
    this.seq = this.seqCeiling;
    this.autoLinkSkipped = saved.autoLinkSkipped ?? null;
    for (const tabId of saved.namesObservers ?? []) this.namesObserver.add(tabId);
    for (const record of Object.values(saved.links ?? {})) {
      const tab = await this.deps.getTab(record.tabId);
      const code = tab?.url ? meetingCodeFromURL(tab.url) : null;
      if (!tab) {
        this.pendingCloses.push({ linkId: record.linkId, reason: "tab_closed" });
      } else if (code !== record.meetingCode) {
        this.pendingCloses.push({ linkId: record.linkId, reason: "navigated" });
      } else {
        this.links.set(record.tabId, { ...record });
        this.deps.setBadge(record.tabId, true);
      }
    }
    if (this.pendingCloses.length > 0) this.persist();
  }

  // ── detalhes ─────────────────────────────────────────────────────────────

  private setCollect(record: LinkRecord, enabled: boolean): void {
    if (record.collect === enabled) return;
    record.collect = enabled;
    this.deps.notifyContent(record.tabId, { type: "observe.collect", enabled });
    this.persist();
    this.emit();
  }

  private dropLocal(tabId: number): void {
    const record = this.links.get(tabId);
    if (!record || !this.links.delete(tabId)) return;
    if (this.appLinkId === record.linkId) this.appLinkId = null; // o próximo status confirma; até lá, o vínculo não é "de outra aba"
    this.namesObserver.delete(tabId);
    this.deps.setBadge(tabId, false);
    this.deps.notifyContent(tabId, { type: "observe.stop" });
    this.persist();
    this.emit();
  }

  private queueClose(linkId: string, reason: LinkCloseReason): void {
    if (this.bridge === "connected" && this.post(linkClose(linkId, reason))) return;
    this.pendingCloses.push({ linkId, reason });
  }

  private flushPendingCloses(): void {
    for (const { linkId, reason } of this.pendingCloses.splice(0)) this.post(linkClose(linkId, reason));
  }

  private persist(): void {
    this.clear("persistTimer");
    const links: Record<string, LinkRecord> = {};
    for (const [tabId, record] of this.links) links[String(tabId)] = { ...record };
    const saved: Persisted = { links, seqCeiling: this.seqCeiling, autoLinkSkipped: this.autoLinkSkipped, namesObservers: [...this.namesObserver] };
    this.deps.storage.save(saved).catch((error) => this.deps.log("falha ao guardar o vínculo", error));
  }

  private persistSoon(): void {
    if (this.persistTimer) return;
    this.persistTimer = this.deps.setTimer(() => {
      this.persistTimer = null;
      this.persist();
    }, TIMING.persistDelayMs);
  }

  private emit(): void {
    for (const listener of this.listeners) listener();
  }

  private clear(name: "helloTimer" | "pingTimer" | "pongTimer" | "reconnectTimer" | "appClosedTimer" | "persistTimer"): void {
    const handle = this[name];
    if (handle !== null) this.deps.clearTimer(handle);
    this[name] = null;
  }

  private clearTimers(): void {
    for (const name of ["helloTimer", "pingTimer", "pongTimer", "appClosedTimer"] as const) this.clear(name);
  }
}
