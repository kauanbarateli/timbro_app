// Estados do popup (especificação, 8.5), derivados do que o background sabe. Função pura, testada.

import type { PopupSnapshot } from './messages';

export type PopupStateId =
  | 'fora-do-meet'
  | 'ponte-indisponivel'
  | 'app-fechado'
  | 'conectando'
  | 'desconectado'
  | 'sem-gravacao'
  | 'pronto'
  | 'vinculada'
  | 'vinculada-em-outra-aba'
  | 'pausado'
  | 'sem-sinal-de-nomes';

export interface PopupView {
  id: PopupStateId;
  text: string;
  canLink: boolean;
  canUnlink: boolean;
}

export const MEET_URL = /^https:\/\/meet\.google\.com\/([a-z]{3}-[a-z]{4}-[a-z]{3})(?:[/?#]|$)/u;
const SEM_SINAL_APOS_MS = 60_000;

export function meetingCodeOf(url: string | undefined): string | null {
  return url?.match(MEET_URL)?.[1] ?? null;
}

export function derivePopupView(estado: PopupSnapshot, url: string | undefined): PopupView {
  const visao = (id: PopupStateId, text: string, canLink = false, canUnlink = false): PopupView => ({ id, text, canLink, canUnlink });
  if (!meetingCodeOf(url)) return visao('fora-do-meet', 'Abra uma reunião do Meet.');
  if (estado.bridge === 'unavailable') return visao('ponte-indisponivel', 'Instale a ponte em Timbro › Configurações › Integrações.');
  if (estado.bridge === 'app_closed') return visao('app-fechado', 'Abra o Timbro.');
  // Sem resposta do host ainda: nada de "Pronto". A ponte pode estar presa (ex.: binário numa pasta que o macOS protege).
  if (estado.bridge === 'connecting') return visao('conectando', 'Conectando à ponte…', false, estado.link !== null);
  if (estado.bridge === 'disconnected' || estado.bridge === 'idle') return visao('desconectado', 'Ponte desconectada. Toque em Reconectar.', false, estado.link !== null);

  const link = estado.link;
  if (link) {
    if (!link.collect) return visao('pausado', 'Gravação pausada. Sinais suspensos.', false, true);
    const semNomes = estado.now - (link.lastNameSignalAt ?? link.linkedAt) > SEM_SINAL_APOS_MS;
    if (semNomes) return visao('sem-sinal-de-nomes', 'Sem sinal de nomes. Ative as legendas do Meet para melhorar as sugestões.', false, true);
    return visao('vinculada', `Vinculada à gravação · ${link.signalsSent} sinais enviados`, false, true);
  }
  if (estado.appStatus === 'idle' || estado.lastReject === 'no_session') return visao('sem-gravacao', 'Inicie a gravação no Timbro para vincular.');
  if (estado.linkedElsewhere) return visao('vinculada-em-outra-aba', 'Vinculada em outra aba.', true);
  return visao('pronto', 'Pronto para vincular.', true);
}
