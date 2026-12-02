// O observador de nomes do script de conteúdo: liga o adaptador do Meet ao shell (shell.ts) e entrega os sinais.
// O adaptador só roda enquanto a aba está vinculada E a coleta está ligada. Com a gravação pausada (`collect: false`)
// a página nem é lida: "sinais suspensos" quer dizer isso.

import type { SignalDraft } from "../protocol/messages";
import { observeMeet, type ObserveOptions } from "./meet-adapter";
import type { NamesObserver } from "./shell";

export interface NamesObserverDeps {
  doc: Document;
  /** Entrega um sinal ao background. */
  emit(draft: SignalDraft): void;
  /** Trocável nos testes. */
  observe?: (doc: Document, onSignal: (draft: SignalDraft) => void, options: ObserveOptions) => () => void;
}

export function createNamesObserver(deps: NamesObserverDeps): NamesObserver {
  const observe = deps.observe ?? observeMeet;
  let captionText: boolean | null = null; // `null`: nenhum `observe.start` ainda
  let collect = false;
  let stopObserving: (() => void) | null = null;

  const apply = () => {
    stopObserving?.();
    stopObserving = null;
    if (captionText === null || !collect) return;
    stopObserving = observe(deps.doc, deps.emit, { captionText });
  };

  return {
    start(options) {
      captionText = options.captionText;
      collect = options.collect;
      apply();
    },
    stop() {
      captionText = null;
      collect = false;
      apply();
    },
    setCollect(enabled) {
      if (collect === enabled) return;
      collect = enabled;
      apply();
    },
  };
}
