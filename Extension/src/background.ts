// Background (event page): liga a máquina de estados do vínculo (src/link/controller.ts) às APIs do Firefox.
// Os listeners são registrados na hora, como o Firefox exige de uma event page; o controlador sobe em seguida.

import { LinkController, type ControllerDeps, type NativePort, type Persisted, type ToContent } from "./link/controller";
import { isFromContent, isFromPopup, parseSignalDraft, type Broadcast } from "./messages";

const MEET_ORIGINS = ["https://meet.google.com/*"];
const STORAGE_KEY = "timbro.links";
const AUTO_LINK_KEY = "timbro.autoLink";
const BADGE = "●";

const deps: ControllerDeps = {
  extensionVersion: browser.runtime.getManifest().version,
  now: () => Date.now(),
  setTimer: (callback, ms) => setTimeout(callback, ms),
  clearTimer: (handle) => clearTimeout(handle as ReturnType<typeof setTimeout>),
  uuid: () => crypto.randomUUID(),
  connectNative: (name) => browser.runtime.connectNative(name) as unknown as NativePort,
  storage: {
    // storage.session: some quando o navegador fecha, e os ids das abas também mudam. Nada de reunião vai para o disco.
    load: async () => ((await browser.storage.session.get(STORAGE_KEY))[STORAGE_KEY] as Persisted | undefined),
    save: (value) => browser.storage.session.set({ [STORAGE_KEY]: value }),
  },
  hasMeetPermission: () => browser.permissions.contains({ origins: MEET_ORIGINS }),
  getTab: (tabId) => browser.tabs.get(tabId).then((tab) => ({ url: tab.url }), () => null),
  meetTabs: async () =>
    (await browser.tabs.query({ url: MEET_ORIGINS })).flatMap((tab) =>
      tab.id === undefined ? [] : [{ id: tab.id, url: tab.url, title: tab.title, audible: tab.audible, discarded: tab.discarded }],
    ),
  autoLinkPreference: {
    // storage.local: a escolha vale depois de reiniciar o navegador.
    load: async () => (await browser.storage.local.get(AUTO_LINK_KEY))[AUTO_LINK_KEY] as boolean | undefined,
    save: (value) => browser.storage.local.set({ [AUTO_LINK_KEY]: value }),
  },
  notifyContent: (tabId, message: ToContent) => void browser.tabs.sendMessage(tabId, message).catch(() => undefined),
  setBadge: (tabId, on) => {
    // O selo é só um ponto: aba vinculada. Branco sobre grafite, legível em barra clara e escura.
    void browser.action.setBadgeBackgroundColor({ tabId, color: "#151515" }).catch(() => undefined);
    void browser.action.setBadgeTextColor({ tabId, color: "#FFFFFF" }).catch(() => undefined);
    void browser.action.setBadgeText({ tabId, text: on ? BADGE : "" }).catch(() => undefined);
  },
  // Nomes, legendas e caminhos são dados privados: nada deles passa por aqui, só o que a máquina de estados decidiu.
  log: (message, ...details) => console.debug(`[timbro] ${message}`, ...details),
};

const controller = new LinkController(deps);
const ready = controller.start();

// Avisa o popup aberto de que algo mudou. Junta rajadas (os sinais de nome chegam em série).
let broadcastTimer: ReturnType<typeof setTimeout> | null = null;
controller.onChange(() => {
  if (broadcastTimer) return;
  broadcastTimer = setTimeout(() => {
    broadcastTimer = null;
    const message: Broadcast = { type: "state.changed" };
    void browser.runtime.sendMessage(message).catch(() => undefined); // sem popup aberto não há quem receba
  }, 100);
});

browser.runtime.onMessage.addListener((message: unknown, sender) => {
  if (isFromPopup(message)) {
    return ready.then(async () => {
      switch (message.type) {
        case "popup.state":
          return controller.snapshot(message.tabId);
        case "popup.link": {
          const tab = await browser.tabs.get(message.tabId);
          return controller.link({ id: message.tabId, url: tab.url, title: tab.title });
        }
        case "popup.unlink":
          controller.unlink(message.tabId);
          return { ok: true };
        case "popup.reconnect":
          controller.reconnect();
          return { ok: true };
        case "popup.setAutoLink":
          await controller.setAutoLink(message.enabled === true);
          return { ok: true };
      }
    });
  }
  if (isFromContent(message) && sender.tab?.id !== undefined) {
    const tabId = sender.tab.id;
    if (message.type === "content.signal") {
      const draft = parseSignalDraft(message.draft);
      // `sendSignal` recusa o que não pode seguir: aba sem vínculo, coleta suspensa, ponte caída.
      if (draft) void ready.then(() => controller.sendSignal(tabId, draft));
      return undefined;
    }
    return ready.then(() => controller.contentReady(tabId, { url: message.url, namesObserver: message.namesObserver }));
  }
  return undefined;
});

browser.tabs.onRemoved.addListener((tabId) => {
  void ready.then(() => controller.tabRemoved(tabId));
});

// Navegar: outra reunião, ou qualquer página fora do Meet, encerra o vínculo. O Firefox esconde a URL de abas fora das
// permissões da extensão, e uma URL escondida (undefined) quer dizer "saiu do Meet". Recarregar a mesma reunião não encerra.
// Um endereço novo (o Meet troca de página sem recarregar) ou uma aba que começa ou para de tocar som podem decidir o
// vínculo automático.
browser.tabs.onUpdated.addListener((tabId, changeInfo, updated) => {
  const navigated = changeInfo.url !== undefined || changeInfo.status === "loading";
  if (!navigated && changeInfo.audible === undefined) return;
  void ready.then(async () => {
    if (navigated && controller.isLinked(tabId)) {
      const tab = await browser.tabs.get(tabId).catch(() => null);
      if (tab) controller.tabNavigated(tabId, tab.url ?? "");
    }
    if (changeInfo.url !== undefined || changeInfo.audible !== undefined) await controller.tabChanged(updated.url);
  });
});
