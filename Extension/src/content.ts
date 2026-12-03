import type { ToContent } from "./link/controller";
import { createNamesObserver } from "./content/names-observer";
import { startShell } from "./content/shell";
import type { FromContent } from "./messages";
import { api } from "./platform";

// Inerte até o background mandar `observe.start`, o que só acontece com a aba vinculada (D8).
const observer = createNamesObserver({ doc: document, emit: (draft) => send({ type: "content.signal", draft }) });

function send(message: FromContent): void {
  try {
    void api.runtime.sendMessage(message).catch(() => undefined);
  } catch {
    // A extensão foi recarregada e esta cópia ficou órfã na aba (no Chrome, `sendMessage` passa a lançar): ela para de ler a
    // página. A cópia nova entra quando a aba for recarregada.
    observer.stop();
  }
}

const shell = startShell({ url: location.href, send, observer });

api.runtime.onMessage.addListener((message: unknown) => {
  shell.handle(message as ToContent);
});
