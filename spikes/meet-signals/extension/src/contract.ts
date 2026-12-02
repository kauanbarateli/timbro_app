// Mensagens do contrato v1 (Protocol/timbro-bridge.v1.schema.json), montadas do lado da extensão.
// Nada aqui fala com o navegador: é o que os testes conferem contra o esquema.

export const PROTOCOL_VERSION = 1 as const;
export const HOST_NAME = 'com.kauanbarateli.timbro.spike';

export type SignalKind = 'speaking' | 'caption' | 'participants';

/** Campos só da prova, sob a chave `x`. O esquema v1 não os aceita; os testes os removem antes de validar. */
export interface SpikeExtras {
  /** Qual estratégia do adaptador produziu o sinal (ex.: "flip:div.abc", "featured", "caption:avatar"). */
  src?: string;
  /** Hash curto do identificador do bloco do participante, para distinguir homônimos (B6). */
  pid?: string;
  /** O bloco é o da própria pessoa (Meet mostra "Você"). */
  self?: boolean;
  /** document.visibilityState no momento do envio (B8). */
  vis?: string;
  /** No texto de legenda: true quando é o texto inteiro do bloco, false quando só o acréscimo. */
  full?: boolean;
  [chave: string]: unknown;
}

export type SignalDraft =
  | { kind: 'speaking'; name: string; state: 'start' | 'end'; observedAt: number; x?: SpikeExtras }
  | { kind: 'caption'; name: string; text?: string; observedAt: number; x?: SpikeExtras }
  | { kind: 'participants'; names: string[]; observedAt: number; x?: SpikeExtras };

export interface LinkContext {
  linkId: string;
  sessionId: string;
  seq: number;
}

export type CloseReason = 'tab_closed' | 'navigated' | 'user';

export const hello = (extensionVersion: string) =>
  ({ v: PROTOCOL_VERSION, type: 'hello', browser: 'firefox', extensionVersion }) as const;

export const ping = () => ({ v: PROTOCOL_VERSION, type: 'ping' }) as const;

export function linkRequest(args: { linkId: string; tabId: number; meetingCode: string; meetingTitle?: string; observedAt: number }) {
  const { meetingTitle, ...resto } = args;
  const titulo = meetingTitle === undefined ? undefined : clip(meetingTitle.trim(), 200);
  return { v: PROTOCOL_VERSION, type: 'link.request', ...resto, ...(titulo ? { meetingTitle: titulo } : {}) } as const;
}

export const linkClose = (linkId: string, reason: CloseReason) =>
  ({ v: PROTOCOL_VERSION, type: 'link.close', linkId, reason }) as const;

export function signal(context: LinkContext, draft: SignalDraft) {
  return { v: PROTOCOL_VERSION, type: 'signal', linkId: context.linkId, sessionId: context.sessionId, seq: context.seq, ...draft };
}

/** Eventos de diagnóstico da prova. Fora do contrato v1: o host de prova só os registra. */
export const diag = (event: string, dados: Record<string, unknown> = {}) =>
  ({ v: PROTOCOL_VERSION, type: 'diag', event, at: Date.now(), ...dados }) as const;

// ── normalização no remetente (Protocol/README.md, P1 e P4) ─────────────────

const CONTROLE = /[\u0000-\u001f\u007f-\u009f]/gu;

/** Pontos de código, não unidades UTF-16. */
export const codePoints = (texto: string): string[] => [...texto];

export function clip(texto: string, maximo: number): string {
  const pontos = codePoints(texto);
  return pontos.length <= maximo ? texto : pontos.slice(0, maximo).join('');
}

/** Colapsa espaços, tira controle e espaço das pontas. Nulo se sobrar menos de 1 ou mais de 100 pontos de código. */
export function normalizeName(bruto: string | null | undefined): string | null {
  if (typeof bruto !== 'string') return null;
  const limpo = bruto.replace(/\s+/gu, ' ').replace(CONTROLE, '').trim();
  const tamanho = codePoints(limpo).length;
  return tamanho >= 1 && tamanho <= 100 ? limpo : null;
}

export const clipCaptionText = (texto: string): string => clip(texto.replace(CONTROLE, ' ').trim(), 500);
