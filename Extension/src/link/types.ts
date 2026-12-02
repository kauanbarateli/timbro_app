// Tipos do vínculo e do que o popup precisa saber. Sem dependência do navegador.

import type { AppState } from "../protocol/messages";

/** Estado da ponte nativa do ponto de vista da extensão (especificação, 8.5). */
export type BridgeState =
  | "idle" // ainda não tentou
  | "connecting" // porta aberta, sem `status` do app
  | "connected"
  | "unavailable" // connectNative falhou: ponte não instalada
  | "app_closed" // a ponte respondeu app_closed
  | "disconnected"; // a porta caiu

export interface LinkRecord {
  tabId: number;
  linkId: string;
  meetingCode: string;
  sessionId: string;
  collect: boolean;
  captionText: boolean;
  linkedAt: number;
  signalsSent: number;
  /** Último `speaking` ou `caption` enviado, para o estado "Sem sinal de nomes". */
  lastNameSignalAt: number | null;
}

export type LinkFailure =
  | "not_meet"
  | "no_permission"
  | "bridge_not_ready"
  | "app_closed"
  | "disconnected"
  | "no_session"
  | "version"
  | "timeout"
  | "bridge_error";

export type LinkResult = { ok: true } | { ok: false; reason: LinkFailure };

/** O que o popup recebe do background para uma aba. */
export interface PopupSnapshot {
  bridge: BridgeState;
  bridgeDetail: string | null;
  app: AppState | null;
  /** Vínculo desta aba, se houver. */
  link: LinkRecord | null;
  /** O app tem um vínculo ativo que não é o desta aba. */
  linkedElsewhere: boolean;
  /** O observador de nomes da aba está rodando (ticket 13). Sem ele, "Sem sinal de nomes" nunca aparece. */
  namesObserver: boolean;
  /** A preferência "Vincular automaticamente" (8.5). Vem ligada. */
  autoLink: boolean;
  lastFailure: LinkFailure | null;
  now: number;
}
