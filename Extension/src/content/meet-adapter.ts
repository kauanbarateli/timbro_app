// Adaptador do Meet (especificação, 8.6): lê o DOM da reunião e entrega os três sinais do contrato.
//
// - `speaking`: quem está em destaque, ou quem tem o indicador de fala aceso, com início e fim.
// - `caption`: bloco de legenda com nome e texto, emitido quando o bloco para de mudar por 700 ms.
// - `participants`: nomes visíveis, na mudança e com intervalo mínimo de 5 s.
//
// Os seletores ficam em meet-selectors.ts e são provisórios até a Prova B (B2 a B9). Este módulo não
// conhece o navegador nem a ponte: recebe um `Document` e devolve sinais por callback, e por isso roda
// inteiro em jsdom. Nada do que passa por aqui vai para o log: nomes e textos de legenda são privados.

import type { SignalDraft } from "../protocol/messages";
import { normalizeName } from "../protocol/messages";
import { SELECTORS, TILE_SELECTOR } from "./meet-selectors";

// ── tipos ────────────────────────────────────────────────────────────────────

export interface Tile {
  el: Element;
  /** Nome já limpo, ou `null` quando o bloco não diz (ou diz só "Você"). */
  name: string | null;
  /** O bloco é o da própria pessoa. */
  self: boolean;
}

export interface ObserveOptions {
  /** Só envia o texto da legenda quando o app permitiu (`captionText` do `link.ack`, D15). */
  captionText: boolean;
  now?: () => number;
  /** 8.6: legenda emitida quando o bloco para de mudar por este tempo. */
  captionQuietMs?: number;
  /** 8.6: intervalo mínimo entre duas listas de participantes. */
  participantsMinIntervalMs?: number;
  /** Intervalo da checagem de layout para o orador em destaque. */
  featuredPollMs?: number;
}

// ── utilidades de DOM ────────────────────────────────────────────────────────

/** Texto que o elemento tem por conta própria, sem o dos filhos. */
function ownText(el: Element): string {
  let text = "";
  for (const child of el.childNodes) if (child.nodeType === 3) text += child.textContent ?? "";
  return text.replace(/\s+/gu, " ").trim();
}

/** Elementos com texto próprio, em ordem de documento. Ignora botões e o que é aria-hidden. */
export function textLeaves(root: Element): { el: Element; text: string }[] {
  const leaves: { el: Element; text: string }[] = [];
  const visit = (el: Element) => {
    if (el.getAttribute("aria-hidden") === "true" || el.tagName === "BUTTON" || el.getAttribute("role") === "button") return;
    const text = ownText(el);
    if (text) leaves.push({ el, text });
    for (const child of el.children) visit(child);
  };
  visit(root);
  return leaves;
}

function firstMatch(root: Document | Element, selectors: readonly string[]): Element | null {
  for (const selector of selectors) {
    const el = root.querySelector(selector);
    if (el) return el;
  }
  return null;
}

const isSelfLabel = (name: string) => (SELECTORS.selfLabels as readonly string[]).includes(name.toLowerCase());

/**
 * Limpa um nome lido da página: tira as anotações do Meet e normaliza (contrato, P1 e P4). Um "Você" sozinho é
 * rótulo da interface, não nome de ninguém, e vira `null`.
 */
export function cleanName(raw: string | null | undefined): { name: string | null; self: boolean } {
  if (!raw) return { name: null, self: false };
  const markedAsSelf = /\((você|you|tú|vous)\)\s*$/iu.test(raw.trim());
  const name = normalizeName(raw.replace(SELECTORS.nameSuffix, ""));
  if (name === null) return { name: null, self: markedAsSelf };
  if (isSelfLabel(name)) return { name: null, self: true };
  return { name, self: markedAsSelf };
}

// ── blocos de participante ───────────────────────────────────────────────────

export function readTile(el: Element): Tile {
  let raw: string | null = null;
  let markedAsSelf = false;
  for (const selector of SELECTORS.tileName) {
    const found = el.matches(selector) ? el : el.querySelector(selector);
    if (!found) continue;
    const attribute = selector.replace(/^\[|\]$/gu, "");
    raw = found.getAttribute(attribute) || ownText(found) || null;
    markedAsSelf = attribute === "data-self-name";
    if (raw) break;
  }
  if (!raw) {
    // Sem atributo de nome: o último texto curto do bloco costuma ser o nome.
    const leaves = textLeaves(el).filter((leaf) => leaf.text.length <= 100);
    raw = leaves[leaves.length - 1]?.text ?? null;
  }
  const { name, self } = cleanName(raw);
  return { el, name, self: self || markedAsSelf };
}

export function findTiles(doc: Document): Tile[] {
  const lists = SELECTORS.peopleList.map((s) => doc.querySelector(s)).filter((e): e is Element => e !== null);
  const captions = firstMatch(doc, SELECTORS.captionRegion);
  for (const selector of SELECTORS.tile) {
    const found = [...doc.querySelectorAll(selector)].filter((el) => !lists.some((list) => list.contains(el)) && !captions?.contains(el));
    // Fica só o elemento mais externo de cada aninhamento.
    const outer = found.filter((el) => !found.some((other) => other !== el && other.contains(el)));
    if (outer.length > 0) return outer.map(readTile);
  }
  return [];
}

/** Bloco em destaque: o maior, quando destoa dos demais. Na grade, todos têm tamanho parecido e não há destaque. */
export function featuredTile(tiles: Tile[]): Tile | null {
  const sized = tiles
    .map((tile) => {
      const rect = tile.el.getBoundingClientRect();
      return { tile, area: rect.width * rect.height };
    })
    .filter((entry) => entry.area > 0)
    .sort((a, b) => b.area - a.area);
  const [first, second] = sized;
  // Um bloco só (a própria pessoa sozinha, ou uma apresentação em tela cheia) não diz quem está falando.
  if (!first || !second) return null;
  return first.area >= second.area * 1.3 ? first.tile : null;
}

// ── legendas ─────────────────────────────────────────────────────────────────

/** Bloco de legenda = menor ancestral do avatar que tem pelo menos dois textos (nome e fala). */
/**
 * O que o bloco de legenda acrescentou desde o último envio, alinhado por palavras.
 *
 * O Meet reescreve o bloco enquanto a pessoa fala: corrige as últimas palavras e, numa fala longa, tira
 * as primeiras linhas. Na reunião real de 02/12, o "começa com o que já foi enviado" falhava nesses
 * casos e a extensão reenviava o bloco inteiro. Aqui o texto novo é alinhado ao anterior no ponto em
 * que mais palavras seguidas coincidem (sem caixa nem pontuação), e sai só o que vem depois.
 */
export function captionDelta(previous: string, current: string): string {
  if (!previous) return current;
  if (current.startsWith(previous)) return current.slice(previous.length).trim();
  const before = previous.split(/\s+/u).filter(Boolean).map(wordKey);
  const after = current.split(/\s+/u).filter(Boolean);
  const afterKeys = after.map(wordKey);
  let matched = 0;
  for (let start = 0; start < before.length; start++) {
    let run = 0;
    while (start + run < before.length && run < afterKeys.length && before[start + run] === afterKeys[run]) run++;
    // Só vale o alinhamento que chega ao fim do anterior (rolagem) ou que começa nele (correção).
    if ((start === 0 || start + run === before.length) && run > matched) matched = run;
  }
  if (matched < Math.min(2, before.length)) return current;
  return after.slice(matched).join(" ");
}

/** A palavra sem caixa, acento nem pontuação, para comparar versões do mesmo bloco. */
function wordKey(word: string): string {
  return word
    .normalize("NFD")
    .replace(/\p{M}/gu, "")
    .toLowerCase()
    .replace(/[^\p{L}\p{N}]/gu, "");
}

/** Corta pelo começo: numa legenda, o fim é o mais recente. */
function clipEnd(text: string, max: number): string {
  const points = [...text];
  return points.length <= max ? text : points.slice(-max).join("");
}

export function captionBlocks(region: Element): Element[] {
  const blocks = new Set<Element>();
  for (const img of region.querySelectorAll("img")) {
    let current: Element | null = img.parentElement;
    while (current && current !== region && textLeaves(current).length < 2) current = current.parentElement;
    if (current && current !== region) blocks.add(current);
  }
  return [...blocks];
}

export function readCaptionBlock(block: Element): { name: string | null; text: string } {
  const [first, ...rest] = textLeaves(block);
  return { name: first?.text ?? null, text: rest.map((leaf) => leaf.text).join(" ") };
}

// ── lista de pessoas ─────────────────────────────────────────────────────────

export function readPeopleList(list: Element): string[] {
  const names: string[] = [];
  for (const item of list.querySelectorAll(SELECTORS.peopleItem)) {
    const { name } = cleanName(item.getAttribute("aria-label") || textLeaves(item)[0]?.text || null);
    if (name) names.push(name);
  }
  return names.slice(0, 100);
}

/** Participantes: o painel é a fonte completa quando está aberto; senão, os nomes dos blocos. Homônimos ficam repetidos. */
export function currentParticipants(doc: Document, tiles: Tile[]): string[] {
  const panel = firstMatch(doc, SELECTORS.peopleList);
  if (panel) {
    const names = readPeopleList(panel);
    if (names.length > 0) return names;
  }
  return tiles.flatMap((tile) => (tile.name ? [tile.name] : [])).slice(0, 100);
}

// ── quem está falando ────────────────────────────────────────────────────────

/**
 * Junta as estratégias de fala (destaque do layout e indicador que troca de classe) por pessoa. Uma pessoa está
 * falando enquanto qualquer estratégia diz que sim: `start` na primeira, `end` quando a última desliga. Sem isso,
 * duas estratégias que concordam mandariam o mesmo `start` duas vezes.
 */
export class SpeakingTracker {
  private readonly sources = new Map<string, Set<string>>();

  constructor(private readonly emit: (name: string, state: "start" | "end") => void) {}

  set(name: string, source: string, active: boolean): void {
    const was = (this.sources.get(name)?.size ?? 0) > 0;
    if (active) {
      const set = this.sources.get(name) ?? new Set<string>();
      set.add(source);
      this.sources.set(name, set);
    } else {
      const set = this.sources.get(name);
      set?.delete(source);
      if (set?.size === 0) this.sources.delete(name);
    }
    const is = (this.sources.get(name)?.size ?? 0) > 0;
    if (is !== was) this.emit(name, is ? "start" : "end");
  }
}

// ── observação ───────────────────────────────────────────────────────────────

interface Indicator {
  path: string;
  /** Valor atual de `class`. */
  current: string;
  since: number;
  flips: number;
  active: boolean;
  /** Quanto tempo cada valor de `class` durou. */
  time: Map<string, number>;
}

interface CaptionState {
  name: string | null;
  text: string;
  emittedText: string;
  timer: ReturnType<typeof setTimeout> | undefined;
}

/** Caminho de índices de filhos do elemento até a raiz do bloco: identifica o elemento sem depender de classe. */
function pathWithin(root: Element, el: Element): string {
  const path: number[] = [];
  for (let current: Element | null = el; current && current !== root; current = current.parentElement) {
    path.unshift(Array.prototype.indexOf.call(current.parentElement?.children ?? [], current));
  }
  return `${el.tagName.toLowerCase()}:${path.join("/")}`;
}

/**
 * Começa a observar a página. Devolve a função que para. As legendas que já estão na tela no começo são só
 * a linha de base: nada delas é emitido (voltar de uma pausa não pode reemitir o que foi dito antes dela).
 */
export function observeMeet(doc: Document, onSignal: (draft: SignalDraft) => void, options: ObserveOptions): () => void {
  const now = options.now ?? (() => Date.now());
  const captionQuietMs = options.captionQuietMs ?? 700;
  const participantsMinIntervalMs = options.participantsMinIntervalMs ?? 5000;
  const featuredPollMs = options.featuredPollMs ?? 500;

  const startedAt = now();
  let stopped = false;
  let firstScan = true;
  let tiles: Tile[] = [];
  const indicators = new WeakMap<Element, Map<Element, Indicator>>();
  const captions = new Map<Element, CaptionState>();
  let featured: Tile | null = null;
  let participantsKey = "";
  let participantsAt = -Infinity;
  let participantsTimer: ReturnType<typeof setTimeout> | undefined;
  let scanTimer: ReturnType<typeof setTimeout> | undefined;
  /** Instante da última mutação vista. O silêncio da legenda conta daqui, não do fim de uma varredura com atraso. */
  let lastMutation = startedAt;

  const emit = (draft: SignalDraft) => {
    if (!stopped) onSignal(draft);
  };
  const speaking = new SpeakingTracker((name, state) => emit({ kind: "speaking", name, state, observedAt: now() }));

  // Estratégia "indicador": o indicador de fala costuma ser um elemento do bloco que troca de classe quando a
  // pessoa fala. Sem saber qual é, observa todo elemento do bloco que troca de classe e trata o valor menos
  // frequente como "falando".
  const onClassChange = (target: Element, before: string | null, at: number) => {
    const tileEl = target.closest(TILE_SELECTOR);
    if (!tileEl) return;
    const tile = tiles.find((t) => t.el === tileEl) ?? readTile(tileEl);
    if (!tile.name) return;
    let perTile = indicators.get(tileEl);
    if (!perTile) indicators.set(tileEl, (perTile = new Map()));
    const value = target.getAttribute("class") ?? "";
    let indicator = perTile.get(target);
    if (!indicator) {
      indicator = { path: pathWithin(tileEl, target), current: before ?? "", since: startedAt, flips: 0, active: false, time: new Map() };
      perTile.set(target, indicator);
    }
    if (value === indicator.current) return;
    indicator.time.set(indicator.current, (indicator.time.get(indicator.current) ?? 0) + (at - indicator.since));
    indicator.current = value;
    indicator.since = at;
    indicator.flips++;
    if (indicator.flips < 3 || indicator.time.size > 4) return;
    let modal = "";
    let longest = -1;
    for (const [state, duration] of indicator.time) {
      if (duration > longest) {
        longest = duration;
        modal = state;
      }
    }
    const active = value !== modal;
    if (active === indicator.active) return;
    indicator.active = active;
    speaking.set(tile.name, `indicator:${indicator.path}`, active);
  };

  // Estratégia "destaque": o bloco maior, quando destoa dos demais, é de quem está falando.
  const scanFeatured = () => {
    const current = featuredTile(tiles);
    if (current?.el === featured?.el) return;
    if (featured?.name) speaking.set(featured.name, "featured", false);
    featured = current;
    if (featured?.name) speaking.set(featured.name, "featured", true);
  };

  const emitCaption = (state: CaptionState) => {
    state.timer = undefined;
    const { name } = cleanName(state.name);
    if (!name || !state.text) return;
    const delta = captionDelta(state.emittedText, state.text);
    state.emittedText = state.text;
    if (!delta) return;
    emit({ kind: "caption", name, ...(options.captionText ? { text: clipEnd(delta, 500) } : {}), observedAt: now() });
  };

  const scanCaptions = () => {
    const region = firstMatch(doc, SELECTORS.captionRegion);
    const present = new Set<Element>(region ? captionBlocks(region) : []);
    for (const block of present) {
      const read = readCaptionBlock(block);
      let state = captions.get(block);
      if (!state) {
        // Na primeira varredura o que já está na tela é linha de base. Depois dela, bloco novo é fala nova.
        captions.set(block, (state = { name: read.name, text: firstScan ? read.text : "", emittedText: firstScan ? read.text : "", timer: undefined }));
      }
      if (state.name !== read.name || state.text !== read.text) {
        state.name = read.name;
        state.text = read.text;
        clearTimeout(state.timer);
        const target = state;
        state.timer = setTimeout(() => emitCaption(target), Math.max(0, captionQuietMs - (now() - lastMutation)));
      }
    }
    for (const [block, state] of [...captions]) {
      if (present.has(block)) continue;
      if (state.timer !== undefined) {
        clearTimeout(state.timer);
        emitCaption(state);
      }
      captions.delete(block);
    }
  };

  const scanParticipants = () => {
    const names = currentParticipants(doc, tiles);
    const key = [...names].sort().join("\u0001");
    if (key === participantsKey) return;
    const wait = participantsAt + participantsMinIntervalMs - now();
    if (wait > 0) {
      clearTimeout(participantsTimer);
      participantsTimer = setTimeout(scanParticipants, wait);
      return;
    }
    participantsKey = key;
    participantsAt = now();
    emit({ kind: "participants", names, observedAt: participantsAt });
  };

  const scan = () => {
    scanTimer = undefined;
    if (stopped) return;
    tiles = findTiles(doc);
    scanFeatured();
    scanCaptions();
    scanParticipants();
    firstScan = false;
  };
  const scheduleScan = () => {
    if (scanTimer === undefined) scanTimer = setTimeout(scan, 120);
  };

  const observer = new MutationObserver((records) => {
    const at = now();
    lastMutation = at;
    for (const record of records) {
      if (record.type === "attributes" && record.attributeName === "class" && record.target instanceof Element) onClassChange(record.target, record.oldValue, at);
    }
    scheduleScan();
  });
  observer.observe(doc.body, {
    subtree: true,
    childList: true,
    characterData: true,
    attributes: true,
    attributeOldValue: true,
    attributeFilter: [...SELECTORS.mutationAttributes],
  });
  const interval = setInterval(scan, featuredPollMs);
  scan();

  return () => {
    stopped = true;
    observer.disconnect();
    clearInterval(interval);
    clearTimeout(scanTimer);
    clearTimeout(participantsTimer);
    for (const state of captions.values()) clearTimeout(state.timer);
    captions.clear();
  };
}
