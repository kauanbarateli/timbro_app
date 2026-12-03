// Estados do popup (especificação, 8.5), derivados do que o background sabe. Função pura, testada.

import type { LinkFailure, PopupSnapshot } from "../link/types";
import { meetingCodeFromURL } from "../meet-url";
import type { BrowserName } from "../protocol/messages";

export type PopupStateId =
  | "fora-do-meet"
  | "conectando"
  | "ponte-indisponivel"
  | "app-fechado"
  | "sem-gravacao"
  | "pronto"
  | "vinculada"
  | "vinculada-em-outra-aba"
  | "pausado"
  | "sem-sinal-de-nomes"
  | "desconectado";

export type PopupAction = "link" | "unlink" | "reconnect";
export type Glyph = "info" | "check" | "pause" | "loader" | "alert";

export interface PopupView {
  id: PopupStateId;
  glyph: Glyph;
  title: string;
  detail?: string;
  primary: { action: PopupAction; label: string } | null;
}

/** Sem `speaking` nem `caption` por este tempo, a aba vinculada mostra "Sem sinal de nomes". */
export const NAMES_SILENCE_MS = 60_000;

const sent = (n: number) => `${n} ${n === 1 ? "sinal enviado" : "sinais enviados"}`;

export function derivePopupView(snapshot: PopupSnapshot, url: string | undefined): PopupView {
  const view = (id: PopupStateId, glyph: Glyph, title: string, primary: PopupView["primary"] = null, detail?: string): PopupView => ({
    id,
    glyph,
    title,
    primary,
    ...(detail ? { detail } : {}),
  });
  const reconnect = { action: "reconnect", label: "Reconectar" } as const;
  const unlink = { action: "unlink", label: "Desvincular" } as const;
  const link = { action: "link", label: "Vincular esta aba" } as const;

  if (!url || !meetingCodeFromURL(url)) return view("fora-do-meet", "info", "Abra uma reunião do Meet.");

  switch (snapshot.bridge) {
    case "unavailable":
      return view("ponte-indisponivel", "alert", "Instale a ponte em Timbro › Configurações › Integrações.", reconnect);
    case "app_closed":
      return view("app-fechado", "info", "Abra o Timbro.");
    case "connecting":
    case "idle":
      return view("conectando", "loader", "Conectando à ponte…");
    case "disconnected":
      return view("desconectado", "alert", "Ponte desconectada.", reconnect);
    case "connected":
      break;
  }

  const record = snapshot.link;
  if (record) {
    if (!record.collect) return view("pausado", "pause", "Gravação pausada. Sinais suspensos.", unlink);
    const silent = snapshot.namesObserver && snapshot.now - (record.lastNameSignalAt ?? record.linkedAt) >= NAMES_SILENCE_MS;
    if (silent) {
      return view("sem-sinal-de-nomes", "alert", "Sem sinal de nomes. Ative as legendas do Meet para melhorar as sugestões.", unlink);
    }
    return view("vinculada", "check", "Vinculada à gravação", unlink, sent(record.signalsSent));
  }

  if (snapshot.app === "idle" || snapshot.app === "processing" || snapshot.lastFailure === "no_session") {
    return view("sem-gravacao", "info", "Inicie a gravação no Timbro para vincular.");
  }
  if (snapshot.linkedElsewhere) return view("vinculada-em-outra-aba", "info", "Vinculada em outra aba", link);
  return view("pronto", "info", "Pronto para vincular.", link);
}

const BROWSER_LABEL: Record<BrowserName, string> = { firefox: "Firefox", chrome: "Chrome", chromium: "Chromium" };

/** O texto sob a chave **Vincular automaticamente**, com o nome do navegador em uso. */
export const autoLinkHint = (browser: BrowserName): string => `Ao gravar o áudio do ${BROWSER_LABEL[browser]} no Timbro, vincula a aba da reunião.`;

/** Texto para quando o clique em Vincular falha por um motivo que o estado do popup não explica sozinho. */
export function failureMessage(reason: LinkFailure, browser: BrowserName): string | null {
  switch (reason) {
    case "no_permission":
      return browser === "firefox"
        ? "Permita o acesso a meet.google.com em about:addons › Timbro › Permissões."
        : "Permita o acesso a meet.google.com em chrome://extensions › Timbro › Detalhes.";
    case "version":
      return "A extensão e o Timbro estão em versões diferentes. Atualize os dois.";
    case "timeout":
      return "O Timbro não respondeu. Tente de novo.";
    case "bridge_error":
      return "A ponte recusou o pedido. Tente de novo.";
    case "not_meet":
    case "bridge_not_ready":
    case "app_closed":
    case "disconnected":
    case "no_session":
      return null;
  }
}
