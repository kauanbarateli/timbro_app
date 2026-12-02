import type { ToContent } from "./link/controller";
import { startShell } from "./content/shell";

const shell = startShell({
  url: location.href,
  send: (message) => void browser.runtime.sendMessage(message).catch(() => undefined),
});

browser.runtime.onMessage.addListener((message: ToContent) => {
  shell.handle(message);
});
