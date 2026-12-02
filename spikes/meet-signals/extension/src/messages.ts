// Mensagens internas da extensão: popup ⇄ background ⇄ script de conteúdo. Fora do contrato da ponte.

export interface ResumeInfo {
  captionText: boolean;
  collect: boolean;
}

/** Conteúdo → background. */
export type FromContent =
  | { type: 'content.hello'; url: string; vis: string }
  | { type: 'content.signal'; draft: import('./contract').SignalDraft }
  | { type: 'content.diag'; event: string; data?: Record<string, unknown> };

/** Background → conteúdo. */
export type ToContent =
  | ({ type: 'observe.start' } & ResumeInfo)
  | { type: 'observe.stop' }
  | { type: 'observe.collect'; enabled: boolean }
  | { type: 'info.request' }
  | { type: 'snapshot.request'; extraNames: string[] }
  | { type: 'trace.start'; durationMs: number; extraNames: string[] };

/** Popup → background. */
export type FromPopup =
  | { type: 'popup.state'; tabId: number; url: string | undefined }
  | { type: 'popup.link'; tabId: number; url: string | undefined }
  | { type: 'popup.unlink'; tabId: number }
  | { type: 'popup.snapshot'; tabId: number; extraNames: string[] }
  | { type: 'popup.trace'; tabId: number; durationMs: number; extraNames: string[] }
  | { type: 'popup.reconnect' }
  | { type: 'popup.setScenario'; scenario: string }
  | { type: 'popup.setHeartbeat'; enabled: boolean };

export type BridgeState = 'idle' | 'connecting' | 'connected' | 'unavailable' | 'app_closed' | 'disconnected';

export interface LinkInfo {
  linkId: string;
  sessionId: string;
  tabId: number;
  meetingCode: string;
  collect: boolean;
  captionText: boolean;
  signalsSent: number;
  /** Instante do último sinal speaking ou caption, para o estado "Sem sinal de nomes". */
  lastNameSignalAt: number | null;
  linkedAt: number;
}

export interface PopupSnapshot {
  bridge: BridgeState;
  bridgeDetail: string | null;
  appStatus: 'idle' | 'recording' | 'paused' | 'processing' | null;
  link: LinkInfo | null;
  /** Vínculo ativo noutra aba, quando esta não está vinculada. */
  linkedElsewhere: boolean;
  scenario: string;
  heartbeat: boolean;
  lastReject: 'no_session' | 'version' | 'timeout' | null;
  now: number;
}
