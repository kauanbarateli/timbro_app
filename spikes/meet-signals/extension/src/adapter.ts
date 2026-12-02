// Adaptador do Meet: o ÚNICO módulo que conhece o DOM do Google Meet.
//
// Os seletores abaixo são palpites defensivos: o Meet ofusca as classes e a prova existe justamente para
// descobrir o que é estável. Cada sinal sai com `x.src` dizendo qual estratégia o produziu, para a pontuação
// comparar as estratégias. Quando as amostras de DOM chegarem, ajuste só este arquivo.

import { clipCaptionText, normalizeName, type SignalDraft, type SpikeExtras } from './contract';

// ── seletores (ajustar com as amostras do B2) ─────────────────────────────────

export const SELECTORS = {
  /** Bloco de um participante na grade ou no destaque. A ordem é a de preferência. */
  tile: ['[data-participant-id]', '[data-requested-participant-id]', '[data-initial-participant-id]'],
  tileIdAttributes: ['data-participant-id', 'data-requested-participant-id', 'data-initial-participant-id'],
  /** Elemento dentro do bloco que traz o nome (atributo ou texto). */
  tileName: ['[data-self-name]', '[data-participant-name]'],
  /** Região das legendas. O rótulo muda com o idioma, então casa por trechos. */
  captionRegion: [
    '[role="region"][aria-label*="egenda" i]',
    '[role="region"][aria-label*="aption" i]',
    '[role="region"][aria-label*="ubtítulo" i]',
    '[jsname="dsyhDe"]',
  ],
  /** Lista de pessoas do painel lateral. */
  peopleList: ['[role="list"][aria-label*="articipa" i]', '[role="list"][aria-label*="eople" i]', '[role="list"][aria-label*="essoas" i]'],
  peopleItem: '[role="listitem"]',
  /** Botões da barra inferior que o censo lista: confirmam como ligar legendas e abrir a lista de pessoas. */
  interestingButtons: /legend|caption|subt[ií]tul|participa|people|pessoas|apresent|present|layout|disposi/i,
  /** Como o Meet chama a própria pessoa e quem apresenta, para limpar o nome. */
  selfLabels: ['você', 'you', 'tú', 'vous'],
  nameSuffix: /\s*\((você|you|tú|vous|apresentando|presenting|anfitri[ãa]o|host)\)\s*$/iu,
} as const;

const TILE_SELECTOR = SELECTORS.tile.join(',');

// ── tipos ─────────────────────────────────────────────────────────────────────

export interface Tile {
  el: Element;
  /** Hash do identificador do bloco, ou "idx:N" quando o Meet não deu identificador. */
  pid: string;
  name: string | null;
  self: boolean;
  nameSrc: string;
}

export interface Root {
  label: string;
  element: Element;
}

export interface Census {
  tileSelectorsMatched: Record<string, number>;
  tiles: number;
  tilesWithName: number;
  tileNameSources: Record<string, number>;
  selfTiles: number;
  featuredTile: boolean;
  captionRegion: { selector: string; blocks: number } | null;
  captionToggleButtons: string[];
  peopleList: { selector: string; items: number } | null;
  visibility: string;
  layoutHint: string;
}

export interface ObserveOptions {
  /** Só envia o texto da legenda quando o app permitiu (captionText do link.ack). */
  captionText: boolean;
  now?: () => number;
  /** Especificação 8.6: legenda emitida quando o bloco para de mudar por 700 ms. */
  captionQuietMs?: number;
  /** Especificação 8.6: participantes na mudança, com intervalo mínimo de 5 s. */
  participantsMinIntervalMs?: number;
  /** Intervalo da checagem de layout para o orador em destaque. */
  featuredPollMs?: number;
}

// ── utilidades de DOM ─────────────────────────────────────────────────────────

export function hash(texto: string): string {
  let h = 0x811c9dc5;
  for (let i = 0; i < texto.length; i++) {
    h ^= texto.charCodeAt(i);
    h = Math.imul(h, 0x01000193) >>> 0;
  }
  return h.toString(16).padStart(8, '0');
}

/** Texto que o elemento tem por conta própria, sem o dos filhos. */
function ownText(el: Element): string {
  let texto = '';
  for (const filho of el.childNodes) if (filho.nodeType === 3) texto += filho.textContent ?? '';
  return texto.replace(/\s+/gu, ' ').trim();
}

/** Elementos que têm texto próprio, em ordem de documento. Ignora o que está dentro de botões e do que é aria-hidden. */
export function textLeaves(root: Element): { el: Element; text: string }[] {
  const saida: { el: Element; text: string }[] = [];
  const visitar = (el: Element) => {
    if (el.getAttribute('aria-hidden') === 'true' || el.tagName === 'BUTTON' || el.getAttribute('role') === 'button') return;
    const texto = ownText(el);
    if (texto) saida.push({ el, text: texto });
    for (const filho of el.children) visitar(filho);
  };
  visitar(root);
  return saida;
}

function firstMatch(doc: Document | Element, seletores: readonly string[]): { el: Element; selector: string } | null {
  for (const seletor of seletores) {
    const el = doc.querySelector(seletor);
    if (el) return { el, selector: seletor };
  }
  return null;
}

/** Caminho de índices de filhos do elemento até a raiz do bloco: identifica o elemento sem depender de classe. */
function pathWithin(raiz: Element, el: Element): string {
  const caminho: number[] = [];
  for (let atual: Element | null = el; atual && atual !== raiz; atual = atual.parentElement) {
    caminho.unshift(Array.prototype.indexOf.call(atual.parentElement?.children ?? [], atual));
  }
  return `${el.tagName.toLowerCase()}:${caminho.join('/')}`;
}

export function cleanName(bruto: string | null | undefined): { name: string | null; self: boolean } {
  if (!bruto) return { name: null, self: false };
  const anotadaComoEu = /\((você|you|tú|vous)\)\s*$/iu.test(bruto.trim());
  const semSufixo = bruto.replace(SELECTORS.nameSuffix, '');
  const name = normalizeName(semSufixo);
  const self = anotadaComoEu || (name !== null && (SELECTORS.selfLabels as readonly string[]).includes(name.toLowerCase()));
  return { name, self };
}

// ── blocos de participante ────────────────────────────────────────────────────

export function readTile(el: Element, indice: number): Tile {
  let pid = `idx:${indice}`;
  for (const atributo of SELECTORS.tileIdAttributes) {
    const valor = el.getAttribute(atributo);
    if (valor) {
      pid = hash(valor);
      break;
    }
  }

  let bruto: string | null = null;
  let nameSrc = 'none';
  let marcadoComoEu = false;
  for (const seletor of SELECTORS.tileName) {
    const achado = el.matches(seletor) ? el : el.querySelector(seletor);
    if (!achado) continue;
    const atributo = seletor.replace(/^\[|\]$/gu, '');
    bruto = achado.getAttribute(atributo) || ownText(achado) || null;
    nameSrc = atributo;
    marcadoComoEu = atributo === 'data-self-name';
    if (bruto) break;
  }
  if (!bruto) {
    const folhas = textLeaves(el).filter((f) => f.text.length <= 100);
    const ultima = folhas[folhas.length - 1];
    if (ultima) {
      bruto = ultima.text;
      nameSrc = 'leaf-last';
    }
  }
  const { name, self } = cleanName(bruto);
  return { el, pid, name, self: self || marcadoComoEu, nameSrc };
}

export function findTiles(doc: Document): Tile[] {
  const listas = SELECTORS.peopleList.map((s) => doc.querySelector(s)).filter((e): e is Element => e !== null);
  const regiao = firstMatch(doc, SELECTORS.captionRegion)?.el ?? null;
  for (const seletor of SELECTORS.tile) {
    const achados = [...doc.querySelectorAll(seletor)].filter(
      (el) => !listas.some((l) => l.contains(el)) && !(regiao && regiao.contains(el)),
    );
    // Fica só o elemento mais externo de cada aninhamento.
    const externos = achados.filter((el) => !achados.some((outro) => outro !== el && outro.contains(el)));
    if (externos.length > 0) return externos.map((el, i) => readTile(el, i));
  }
  return [];
}

/** Bloco em destaque: o maior, quando destoa dos demais. Na grade, todos têm tamanho parecido e não há destaque. */
export function featuredTile(tiles: Tile[]): Tile | null {
  const medidos = tiles
    .map((tile) => {
      const r = tile.el.getBoundingClientRect();
      return { tile, area: r.width * r.height };
    })
    .filter((m) => m.area > 0)
    .sort((a, b) => b.area - a.area);
  const [primeiro, segundo] = medidos;
  // Um bloco só (a própria pessoa sozinha, ou uma apresentação em tela cheia) não diz quem está falando.
  if (!primeiro || !segundo) return null;
  return primeiro.area >= segundo.area * 1.3 ? primeiro.tile : null;
}

// ── legendas ─────────────────────────────────────────────────────────────────

export function findCaptionRegion(doc: Document): { el: Element; selector: string } | null {
  return firstMatch(doc, SELECTORS.captionRegion);
}

/** Bloco de legenda = menor ancestral do avatar que tem pelo menos dois textos (nome e fala). */
export function captionBlocks(region: Element): Element[] {
  const blocos = new Set<Element>();
  for (const img of region.querySelectorAll('img')) {
    let atual: Element | null = img.parentElement;
    while (atual && atual !== region && textLeaves(atual).length < 2) atual = atual.parentElement;
    if (atual && atual !== region) blocos.add(atual);
  }
  return [...blocos];
}

export function readCaptionBlock(bloco: Element): { name: string | null; text: string } {
  const folhas = textLeaves(bloco);
  const [primeira, ...resto] = folhas;
  return { name: primeira?.text ?? null, text: resto.map((f) => f.text).join(' ') };
}

// ── lista de pessoas ─────────────────────────────────────────────────────────

export function findPeopleList(doc: Document): { el: Element; selector: string } | null {
  return firstMatch(doc, SELECTORS.peopleList);
}

export function readPeopleList(lista: Element): string[] {
  const nomes: string[] = [];
  for (const item of lista.querySelectorAll(SELECTORS.peopleItem)) {
    const bruto = item.getAttribute('aria-label') || textLeaves(item)[0]?.text || null;
    const { name } = cleanName(bruto);
    if (name) nomes.push(name);
  }
  return nomes.slice(0, 100);
}

/** Lista de participantes: o painel é a fonte completa quando está aberto; senão, os nomes dos blocos. */
export function currentParticipants(doc: Document, tiles: Tile[]): string[] {
  const painel = findPeopleList(doc);
  if (painel) {
    const nomes = readPeopleList(painel.el);
    if (nomes.length > 0) return nomes;
  }
  return tiles.flatMap((t) => (t.name ? [t.name] : [])).slice(0, 100);
}

// ── observação ───────────────────────────────────────────────────────────────

interface Indicator {
  sig: string;
  current: string;
  since: number;
  flips: number;
  active: boolean;
  time: Map<string, number>;
}

interface CaptionState {
  name: string | null;
  text: string;
  emittedText: string;
  timer: ReturnType<typeof setTimeout> | undefined;
}

export function observe(doc: Document, onSignal: (draft: SignalDraft) => void, options: ObserveOptions): () => void {
  const now = options.now ?? (() => Date.now());
  const captionQuietMs = options.captionQuietMs ?? 700;
  const participantsMinIntervalMs = options.participantsMinIntervalMs ?? 5000;
  const featuredPollMs = options.featuredPollMs ?? 500;

  const inicioDaObservacao = now();
  let parado = false;
  let tiles: Tile[] = [];
  const indicadores = new WeakMap<Element, Map<Element, Indicator>>();
  const blocos = new Map<Element, CaptionState>();
  let destaque: Tile | null = null;
  let participantesChave = '';
  let participantesEm = -Infinity;
  let participantesTimer: ReturnType<typeof setTimeout> | undefined;
  let varreduraTimer: ReturnType<typeof setTimeout> | undefined;
  /** Instante da última mutação vista. O silêncio da legenda conta daqui, não do fim da varredura com atraso. */
  let ultimaMudanca = inicioDaObservacao;

  const emitir = (draft: SignalDraft) => {
    if (!parado) onSignal(draft);
  };
  const extras = (tile: Tile | null, src: string, mais: SpikeExtras = {}): SpikeExtras => ({
    src,
    ...(tile ? { pid: tile.pid, ...(tile.self ? { self: true } : {}) } : {}),
    ...mais,
  });

  // Estratégia "flip": o indicador de fala costuma ser um elemento do bloco que troca de classe quando a pessoa
  // fala. Sem saber qual é, observa todo elemento do bloco que troca de classe e trata o estado menos frequente
  // como "falando". A pontuação depois diz qual `flip:<caminho>` acompanha a fala.
  const aoMudarClasse = (alvo: Element, antes: string | null, t: number) => {
    const blocoEl = alvo.closest(TILE_SELECTOR);
    if (!blocoEl) return;
    const tile = tiles.find((b) => b.el === blocoEl) ?? readTile(blocoEl, -1);
    if (!tile.name) return;
    let porBloco = indicadores.get(blocoEl);
    if (!porBloco) indicadores.set(blocoEl, (porBloco = new Map()));
    const agora = alvo.getAttribute('class') ?? '';
    let ind = porBloco.get(alvo);
    if (!ind) {
      ind = { sig: pathWithin(blocoEl, alvo), current: antes ?? '', since: inicioDaObservacao, flips: 0, active: false, time: new Map() };
      porBloco.set(alvo, ind);
    }
    if (agora === ind.current) return;
    ind.time.set(ind.current, (ind.time.get(ind.current) ?? 0) + (t - ind.since));
    ind.current = agora;
    ind.since = t;
    ind.flips++;
    if (ind.flips < 3 || ind.time.size > 4) return;
    let modal = '';
    let maior = -1;
    for (const [estado, duracao] of ind.time) {
      if (duracao > maior) {
        maior = duracao;
        modal = estado;
      }
    }
    const ativo = agora !== modal;
    if (ativo === ind.active) return;
    ind.active = ativo;
    emitir({ kind: 'speaking', name: tile.name, state: ativo ? 'start' : 'end', observedAt: t, x: extras(tile, `flip:${ind.sig}`) });
  };

  const varrerDestaque = () => {
    const atual = featuredTile(tiles);
    if (atual?.el === destaque?.el) return;
    const t = now();
    if (destaque?.name) emitir({ kind: 'speaking', name: destaque.name, state: 'end', observedAt: t, x: extras(destaque, 'featured') });
    destaque = atual;
    if (destaque?.name) emitir({ kind: 'speaking', name: destaque.name, state: 'start', observedAt: t, x: extras(destaque, 'featured') });
  };

  const emitirLegenda = (estado: CaptionState) => {
    estado.timer = undefined;
    const { name } = cleanName(estado.name);
    if (!name || !estado.text) return;
    const acrescimo = estado.emittedText && estado.text.startsWith(estado.emittedText);
    const delta = acrescimo ? estado.text.slice(estado.emittedText.length).trim() : estado.text;
    estado.emittedText = estado.text;
    if (!delta) return;
    const tile = tiles.find((b) => b.name === name) ?? null;
    emitir({
      kind: 'caption',
      name,
      ...(options.captionText ? { text: clipCaptionText(delta) } : {}),
      observedAt: now(),
      x: extras(tile, 'caption:avatar', { full: !acrescimo }),
    });
  };

  const varrerLegendas = () => {
    const regiao = findCaptionRegion(doc);
    const presentes = new Set<Element>(regiao ? captionBlocks(regiao.el) : []);
    for (const bloco of presentes) {
      const lido = readCaptionBlock(bloco);
      let estado = blocos.get(bloco);
      if (!estado) blocos.set(bloco, (estado = { name: lido.name, text: '', emittedText: '', timer: undefined }));
      if (estado.name !== lido.name || estado.text !== lido.text) {
        estado.name = lido.name;
        estado.text = lido.text;
        clearTimeout(estado.timer);
        const alvo = estado;
        estado.timer = setTimeout(() => emitirLegenda(alvo), Math.max(0, captionQuietMs - (now() - ultimaMudanca)));
      }
    }
    for (const [bloco, estado] of [...blocos]) {
      if (presentes.has(bloco)) continue;
      if (estado.timer !== undefined) {
        clearTimeout(estado.timer);
        emitirLegenda(estado);
      }
      blocos.delete(bloco);
    }
  };

  const varrerParticipantes = () => {
    const nomes = currentParticipants(doc, tiles);
    const chave = [...nomes].sort().join('\u0001');
    if (chave === participantesChave) return;
    const espera = participantesEm + participantsMinIntervalMs - now();
    if (espera > 0) {
      clearTimeout(participantesTimer);
      participantesTimer = setTimeout(varrerParticipantes, espera);
      return;
    }
    participantesChave = chave;
    participantesEm = now();
    emitir({ kind: 'participants', names: nomes, observedAt: participantesEm, x: { src: 'participants' } });
  };

  const varrer = () => {
    varreduraTimer = undefined;
    if (parado) return;
    tiles = findTiles(doc);
    varrerDestaque();
    varrerLegendas();
    varrerParticipantes();
  };
  const agendarVarredura = () => {
    if (varreduraTimer === undefined) varreduraTimer = setTimeout(varrer, 120);
  };

  const observador = new MutationObserver((registros) => {
    const t = now();
    ultimaMudanca = t;
    for (const r of registros) {
      if (r.type === 'attributes' && r.attributeName === 'class' && r.target instanceof Element) aoMudarClasse(r.target, r.oldValue, t);
    }
    agendarVarredura();
  });
  observador.observe(doc.body, {
    subtree: true,
    childList: true,
    characterData: true,
    attributes: true,
    attributeOldValue: true,
    attributeFilter: ['class', 'aria-label', 'data-participant-id'],
  });
  const intervalo = setInterval(varrer, featuredPollMs);
  varrer();

  return () => {
    parado = true;
    observador.disconnect();
    clearInterval(intervalo);
    clearTimeout(varreduraTimer);
    clearTimeout(participantesTimer);
    for (const estado of blocos.values()) clearTimeout(estado.timer);
    blocos.clear();
  };
}

// ── censo e partes relevantes para a amostra ────────────────────────────────

export function census(doc: Document): Census {
  const porSeletor: Record<string, number> = {};
  for (const seletor of SELECTORS.tile) porSeletor[seletor] = doc.querySelectorAll(seletor).length;
  const tiles = findTiles(doc);
  const fontes: Record<string, number> = {};
  for (const tile of tiles) fontes[tile.nameSrc] = (fontes[tile.nameSrc] ?? 0) + 1;
  const regiao = findCaptionRegion(doc);
  const painel = findPeopleList(doc);
  const botoes = [...doc.querySelectorAll('button[aria-label], [role="button"][aria-label]')]
    .map((b) => b.getAttribute('aria-label') ?? '')
    .filter((rotulo) => SELECTORS.interestingButtons.test(rotulo));
  const destaque = featuredTile(tiles);
  return {
    tileSelectorsMatched: porSeletor,
    tiles: tiles.length,
    tilesWithName: tiles.filter((t) => t.name).length,
    tileNameSources: fontes,
    selfTiles: tiles.filter((t) => t.self).length,
    featuredTile: destaque !== null,
    captionRegion: regiao ? { selector: regiao.selector, blocks: captionBlocks(regiao.el).length } : null,
    captionToggleButtons: [...new Set(botoes)],
    peopleList: painel ? { selector: painel.selector, items: painel.el.querySelectorAll(SELECTORS.peopleItem).length } : null,
    visibility: doc.visibilityState,
    layoutHint: tiles.length === 0 ? 'sem-blocos' : destaque ? 'destaque' : 'grade',
  };
}

function commonAncestor(elementos: Element[]): Element | null {
  const [primeiro, ...resto] = elementos;
  if (!primeiro) return null;
  let atual: Element | null = primeiro;
  while (atual && !resto.every((el) => atual?.contains(el))) atual = atual.parentElement;
  return atual;
}

/** Partes da página que entram na amostra: blocos, legendas e painel de pessoas. */
export function findRelevantRoots(doc: Document): Root[] {
  const raizes: Root[] = [];
  const tiles = findTiles(doc);
  const ancestral = commonAncestor(tiles.map((t) => t.el));
  if (ancestral && ancestral !== doc.body && ancestral !== doc.documentElement) {
    raizes.push({ label: 'blocos', element: ancestral });
  } else {
    tiles.slice(0, 30).forEach((t, i) => raizes.push({ label: `bloco-${i + 1}`, element: t.el }));
  }
  const regiao = findCaptionRegion(doc);
  if (regiao) raizes.push({ label: 'legendas', element: regiao.el });
  const painel = findPeopleList(doc);
  if (painel) raizes.push({ label: 'pessoas', element: painel.el.closest('[role="dialog"], [role="complementary"], aside') ?? painel.el });
  return raizes;
}

/** Nomes que a página mostra, para a anonimização trocar por marcadores. */
export function readNames(doc: Document): string[] {
  const nomes = new Set<string>();
  // "Você" sozinho é rótulo da interface, não nome. "Kauan Sousa (Você)" é nome e precisa ser mascarado.
  const ehRotulo = (nome: string) => (SELECTORS.selfLabels as readonly string[]).includes(nome.toLowerCase());
  const juntar = (nome: string | null) => {
    if (nome && !ehRotulo(nome)) nomes.add(nome);
  };
  for (const tile of findTiles(doc)) juntar(tile.name);
  const painel = findPeopleList(doc);
  if (painel) for (const nome of readPeopleList(painel.el)) juntar(nome);
  const regiao = findCaptionRegion(doc);
  if (regiao) for (const bloco of captionBlocks(regiao.el)) juntar(cleanName(readCaptionBlock(bloco).name).name);
  return [...nomes];
}
