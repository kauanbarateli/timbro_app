// Script de conteúdo: declarado para https://meet.google.com/*, mas inerte até o background mandar observar.
// "Inerte" = nenhum observador, nenhum envio. Só avisa que carregou e atende pedidos explícitos
// (amostra do DOM e traço de mutações, que o operador aciona no popup).

import { census, findRelevantRoots, observe, readNames } from './adapter';
import { buildSample, Masker } from './anonymize';
import type { FromContent, ToContent } from './messages';

let parar: (() => void) | null = null;
let coletar = true;

const enviar = (mensagem: FromContent) => browser.runtime.sendMessage(mensagem).catch(() => undefined);
const diag = (event: string, data: Record<string, unknown> = {}) => void enviar({ type: 'content.diag', event, data: { vis: document.visibilityState, ...data } });

function comecar(captionText: boolean, collect: boolean) {
  parar?.();
  coletar = collect;
  parar = observe(
    document,
    (draft) => {
      if (!coletar) return;
      void enviar({ type: 'content.signal', draft: { ...draft, x: { ...draft.x, vis: document.visibilityState } } });
    },
    { captionText },
  );
  diag('observe.start', { captionText, collect });
}

function terminar() {
  parar?.();
  parar = null;
  diag('observe.stop');
}

/** "Meet – abc-defg-hij" e "Nome da reunião – Google Meet" viram o nome, ou vazio quando só há o código. */
function meetingTitle(): string {
  const titulo = document.title.replace(/^Meet\s*[–-]\s*/u, '').replace(/\s*[–-]\s*Google Meet$/u, '').trim();
  return /^[a-z]{3}-[a-z]{4}-[a-z]{3}$/u.test(titulo) || titulo === 'Meet' || titulo === 'Google Meet' ? '' : titulo;
}

/** Traço de mutações: o que mudou no DOM, com tempo, para achar o indicador de fala depois, offline. Nunca guarda texto, só tamanhos. */
function tracar(durationMs: number, extraNames: string[]) {
  const mascara = new Masker([...readNames(document), ...extraNames]);
  const ids = new WeakMap<Node, number>();
  let proximoId = 0;
  const elementos: Record<number, Record<string, unknown>> = {};
  const entradas: Record<string, unknown>[] = [];
  const inicio = Date.now();
  const tileSelector = '[data-participant-id],[data-requested-participant-id],[data-initial-participant-id]';

  const idDe = (no: Node): number => {
    let id = ids.get(no);
    if (id === undefined) {
      id = ++proximoId;
      ids.set(no, id);
      if (no instanceof Element) {
        const bloco = no.closest(tileSelector);
        elementos[id] = {
          tag: no.tagName.toLowerCase(),
          cls: mascara.mask(no.getAttribute('class') ?? ''),
          role: no.getAttribute('role') ?? undefined,
          label: no.getAttribute('aria-label') ? mascara.mask(no.getAttribute('aria-label') ?? '') : undefined,
          jsname: no.getAttribute('jsname') ?? undefined,
          tile: bloco && bloco !== no ? idDe(bloco) : undefined,
        };
      }
    }
    return id;
  };

  const observador = new MutationObserver((registros) => {
    const t = Date.now() - inicio;
    for (const r of registros) {
      if (entradas.length > 30_000) return;
      if (r.type === 'attributes' && r.target instanceof Element) {
        if (r.attributeName === 'style') continue;
        const para = r.target.getAttribute(r.attributeName ?? '');
        entradas.push({ t, k: 'attr', e: idDe(r.target), a: r.attributeName, from: mascara.mask(r.oldValue ?? ''), to: mascara.mask(para ?? '') });
      } else if (r.type === 'childList' && r.target instanceof Element) {
        for (const no of r.addedNodes) if (no instanceof Element) entradas.push({ t, k: 'add', e: idDe(r.target), c: idDe(no) });
        for (const no of r.removedNodes) if (no instanceof Element) entradas.push({ t, k: 'rm', e: idDe(r.target), c: idDe(no) });
      } else if (r.type === 'characterData' && r.target.parentElement) {
        entradas.push({ t, k: 'text', e: idDe(r.target.parentElement), n: (r.target.textContent ?? '').length });
      }
    }
  });
  observador.observe(document.body, { subtree: true, childList: true, attributes: true, attributeOldValue: true, characterData: true });

  setTimeout(() => {
    observador.disconnect();
    void browser.runtime.sendMessage({
      type: 'content.diag',
      event: 'trace.done',
      data: { startedAt: inicio, durationMs, elements: elementos, entries: entradas, census: census(document), roots: findRelevantRoots(document).map((r) => r.label) },
    });
  }, durationMs);
}

browser.runtime.onMessage.addListener((bruta: unknown) => {
  const mensagem = bruta as ToContent;
  switch (mensagem.type) {
    case 'observe.start':
      comecar(mensagem.captionText, mensagem.collect);
      return Promise.resolve({ ok: true });
    case 'observe.stop':
      terminar();
      return Promise.resolve({ ok: true });
    case 'observe.collect':
      coletar = mensagem.enabled;
      return Promise.resolve({ ok: true });
    case 'info.request':
      return Promise.resolve({ title: meetingTitle() });
    case 'snapshot.request':
      return Promise.resolve(buildSample(document, { extraNames: mensagem.extraNames }));
    case 'trace.start':
      tracar(mensagem.durationMs, mensagem.extraNames);
      return Promise.resolve({ ok: true });
    default:
      return undefined;
  }
});

// Ao carregar, pergunta ao background se esta aba já estava vinculada (recarga): se estava, retoma sem novo clique.
void browser.runtime
  .sendMessage({ type: 'content.hello', url: location.href, vis: document.visibilityState } satisfies FromContent)
  .catch(() => undefined);

document.addEventListener('visibilitychange', () => diag('visibility', { state: document.visibilityState }));
window.addEventListener('pagehide', () => diag('content.unload'));
