// Mensagens internas da extensão: popup e script de conteúdo falam com o background por `runtime.sendMessage`.
// (A ponte com o app, com o contrato v1, fica em src/protocol/.)

import type { LinkResult, PopupSnapshot } from "./link/types";
import { clip, normalizeName, type SignalDraft } from "./protocol/messages";

export type FromPopup =
  | { type: "popup.state"; tabId: number }
  | { type: "popup.link"; tabId: number }
  | { type: "popup.unlink"; tabId: number }
  | { type: "popup.reconnect" }
  | { type: "popup.setAutoLink"; enabled: boolean };

export type FromContent =
  | { type: "content.ready"; url: string; namesObserver: boolean }
  /** Um sinal que o adaptador do Meet leu da aba. O background o numera e o envia ao app. */
  | { type: "content.signal"; draft: SignalDraft };

/** O background avisa o popup aberto de que algo mudou. Sem popup aberto ninguém recebe, e tudo bem. */
export type Broadcast = { type: "state.changed" };

export interface PopupReplies {
  "popup.state": PopupSnapshot;
  "popup.link": LinkResult;
  "popup.unlink": { ok: true };
  "popup.reconnect": { ok: true };
  "popup.setAutoLink": { ok: true };
}

export const isFromPopup = (value: unknown): value is FromPopup =>
  typeof value === "object" && value !== null && typeof (value as { type?: unknown }).type === "string" && (value as { type: string }).type.startsWith("popup.");

const isRecord = (value: unknown): value is Record<string, unknown> => typeof value === "object" && value !== null && !Array.isArray(value);

/**
 * Confere um sinal vindo do script de conteúdo, que roda dentro da página do Meet e não merece confiança cega.
 * Devolve só os campos do contrato, com texto e nomes já dentro dos limites, ou `null` para qualquer outra coisa.
 */
export function parseSignalDraft(value: unknown): SignalDraft | null {
  if (!isRecord(value) || !Number.isSafeInteger(value.observedAt) || (value.observedAt as number) < 0) return null;
  const observedAt = value.observedAt as number;
  switch (value.kind) {
    case "speaking": {
      const name = typeof value.name === "string" ? normalizeName(value.name) : null;
      if (name === null || (value.state !== "start" && value.state !== "end")) return null;
      return { kind: "speaking", name, state: value.state, observedAt };
    }
    case "caption": {
      const name = typeof value.name === "string" ? normalizeName(value.name) : null;
      if (name === null || (value.text !== undefined && typeof value.text !== "string")) return null;
      return { kind: "caption", name, ...(value.text ? { text: clip(value.text, 500) } : {}), observedAt };
    }
    case "participants": {
      if (!Array.isArray(value.names)) return null;
      const names = value.names.filter((n): n is string => typeof n === "string").map(normalizeName).filter((n): n is string => n !== null);
      return { kind: "participants", names: names.slice(0, 100), observedAt };
    }
    default:
      return null;
  }
}

export const isFromContent = (value: unknown): value is FromContent =>
  isRecord(value) && (value.type === "content.ready" || value.type === "content.signal");
