// O que muda entre o Firefox e o Chrome ou o Chromium fica aqui; o resto da extensão é um código só.
//  - O objeto das APIs: `browser` no Firefox (e no Chrome 148 em diante), `chrome` nos demais.
//  - `runtime.onMessage` com resposta: antes do 148 o Chrome não aceita uma promessa como retorno.
//  - `connectNative`: o motivo da queda da porta vem em `port.error` no Firefox e em `runtime.lastError` no Chrome.

import type { NativePort } from "./link/controller";
import type { BrowserName } from "./protocol/messages";

type Api = typeof browser;

const scope = globalThis as unknown as { browser?: Api; chrome?: Api };

// Conferir `runtime.id` também protege o script de conteúdo: um elemento `id="browser"` na página apareceria como
// `globalThis.browser` num Chrome sem esse namespace.
export const api = (scope.browser?.runtime?.id ? scope.browser : scope.chrome) as Api;

/**
 * Qual navegador é este, como vai no `hello` e como volta em `status.sourceBrowser`. O Google Chrome e o Chromium rodam
 * a mesma build; só as marcas de `userAgentData` os separam.
 */
export function detectBrowser(extensionURL: string, brands: readonly { brand: string }[] | undefined): BrowserName {
  if (extensionURL.startsWith("moz-extension:")) return "firefox";
  if (brands && !brands.some(({ brand }) => brand === "Google Chrome")) return "chromium";
  return "chrome";
}

export const browserName = (): BrowserName =>
  detectBrowser(api.runtime.getURL(""), (navigator as unknown as { userAgentData?: { brands?: { brand: string }[] } }).userAgentData?.brands);

type Sender = { tab?: { id?: number | undefined } | undefined };

/**
 * Registra um `runtime.onMessage` que pode responder depois. A resposta vai por `sendResponse` com `return true`, que o
 * Firefox e todo Chrome entendem. `handle` devolve `undefined` quando a mensagem não é com ele.
 */
export function onMessage(handle: (message: unknown, sender: Sender) => Promise<unknown> | undefined): void {
  const listener = (message: unknown, sender: Sender, sendResponse: (reply: unknown) => void) => {
    const reply = handle(message, sender);
    if (!reply) return undefined;
    void reply.then(sendResponse, (error: unknown) => {
      console.debug("[timbro] falha ao responder", error);
      sendResponse(undefined);
    });
    return true;
  };
  api.runtime.onMessage.addListener(listener as unknown as Parameters<Api["runtime"]["onMessage"]["addListener"]>[0]);
}

/** A porta nativa com o motivo da queda sempre no mesmo lugar, o `error` entregue a `onDisconnect`. */
export function connectNative(name: string): NativePort {
  const port = api.runtime.connectNative(name) as unknown as NativePort;
  return {
    postMessage: (message) => port.postMessage(message),
    disconnect: () => port.disconnect(),
    onMessage: { addListener: (listener) => port.onMessage.addListener(listener) },
    onDisconnect: {
      addListener: (listener) =>
        port.onDisconnect.addListener((closed) => {
          // `runtime.lastError` só vale dentro deste listener; lê-lo também evita o aviso de erro não conferido do Chrome.
          const message = closed?.error?.message ?? api.runtime.lastError?.message;
          listener({ error: message ? { message } : null });
        }),
    },
  };
}
