// Lógica do popup: lê o estado do background, desenha, e cuida dos cliques. Tudo o que toca o navegador entra por `PopupApi`.

import type { LinkResult, PopupSnapshot } from "../link/types";
import type { BrowserName } from "../protocol/messages";
import { render } from "./render";
import { autoLinkHint, derivePopupView, failureMessage, type PopupAction } from "./view";

export interface PopupApi {
  /** Qual navegador é este: muda os textos que o citam. */
  browser: BrowserName;
  /** A aba que o popup descreve: a ativa da janela (ou a de `?tab=`, para depuração e testes automáticos). */
  targetTab(): Promise<{ id: number; url?: string | undefined } | null>;
  state(tabId: number): Promise<PopupSnapshot>;
  link(tabId: number): Promise<LinkResult>;
  unlink(tabId: number): Promise<void>;
  reconnect(): Promise<void>;
  setAutoLink(enabled: boolean): Promise<void>;
  /** Chamada logo no começo do clique, para valer como gesto do usuário. Já concedida, responde sem perguntar. */
  requestMeetPermission(): Promise<boolean>;
  onChanged(listener: () => void): void;
}

export interface PopupHandle {
  /** Redesenha com o estado de agora. */
  refresh(): Promise<void>;
}

const POLL_MS = 2_000;

export async function startPopup(doc: Document, api: PopupApi, poll: (callback: () => void, ms: number) => unknown = setInterval): Promise<PopupHandle> {
  const button = doc.getElementById("primary") as HTMLButtonElement;
  const autoLink = doc.getElementById("auto-link") as HTMLInputElement;
  (doc.getElementById("auto-link-hint") as HTMLElement).textContent = autoLinkHint(api.browser);
  const tab = await api.targetTab();
  let note: string | null = null;
  let busy = false;

  const refresh = async (): Promise<void> => {
    if (!tab) return render(doc, derivePopupView(emptySnapshot(), undefined), note);
    const snapshot = await api.state(tab.id);
    if (snapshot.link) note = null;
    render(doc, derivePopupView(snapshot, tab.url), note, snapshot.autoLink);
    button.disabled = busy;
  };

  const run = async (action: PopupAction | undefined): Promise<void> => {
    if (!tab || !action || busy) return;
    busy = true;
    button.disabled = true;
    note = null;
    try {
      if (action === "link") {
        // Primeira chamada do clique, antes de qualquer await: o navegador só pergunta durante o gesto do usuário.
        const granted = await api.requestMeetPermission();
        const result: LinkResult = granted ? await api.link(tab.id) : { ok: false, reason: "no_permission" };
        note = result.ok ? null : failureMessage(result.reason, api.browser);
      } else if (action === "unlink") {
        await api.unlink(tab.id);
      } else {
        await api.reconnect();
      }
    } finally {
      busy = false;
      await refresh();
    }
  };

  button.addEventListener("click", () => void run(button.dataset.action as PopupAction | undefined));
  autoLink.addEventListener("change", () => void api.setAutoLink(autoLink.checked).finally(refresh));
  api.onChanged(() => void refresh());
  poll(() => void refresh(), POLL_MS); // o tempo também muda o estado ("Sem sinal de nomes")
  await refresh();
  return { refresh };
}

function emptySnapshot(): PopupSnapshot {
  return { bridge: "idle", bridgeDetail: null, app: null, link: null, linkedElsewhere: false, namesObserver: false, autoLink: true, lastFailure: null, now: Date.now() };
}
