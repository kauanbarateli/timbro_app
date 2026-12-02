// Casca do script de conteúdo. Fica inerte até o background mandar `observe.start`, que só acontece depois de a
// aba estar vinculada. Os observadores de nome (speaking, caption, participants) são do ticket 13: entram aqui por
// `deps.observer`, sem mudar o resto.

import type { ToContent } from "../link/controller";
import type { FromContent } from "../messages";

export interface NamesObserver {
  start(options: { collect: boolean; captionText: boolean }): void;
  stop(): void;
  setCollect(enabled: boolean): void;
}

export interface ShellDeps {
  url: string;
  send(message: FromContent): void;
  /** Ticket 13. Sem observador, a página não é lida de nenhuma forma. */
  observer?: NamesObserver;
}

export interface Shell {
  handle(message: ToContent): void;
}

export function startShell(deps: ShellDeps): Shell {
  deps.send({ type: "content.ready", url: deps.url, namesObserver: deps.observer !== undefined });
  return {
    handle(message) {
      const observer = deps.observer;
      if (!observer) return;
      switch (message.type) {
        case "observe.start":
          return observer.start({ collect: message.collect, captionText: message.captionText });
        case "observe.stop":
          return observer.stop();
        case "observe.collect":
          return observer.setCollect(message.enabled);
      }
    },
  };
}
