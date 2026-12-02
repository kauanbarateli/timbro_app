// Contrato v1 da ponte (especificação, seção 8.2) do lado da extensão.
// Fonte única: Protocol/timbro-bridge.v1.schema.json e as fixtures de Protocol/fixtures. Os testes conferem estas
// funções contra os dois. Nada aqui fala com o navegador.

export const PROTOCOL_VERSION = 1 as const;
export const HOST_NAME = "com.kauanbarateli.timbro";

export type AppState = "idle" | "recording" | "paused" | "processing";
export type LinkRejectReason = "no_session" | "version";
export type LinkCloseReason = "tab_closed" | "navigated" | "user";
export type LinkRevokedReason = "session_ended" | "relinked_elsewhere";
export type BridgeErrorCode = "app_closed" | "frame_too_large" | "bad_frame";
export type BrowserName = "firefox" | "chrome" | "chromium";

/** O navegador desta extensão, como vai no `hello` e como volta em `status.sourceBrowser`. */
export const BROWSER = "firefox" satisfies BrowserName;

// ── da extensão para o app ──────────────────────────────────────────────────

export type SignalDraft =
  | { kind: "speaking"; name: string; state: "start" | "end"; observedAt: number }
  | { kind: "caption"; name: string; text?: string; observedAt: number }
  | { kind: "participants"; names: string[]; observedAt: number };

export interface SignalContext {
  linkId: string;
  sessionId: string;
  seq: number;
}

export const hello = (extensionVersion: string) =>
  ({ v: PROTOCOL_VERSION, type: "hello", browser: BROWSER, extensionVersion }) as const;

export const ping = () => ({ v: PROTOCOL_VERSION, type: "ping" }) as const;

export function linkRequest(args: {
  linkId: string;
  tabId: number;
  meetingCode: string;
  meetingTitle?: string | undefined;
  observedAt: number;
}) {
  const { meetingTitle, ...rest } = args;
  const title = meetingTitle === undefined ? undefined : clip(meetingTitle.trim(), 200);
  return { v: PROTOCOL_VERSION, type: "link.request", ...rest, ...(title ? { meetingTitle: title } : {}) } as const;
}

export const linkClose = (linkId: string, reason: LinkCloseReason) =>
  ({ v: PROTOCOL_VERSION, type: "link.close", linkId, reason }) as const;

export const signal = (context: SignalContext, draft: SignalDraft) =>
  ({ v: PROTOCOL_VERSION, type: "signal", ...context, ...draft }) as const;

export type FromExtension =
  | ReturnType<typeof hello>
  | ReturnType<typeof ping>
  | ReturnType<typeof linkRequest>
  | ReturnType<typeof linkClose>
  | ReturnType<typeof signal>;

// ── normalização no remetente (Protocol/README.md, P1 e P4) ─────────────────

const CONTROL = /[\u0000-\u001f\u007f-\u009f]/gu;

/** Pontos de código, não unidades UTF-16. */
export function clip(text: string, max: number): string {
  const points = [...text];
  return points.length <= max ? text : points.slice(0, max).join("");
}

/** Colapsa espaços, tira controle e espaço das pontas. Nulo se sobrar menos de 1 ou mais de 100 pontos de código. */
export function normalizeName(raw: string | null | undefined): string | null {
  if (typeof raw !== "string") return null;
  const clean = raw.replace(/\s+/gu, " ").replace(CONTROL, "").trim();
  const size = [...clean].length;
  return size >= 1 && size <= 100 ? clean : null;
}

export const clipCaptionText = (text: string): string => clip(text.replace(CONTROL, " ").trim(), 500);

// ── do app para a extensão ──────────────────────────────────────────────────

export type FromApp =
  /** `sourceBrowser`: o navegador de onde a gravação em curso tira o áudio da reunião. Ausente nos demais casos. */
  | { v: 1; type: "status"; app: AppState; sessionId: string | null; linkId: string | null; sourceBrowser?: BrowserName }
  | { v: 1; type: "link.ack"; linkId: string; sessionId: string; collect: boolean; captionText: boolean }
  | { v: 1; type: "link.reject"; linkId: string | null; reason: LinkRejectReason }
  | { v: 1; type: "collect"; linkId: string; enabled: boolean }
  | { v: 1; type: "link.revoked"; linkId: string; reason: LinkRevokedReason }
  | { v: 1; type: "pong" }
  | { v: 1; type: "bridge.error"; code: BridgeErrorCode };

const UUID = /^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$/u;
const isObject = (value: unknown): value is Record<string, unknown> =>
  typeof value === "object" && value !== null && !Array.isArray(value);
const isUUID = (value: unknown): value is string => typeof value === "string" && UUID.test(value);
const isOneOf = <T extends string>(value: unknown, options: readonly T[]): value is T =>
  typeof value === "string" && (options as readonly string[]).includes(value);

/**
 * Valida o que chega do app. Devolve `null` para qualquer coisa fora do contrato: a extensão ignora, não quebra.
 * Campos a mais são descartados, para uma versão futura do app não derrubar uma extensão antiga.
 */
export function parseFromApp(raw: unknown): FromApp | null {
  if (!isObject(raw) || raw.v !== PROTOCOL_VERSION) return null;
  switch (raw.type) {
    case "status": {
      if (!isOneOf(raw.app, ["idle", "recording", "paused", "processing"] as const)) return null;
      const sessionId = raw.sessionId === null ? null : isUUID(raw.sessionId) ? raw.sessionId : undefined;
      const linkId = raw.linkId === null ? null : isUUID(raw.linkId) ? raw.linkId : undefined;
      if (sessionId === undefined || linkId === undefined) return null;
      const source = raw.sourceBrowser;
      if (source !== undefined && !isOneOf(source, ["firefox", "chrome", "chromium"] as const)) return null;
      return { v: 1, type: "status", app: raw.app, sessionId, linkId, ...(source ? { sourceBrowser: source } : {}) };
    }
    case "link.ack":
      if (!isUUID(raw.linkId) || !isUUID(raw.sessionId) || typeof raw.collect !== "boolean" || typeof raw.captionText !== "boolean") return null;
      return { v: 1, type: "link.ack", linkId: raw.linkId, sessionId: raw.sessionId, collect: raw.collect, captionText: raw.captionText };
    case "link.reject": {
      const linkId = raw.linkId === null ? null : isUUID(raw.linkId) ? raw.linkId : undefined;
      if (linkId === undefined || !isOneOf(raw.reason, ["no_session", "version"] as const)) return null;
      return { v: 1, type: "link.reject", linkId, reason: raw.reason };
    }
    case "collect":
      if (!isUUID(raw.linkId) || typeof raw.enabled !== "boolean") return null;
      return { v: 1, type: "collect", linkId: raw.linkId, enabled: raw.enabled };
    case "link.revoked":
      if (!isUUID(raw.linkId) || !isOneOf(raw.reason, ["session_ended", "relinked_elsewhere"] as const)) return null;
      return { v: 1, type: "link.revoked", linkId: raw.linkId, reason: raw.reason };
    case "pong":
      return { v: 1, type: "pong" };
    case "bridge.error":
      if (!isOneOf(raw.code, ["app_closed", "frame_too_large", "bad_frame"] as const)) return null;
      return { v: 1, type: "bridge.error", code: raw.code };
    default:
      return null;
  }
}
