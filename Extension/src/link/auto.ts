// A escolha da aba do vínculo automático (especificação, 8.5). Função pura: o controlador decide *quando* vincular.

import { meetingCodeFromURL } from "../meet-url";

/** O que a extensão sabe de uma aba aberta no Meet. */
export interface MeetTab {
  id: number;
  url?: string | undefined;
  title?: string | undefined;
  /** A aba está tocando som. */
  audible?: boolean | undefined;
  /** Descarregada pelo navegador: não há página nem reunião nela. */
  discarded?: boolean | undefined;
}

/**
 * A aba de reunião que o vínculo automático deve pegar: a única que houver, ou, com várias, a única que está tocando
 * som. `null` quando não há como decidir; aí o popup segue pedindo o clique.
 */
export function pickMeetingTab(tabs: MeetTab[]): { tab: MeetTab; meetingCode: string } | null {
  const meetings = tabs.flatMap((tab) => {
    const meetingCode = tab.url && !tab.discarded ? meetingCodeFromURL(tab.url) : null;
    return meetingCode ? [{ tab, meetingCode }] : [];
  });
  const choices = meetings.length > 1 ? meetings.filter(({ tab }) => tab.audible === true) : meetings;
  return choices.length === 1 ? choices[0]! : null;
}
