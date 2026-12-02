import type { Broadcast, FromPopup, PopupReplies } from "./messages";
import { startPopup, type PopupApi } from "./popup/app";

const MEET_ORIGINS = ["https://meet.google.com/*"];

const send = <K extends FromPopup["type"]>(message: Extract<FromPopup, { type: K }>) =>
  browser.runtime.sendMessage(message) as Promise<PopupReplies[K]>;

const api: PopupApi = {
  async targetTab() {
    // `popup.html?tab=ID` abre o popup numa aba comum e descreve a aba ID. Só os testes automáticos usam.
    const forced = Number(new URLSearchParams(location.search).get("tab"));
    const tab = Number.isInteger(forced) && forced > 0 ? await browser.tabs.get(forced) : (await browser.tabs.query({ active: true, currentWindow: true }))[0];
    return tab?.id === undefined ? null : { id: tab.id, url: tab.url };
  },
  state: (tabId) => send<"popup.state">({ type: "popup.state", tabId }),
  link: (tabId) => send<"popup.link">({ type: "popup.link", tabId }),
  unlink: async (tabId) => void (await send<"popup.unlink">({ type: "popup.unlink", tabId })),
  reconnect: async () => void (await send<"popup.reconnect">({ type: "popup.reconnect" })),
  setAutoLink: async (enabled) => void (await send<"popup.setAutoLink">({ type: "popup.setAutoLink", enabled })),
  requestMeetPermission: () => browser.permissions.request({ origins: MEET_ORIGINS }),
  onChanged: (listener) =>
    browser.runtime.onMessage.addListener((message: Broadcast) => {
      if (message?.type === "state.changed") listener();
    }),
};

void startPopup(document, api);
