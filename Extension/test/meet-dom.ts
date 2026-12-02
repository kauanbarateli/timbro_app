// Fixtures de DOM do Meet, sintéticas, com a ESTRUTURA que os seletores provisórios (src/content/meet-selectors.ts)
// esperam. Vêm do Meet simulado da Prova B (B1); quando as amostras anonimizadas de B2 a B9 chegarem, estas
// funções passam a montar o DOM delas e os testes do adaptador seguem iguais. Nomes, textos e códigos são inventados.

export function tile(id: string, name: string, extras = ""): string {
  return `<div data-participant-id="spaces/abc/devices/${id}" class="tile"><div class="video"></div><div class="ind quiet"></div><span>${name}</span>${extras}</div>`;
}

export function grid(...tiles: string[]): string {
  return `<div id="grade">${tiles.join("")}</div>`;
}

export function captions(...blocks: { name: string; text: string }[]): string {
  const body = blocks
    .map(
      (b) =>
        `<div class="bloco"><img alt="" src="https://example.invalid/avatar/${encodeURIComponent(b.name)}.png"><div class="nome">${b.name}</div><div class="fala">${b.text}</div></div>`,
    )
    .join("");
  return `<div role="region" aria-label="Legendas">${body}</div>`;
}

export function people(...names: string[]): string {
  return `<div role="dialog"><div role="list" aria-label="Participantes">${names
    .map((n) => `<div role="listitem" aria-label="${n}"><span>${n}</span></div>`)
    .join("")}</div></div>`;
}

export function mount(doc: Document, html: string): void {
  doc.body.innerHTML = html;
}

/** O jsdom não faz layout: o teste diz o tamanho de cada bloco. */
export function size(el: Element, width: number, height: number): void {
  (el as HTMLElement).getBoundingClientRect = () =>
    ({ width, height, top: 0, left: 0, right: width, bottom: height, x: 0, y: 0, toJSON: () => ({}) }) as DOMRect;
}

/** Deixa os callbacks de MutationObserver (microtarefas) rodarem. */
export const microtasks = async (): Promise<void> => {
  await Promise.resolve();
  await Promise.resolve();
};
