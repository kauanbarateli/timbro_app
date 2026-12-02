// Mensagens internas da extensão: popup e script de conteúdo falam com o background por `runtime.sendMessage`.
// (A ponte com o app, com o contrato v1, fica em src/protocol/.)

import type { LinkResult, PopupSnapshot } from "./link/types";

export type FromPopup =
  | { type: "popup.state"; tabId: number }
  | { type: "popup.link"; tabId: number }
  | { type: "popup.unlink"; tabId: number }
  | { type: "popup.reconnect" };

export type FromContent = { type: "content.ready"; url: string; namesObserver: boolean };

/** O background avisa o popup aberto de que algo mudou. Sem popup aberto ninguém recebe, e tudo bem. */
export type Broadcast = { type: "state.changed" };

export interface PopupReplies {
  "popup.state": PopupSnapshot;
  "popup.link": LinkResult;
  "popup.unlink": { ok: true };
  "popup.reconnect": { ok: true };
}

export const isFromPopup = (value: unknown): value is FromPopup =>
  typeof value === "object" && value !== null && typeof (value as { type?: unknown }).type === "string" && (value as { type: string }).type.startsWith("popup.");

export const isFromContent = (value: unknown): value is FromContent =>
  typeof value === "object" && value !== null && (value as { type?: unknown }).type === "content.ready";
