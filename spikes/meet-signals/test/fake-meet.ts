// DOM simulado, com a ESTRUTURA que o adaptador espera do Meet (palpites até as amostras reais do B2 chegarem).
// Quando houver fixtures de DOM reais em fixtures/dom/, os testes do adaptador passam a rodar sobre elas.

export function tile(id: string, nome: string, extras = ''): string {
  return `<div data-participant-id="spaces/abc/devices/${id}" class="tile"><div class="video"></div><div class="ind quiet"></div><span>${nome}</span>${extras}</div>`;
}

export function grade(...tiles: string[]): string {
  return `<div id="grade">${tiles.join('')}</div>`;
}

export function legendas(...blocos: { nome: string; texto: string }[]): string {
  const corpo = blocos
    .map((b) => `<div class="bloco"><img alt="" src="https://lh3.googleusercontent.com/a/${b.nome}=s64"><div class="nome">${b.nome}</div><div class="fala">${b.texto}</div></div>`)
    .join('');
  return `<div role="region" aria-label="Legendas">${corpo}</div>`;
}

export function pessoas(...nomes: string[]): string {
  return `<div role="dialog"><div role="list" aria-label="Participantes">${nomes
    .map((n) => `<div role="listitem" aria-label="${n}"><span>${n}</span></div>`)
    .join('')}</div></div>`;
}

export function montar(doc: Document, html: string) {
  doc.body.innerHTML = html;
}

export function medir(el: Element, largura: number, altura: number) {
  (el as HTMLElement).getBoundingClientRect = () => ({ width: largura, height: altura, top: 0, left: 0, right: largura, bottom: altura, x: 0, y: 0, toJSON: () => ({}) }) as DOMRect;
}

/** Deixa os callbacks de MutationObserver (microtarefas) rodarem. */
export const microtarefas = async () => {
  await Promise.resolve();
  await Promise.resolve();
};
