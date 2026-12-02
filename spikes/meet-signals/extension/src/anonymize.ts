// Amostra anonimizada do DOM: a parte relevante da página com os nomes trocados por marcadores.
// Privacidade em primeiro lugar: tudo que pode identificar alguém sai ANTES de a amostra existir como texto.
// Mesmo assim, ninguém commita uma amostra sem revisar (ver spikes/meet-signals/README.md).

import { census, findRelevantRoots, readNames, type Census } from './adapter';

export interface SampleOptions {
  /** Nomes que a leitura automática pode ter perdido (digitados no popup). */
  extraNames?: string[];
  now?: () => number;
  /** Teto de bytes por parte da amostra. */
  maxBytesPerRoot?: number;
}

export interface SampleReport {
  census: Census;
  roots: { label: string; bytes: number; truncated: boolean }[];
  distinctNames: number;
  /** Marcadores usados, sem os nomes. */
  markers: string[];
  capturedAt: number;
}

export interface Sample {
  html: string;
  report: SampleReport;
}

/** Palavras da interface que nunca viram marcador, mesmo aparecendo como pedaço de nome. */
const PALAVRAS_DA_INTERFACE = new Set(['você', 'you', 'teste', 'participante', 'participantes', 'reunião', 'meeting']);

const ATRIBUTOS_REMOVIDOS = new Set(['src', 'srcset', 'poster', 'nonce', 'jsdata', 'jslog', 'jsmodel', 'data-ved', 'data-ogsr-up']);
const ATRIBUTOS_DE_ID = /(^|-)(participant|device|space|meeting|conference|user|member|email)(-|$)|^data-.*id$/iu;
const TAGS_REMOVIDAS = new Set(['SCRIPT', 'STYLE', 'LINK', 'META', 'NOSCRIPT', 'IFRAME', 'OBJECT', 'EMBED']);

const escapar = (texto: string) => texto.replace(/[.*+?^${}()|[\]\\]/gu, '\\$&');

export class Masker {
  private readonly rotulos = new Map<string, string>();
  private readonly padroes: { regex: RegExp; marcador: string }[] = [];
  private readonly ids = new Map<string, string>();
  readonly markers: string[] = [];

  constructor(nomes: string[]) {
    const unicos = [...new Set(nomes.map((n) => n.trim()).filter((n) => n.length > 0))].sort((a, b) => b.length - a.length);
    unicos.forEach((nome, indice) => {
      const marcador = `PESSOA_${indice + 1}`;
      this.markers.push(marcador);
      this.rotulos.set(nome.toLowerCase(), marcador);
      this.padroes.push({ regex: new RegExp(escapar(nome), 'giu'), marcador: `[${marcador}]` });
    });
    // Pedaços de nome (primeiro nome, sobrenome) também identificam. Só os com 4 letras ou mais e fora da interface.
    unicos.forEach((nome, indice) => {
      for (const pedaco of nome.split(/\s+/u)) {
        if ([...pedaco].length < 4 || PALAVRAS_DA_INTERFACE.has(pedaco.toLowerCase())) continue;
        this.padroes.push({ regex: new RegExp(`(?<![\\p{L}\\p{N}])${escapar(pedaco)}(?![\\p{L}\\p{N}])`, 'giu'), marcador: `[PESSOA_${indice + 1}]` });
      }
    });
  }

  /** Nome exato de uma folha vira o marcador. Qualquer outra coisa passa pelos padrões. */
  mask(texto: string): string {
    // Endereços e e-mails primeiro: saem inteiros, em vez de ficarem com pedaços de nome dentro.
    let saida = texto
      .replace(/[\w.+-]+@[\w-]+(\.[\w-]+)+/gu, '[email]')
      .replace(/https?:\/\/[^\s"')]+/gu, '[url]')
      .replace(/\b[a-z]{3}-[a-z]{4}-[a-z]{3}\b/gu, '[codigo]')
      .replace(/\d{6,}/gu, '[numero]');
    for (const { regex, marcador } of this.padroes) saida = saida.replace(regex, marcador);
    return saida;
  }

  isName(texto: string): boolean {
    return this.rotulos.has(texto.trim().toLowerCase());
  }

  /** Identificadores do Meet viram "[id-N]", iguais quando o valor é igual: dá para ver que dois blocos são o mesmo. */
  id(valor: string): string {
    let marcador = this.ids.get(valor);
    if (!marcador) this.ids.set(valor, (marcador = `[id-${this.ids.size + 1}]`));
    return marcador;
  }
}

function sanitizeNode(no: Node, masker: Masker, emLegenda: boolean) {
  for (const filho of [...no.childNodes]) {
    if (filho.nodeType === 8) {
      filho.remove();
      continue;
    }
    if (filho.nodeType === 3) {
      const original = filho.textContent ?? '';
      if (!original.trim()) continue;
      filho.textContent = emLegenda && !masker.isName(original) ? `[texto:${[...original.trim()].length}]` : masker.mask(original);
      continue;
    }
    if (!(filho instanceof Element)) continue;
    if (TAGS_REMOVIDAS.has(filho.tagName)) {
      filho.replaceWith(filho.ownerDocument.createComment(` ${filho.tagName.toLowerCase()} removido `));
      continue;
    }
    sanitizeElement(filho, masker);
    sanitizeNode(filho, masker, emLegenda);
  }
}

function sanitizeElement(el: Element, masker: Masker) {
  for (const atributo of [...el.attributes]) {
    const nome = atributo.name.toLowerCase();
    if (ATRIBUTOS_REMOVIDOS.has(nome) || nome.startsWith('on')) {
      el.removeAttribute(atributo.name);
    } else if (nome === 'href' || nome === 'action') {
      el.setAttribute(atributo.name, '[url]');
    } else if (nome === 'style') {
      el.setAttribute(atributo.name, atributo.value.replace(/url\([^)]*\)/gu, 'url([url])'));
    } else if (ATRIBUTOS_DE_ID.test(nome)) {
      el.setAttribute(atributo.name, masker.id(atributo.value));
    } else {
      el.setAttribute(atributo.name, masker.mask(atributo.value));
    }
  }
  if (el.tagName === 'path') el.removeAttribute('d');
  if (el.tagName === 'VIDEO' || el.tagName === 'AUDIO' || el.tagName === 'CANVAS') el.replaceChildren();
}

export function buildSample(doc: Document, options: SampleOptions = {}): Sample {
  const now = options.now ?? (() => Date.now());
  const teto = options.maxBytesPerRoot ?? 1_500_000;
  const masker = new Masker([...readNames(doc), ...(options.extraNames ?? [])]);
  const partes: string[] = [];
  const raizes: SampleReport['roots'] = [];

  for (const raiz of findRelevantRoots(doc)) {
    const copia = raiz.element.cloneNode(true) as Element;
    sanitizeElement(copia, masker);
    sanitizeNode(copia, masker, raiz.label === 'legendas');
    let html = copia.outerHTML;
    const truncado = html.length > teto;
    if (truncado) html = `${html.slice(0, teto)}<!-- truncado -->`;
    raizes.push({ label: raiz.label, bytes: html.length, truncated: truncado });
    partes.push(`<!-- ===== ${raiz.label} ===== -->\n${html}`);
  }

  const censo = census(doc);
  const relatorio: SampleReport = {
    census: { ...censo, captionToggleButtons: censo.captionToggleButtons.map((rotulo) => masker.mask(rotulo)) },
    roots: raizes,
    distinctNames: masker.markers.length,
    markers: masker.markers,
    capturedAt: now(),
  };
  const cabecalho = `<!-- Amostra anonimizada do Meet · layout: ${relatorio.census.layoutHint} · visibilidade: ${relatorio.census.visibility} · idioma: ${doc.documentElement.lang || '?'} -->`;
  return { html: `${cabecalho}\n${partes.join('\n')}\n`, report: relatorio };
}
