import type { ToContent } from "./link/controller";
import { createNamesObserver } from "./content/names-observer";
import { startShell } from "./content/shell";
import type { FromContent } from "./messages";

const send = (message: FromContent): void => void browser.runtime.sendMessage(message).catch(() => undefined);

const shell = startShell({
  url: location.href,
  send,
  // Inerte até o background mandar `observe.start`, o que só acontece com a aba vinculada (D8).
  observer: createNamesObserver({ doc: document, emit: (draft) => send({ type: "content.signal", draft }) }),
});

browser.runtime.onMessage.addListener((message: ToContent) => {
  shell.handle(message);
});
