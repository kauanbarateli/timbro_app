// Pontuação da Prova B (docs/PROVAS.md, "Métricas"): cobertura, precisão e atraso por tipo de sinal.
// Funções puras. A leitura de arquivos e a linha de comando ficam em cli.ts.
//
// Definições, na ordem do PROVAS.md:
//  - Cobertura: turnos de pelo menos `minTurnMs` com algum sinal de nome sobreposto, depois da correção de atraso,
//    divididos pelo total de turnos. `coverageEligible` divide só pelos turnos elegíveis (≥ minTurnMs).
//  - Precisão: sinais de nome (speaking:start e caption) cujo nome é o de quem falava, divididos pelo total de sinais.
//  - Atraso: `observedAt` menos o início real da fala, mediana e p90 (interpolação linear), em ms, sem correção.
// Toda linha traz o número de turnos e de sinais avaliados.

export interface PersonSpec {
  /** Nomes de exibição que o Meet mostra para essa pessoa (ex.: "Você" e o nome dela). */
  names: string[];
  /** Identificadores de bloco (`x.pid`) dessa pessoa. Só servem para distinguir homônimos (B6). */
  pids?: string[];
  /** A própria pessoa que grava. Fica de fora do escopo "remotos". */
  self?: boolean;
}

export type PeopleSpec = Record<string, string[] | PersonSpec>;

export interface TurnSpec {
  turn: number;
  /** Chaves de `people`. Duas chaves = fala simultânea. */
  speakers: string[];
  /** Segundos desde `startedAtMs`. */
  start: number;
  end: number;
}

export interface Reference {
  scenario?: string;
  /** Instante, em ms de relógio de parede, a que se referem os segundos de `turns`. */
  startedAtMs: number;
  people: PeopleSpec;
  turns: TurnSpec[];
}

export type Kind = 'speaking' | 'caption' | 'participants';

export interface Signal {
  kind: Kind;
  observedAt: number;
  receivedAt?: number;
  name?: string;
  state?: 'start' | 'end';
  names?: string[];
  src?: string;
  pid?: string;
}

export interface Options {
  /** Tolerância de borda do turno, em ms. */
  tolMs: number;
  /** Turno mínimo para contar na cobertura e no atraso. */
  minTurnMs: number;
  /** Quanto depois do fim do turno ainda vale uma legenda (silêncio de 700 ms do adaptador + renderização). */
  captionTailMs: number;
  /** Quanto antes do início da fala um sinal ainda é o primeiro daquele turno. */
  preMs: number;
  /** Correção de atraso do indicador de fala: "auto" usa a mediana do próprio grupo, ou um valor em ms. */
  correction: 'auto' | number;
  /** Soma ao relógio da referência, para corrigir o desalinhamento entre as gravações. */
  offsetMs: number;
}

export const DEFAULTS: Options = { tolMs: 500, minTurnMs: 2000, captionTailMs: 2500, preMs: 1000, correction: 'auto', offsetMs: 0 };

export type ScopeId = 'todos' | 'remotos';

export interface GroupScore {
  label: string;
  signals: number;
  correct: number;
  wrong: number;
  ambiguous: number;
  unmapped: number;
  turnsTotal: number;
  turnsEligible: number;
  turnsCovered: number;
  /** Turnos cobertos por um sinal que nomeia um dos falantes do turno. */
  turnsCoveredRight: number;
  /** Intervalos de fala que ficaram abertos até o fim dos sinais. Muitos indicam um "fim" que nunca vem. */
  openIntervals: number;
  delays: number[];
  delaysFromEnd: number[];
  corrections: number[];
}

export interface ScopeScore {
  scope: ScopeId;
  turnsTotal: number;
  turnsEligible: number;
  groups: GroupScore[];
}

export interface ParticipantsScore {
  lists: number;
  expected: number;
  found: number;
  unmappedNames: number;
  firstListDelayMs: number | null;
}

export interface ScenarioScore {
  scenario: string;
  scopes: ScopeScore[];
  participants: ParticipantsScore;
  warnings: string[];
}

// ── utilidades ───────────────────────────────────────────────────────────────

export const normalizeName = (nome: string) => nome.normalize('NFC').trim().replace(/\s+/gu, ' ').toLocaleLowerCase('pt-BR');

/** Percentil por interpolação linear (tipo 7). `null` sem amostras. */
export function percentile(valores: number[], p: number): number | null {
  if (valores.length === 0) return null;
  const ordenados = [...valores].sort((a, b) => a - b);
  const h = (ordenados.length - 1) * p;
  const baixo = Math.floor(h);
  const alto = Math.ceil(h);
  return ordenados[baixo]! + (h - baixo) * (ordenados[alto]! - ordenados[baixo]!);
}

export const median = (valores: number[]) => percentile(valores, 0.5);

interface Person {
  key: string;
  names: Set<string>;
  pids: Set<string>;
  self: boolean;
}

function personsOf(people: PeopleSpec): Person[] {
  return Object.entries(people).map(([key, spec]) => {
    const completo: PersonSpec = Array.isArray(spec) ? { names: spec } : spec;
    return { key, names: new Set(completo.names.map(normalizeName)), pids: new Set(completo.pids ?? []), self: completo.self === true };
  });
}

type Resolved = { kind: 'person'; key: string } | { kind: 'ambiguous' } | { kind: 'unmapped' };

function resolve(sinal: Signal, pessoas: Person[]): Resolved {
  if (sinal.pid) {
    const porPid = pessoas.filter((p) => p.pids.has(sinal.pid!));
    if (porPid.length === 1) return { kind: 'person', key: porPid[0]!.key };
  }
  const nome = normalizeName(sinal.name ?? '');
  const candidatas = pessoas.filter((p) => p.names.has(nome));
  if (candidatas.length === 1) return { kind: 'person', key: candidatas[0]!.key };
  return candidatas.length === 0 ? { kind: 'unmapped' } : { kind: 'ambiguous' };
}

interface AbsTurn {
  turn: number;
  speakers: string[];
  start: number;
  end: number;
}

const absolute = (ref: Reference, opcoes: Options): AbsTurn[] =>
  ref.turns.map((t) => ({
    turn: t.turn,
    speakers: t.speakers,
    start: ref.startedAtMs + opcoes.offsetMs + t.start * 1000,
    end: ref.startedAtMs + opcoes.offsetMs + t.end * 1000,
  }));

interface Point {
  signal: Signal;
  who: Resolved;
}

interface Interval {
  who: Resolved;
  start: number;
  end: number;
  open: boolean;
}

/** `speaking:start` abre e `speaking:end` fecha, por bloco. Sem `end`, o intervalo vai até o último sinal. */
function intervalsOf(sinais: Signal[], pessoas: Person[], fim: number): Interval[] {
  const ordenados = sinais.filter((s) => s.kind === 'speaking').sort((a, b) => a.observedAt - b.observedAt);
  const abertos = new Map<string, { who: Resolved; start: number }>();
  const saida: Interval[] = [];
  for (const sinal of ordenados) {
    const chave = `${sinal.pid ?? ''}|${normalizeName(sinal.name ?? '')}`;
    if (sinal.state === 'start') {
      if (!abertos.has(chave)) abertos.set(chave, { who: resolve(sinal, pessoas), start: sinal.observedAt });
    } else {
      const aberto = abertos.get(chave);
      if (aberto) {
        saida.push({ who: aberto.who, start: aberto.start, end: sinal.observedAt, open: false });
        abertos.delete(chave);
      }
    }
  }
  for (const aberto of abertos.values()) saida.push({ who: aberto.who, start: aberto.start, end: Math.max(fim, aberto.start), open: true });
  return saida;
}

const isPoint = (s: Signal) => (s.kind === 'speaking' && s.state === 'start') || s.kind === 'caption';

function emptyGroup(label: string): GroupScore {
  return { label, signals: 0, correct: 0, wrong: 0, ambiguous: 0, unmapped: 0, turnsTotal: 0, turnsEligible: 0, turnsCovered: 0, turnsCoveredRight: 0, openIntervals: 0, delays: [], delaysFromEnd: [], corrections: [] };
}

interface Context {
  pessoas: Person[];
  turnos: AbsTurn[];
  opcoes: Options;
  scope: ScopeId;
}

const selfKeys = (pessoas: Person[]) => new Set(pessoas.filter((p) => p.self).map((p) => p.key));

function scoreGroup(label: string, sinais: Signal[], ctx: Context, fixedCorrection?: { speaking: number; caption: number }): GroupScore {
  const { pessoas, opcoes, scope } = ctx;
  const euKeys = selfKeys(pessoas);
  const remotos = scope === 'remotos';
  const turnos = remotos ? ctx.turnos.filter((t) => t.speakers.some((s) => !euKeys.has(s))) : ctx.turnos;
  const falantesDe = (t: AbsTurn) => (remotos ? t.speakers.filter((s) => !euKeys.has(s)) : t.speakers);

  const grupo = emptyGroup(label);
  grupo.turnsTotal = turnos.length;
  grupo.turnsEligible = turnos.filter((t) => t.end - t.start >= opcoes.minTurnMs).length;

  const pontos: Point[] = sinais
    .filter(isPoint)
    .map((signal) => ({ signal, who: resolve(signal, pessoas) }))
    .filter((p) => !(remotos && p.who.kind === 'person' && euKeys.has(p.who.key)));
  const fimDosSinais = sinais.reduce((m, s) => Math.max(m, s.observedAt), 0);

  const folga = (kind: Kind) => (kind === 'caption' ? opcoes.tolMs + opcoes.captionTailMs : opcoes.tolMs);

  // Atraso bruto: o primeiro sinal certo de cada falante em cada turno elegível.
  const primeiros = (kind: Kind) => {
    const amostras: number[] = [];
    for (const t of turnos) {
      if (t.end - t.start < opcoes.minTurnMs) continue;
      for (const falante of falantesDe(t)) {
        const candidatos = pontos
          .filter((p) => p.signal.kind === kind && p.who.kind === 'person' && p.who.key === falante && p.signal.observedAt >= t.start - opcoes.preMs && p.signal.observedAt <= t.end + folga(kind))
          .sort((a, b) => a.signal.observedAt - b.signal.observedAt);
        if (candidatos[0]) amostras.push(candidatos[0].signal.observedAt - t.start);
      }
    }
    return amostras;
  };
  const atrasoFala = primeiros('speaking');
  const atrasoLegenda = primeiros('caption');
  grupo.delays = [...atrasoFala, ...atrasoLegenda];

  // Fim da legenda: o último sinal certo de cada falante, em relação ao fim do turno.
  for (const t of turnos) {
    if (t.end - t.start < opcoes.minTurnMs) continue;
    for (const falante of falantesDe(t)) {
      const candidatos = pontos
        .filter((p) => p.signal.kind === 'caption' && p.who.kind === 'person' && p.who.key === falante && p.signal.observedAt >= t.start - opcoes.preMs && p.signal.observedAt <= t.end + folga('caption'))
        .sort((a, b) => b.signal.observedAt - a.signal.observedAt);
      if (candidatos[0]) grupo.delaysFromEnd.push(candidatos[0].signal.observedAt - t.end);
    }
  }

  // Correção de atraso: só o indicador de fala tem atraso de uma vez só. Legendas chegam em pedaços durante o turno.
  const correcao = fixedCorrection ?? {
    speaking: opcoes.correction === 'auto' ? (median(atrasoFala) ?? 0) : opcoes.correction,
    caption: 0,
  };
  if (pontos.some((p) => p.signal.kind === 'speaking')) grupo.corrections.push(correcao.speaking);
  const corrigido = (s: Signal) => s.observedAt - (s.kind === 'speaking' ? correcao.speaking : correcao.caption);

  // Precisão.
  for (const ponto of pontos) {
    grupo.signals++;
    if (ponto.who.kind === 'unmapped') {
      grupo.unmapped++;
      grupo.wrong++;
      continue;
    }
    if (ponto.who.kind === 'ambiguous') {
      grupo.ambiguous++;
      grupo.wrong++;
      continue;
    }
    const quem = ponto.who.key;
    const t = corrigido(ponto.signal);
    const certo = turnos.some((turno) => turno.speakers.includes(quem) && t >= turno.start - opcoes.tolMs && t <= turno.end + folga(ponto.signal.kind));
    if (certo) grupo.correct++;
    else grupo.wrong++;
  }

  // Cobertura: intervalos de fala corrigidos e pontos de legenda que tocam o turno.
  const ehEu = (s: Signal) => {
    const quem = resolve(s, pessoas);
    return quem.kind === 'person' && euKeys.has(quem.key);
  };
  const intervalos = intervalsOf(
    sinais.filter((s) => !(remotos && s.kind === 'speaking' && ehEu(s))),
    pessoas,
    fimDosSinais,
  ).map((i) => ({ ...i, start: i.start - correcao.speaking, end: i.end - correcao.speaking }));
  grupo.openIntervals = intervalos.filter((i) => i.open).length;

  for (const t of turnos) {
    if (t.end - t.start < opcoes.minTurnMs) continue;
    const tocaIntervalo = (i: Interval) => i.start <= t.end + opcoes.tolMs && i.end >= t.start - opcoes.tolMs;
    const tocaLegenda = (p: Point) => {
      const instante = corrigido(p.signal);
      return p.signal.kind === 'caption' && instante >= t.start - opcoes.tolMs && instante <= t.end + folga('caption');
    };
    const intervalosQueTocam = intervalos.filter(tocaIntervalo);
    const legendasQueTocam = pontos.filter(tocaLegenda);
    if (intervalosQueTocam.length + legendasQueTocam.length > 0) grupo.turnsCovered++;
    const falantes = falantesDe(t);
    const certo =
      intervalosQueTocam.some((i) => i.who.kind === 'person' && falantes.includes(i.who.key)) ||
      legendasQueTocam.some((p) => p.who.kind === 'person' && falantes.includes(p.who.key));
    if (certo) grupo.turnsCoveredRight++;
  }
  return grupo;
}

function scoreParticipants(sinais: Signal[], pessoas: Person[], base: number): ParticipantsScore {
  const listas = sinais.filter((s) => s.kind === 'participants').sort((a, b) => a.observedAt - b.observedAt);
  const vistos = new Set<string>();
  const sobras = new Set<string>();
  for (const lista of listas) {
    for (const nome of lista.names ?? []) {
      const norma = normalizeName(nome);
      const pessoa = pessoas.find((p) => p.names.has(norma));
      if (pessoa) vistos.add(pessoa.key);
      else sobras.add(norma);
    }
  }
  return { lists: listas.length, expected: pessoas.length, found: vistos.size, unmappedNames: sobras.size, firstListDelayMs: listas[0] ? listas[0].observedAt - base : null };
}

// ── pontuação de um cenário ──────────────────────────────────────────────────

export function scoreScenario(sinais: Signal[], referencia: Reference, parcial: Partial<Options> = {}): ScenarioScore {
  const opcoes: Options = { ...DEFAULTS, ...parcial };
  const pessoas = personsOf(referencia.people);
  const turnos = absolute(referencia, opcoes);
  const avisos: string[] = [];
  if (!sinais.some((s) => s.kind !== 'participants')) avisos.push('Nenhum sinal de nome (speaking ou caption) neste cenário.');
  if (referencia.turns.length === 0) avisos.push('A referência não tem turnos.');
  const desconhecidas = referencia.turns.flatMap((t) => t.speakers).filter((k) => !(k in referencia.people));
  if (desconhecidas.length > 0) avisos.push(`Falantes fora de "people": ${[...new Set(desconhecidas)].join(', ')}.`);

  const escopos: ScopeScore[] = (['todos', 'remotos'] as const).map((scope) => {
    const ctx: Context = { pessoas, turnos, opcoes, scope };
    const nomeDeSinal = sinais.filter((s) => s.kind !== 'participants');
    const fala = nomeDeSinal.filter((s) => s.kind === 'speaking');
    const legenda = nomeDeSinal.filter((s) => s.kind === 'caption');
    const grupos: GroupScore[] = [];
    const grupoFala = scoreGroup('speaking', fala, ctx);
    const grupoLegenda = scoreGroup('caption', legenda, ctx);
    grupos.push(grupoFala, grupoLegenda);
    // Sinais de nome: união, com a correção que cada tipo achou sozinho.
    grupos.push(scoreGroup('speaking + caption', nomeDeSinal, ctx, { speaking: grupoFala.corrections[0] ?? 0, caption: 0 }));
    // Por estratégia do adaptador (x.src): mostra qual seletor funciona.
    for (const kind of ['speaking', 'caption'] as const) {
      const porSrc = new Map<string, Signal[]>();
      for (const s of nomeDeSinal.filter((x) => x.kind === kind)) porSrc.set(s.src ?? '?', [...(porSrc.get(s.src ?? '?') ?? []), s]);
      if (porSrc.size > 1 || (porSrc.size === 1 && !porSrc.has('?'))) {
        for (const [src, doGrupo] of [...porSrc].sort(([a], [b]) => a.localeCompare(b))) grupos.push(scoreGroup(`${kind}/${src}`, doGrupo, ctx));
      }
    }
    const base = grupos[0]!;
    return { scope, turnsTotal: base.turnsTotal, turnsEligible: base.turnsEligible, groups: grupos };
  });

  const todos = escopos[0]!;
  if (todos.turnsTotal < 30) avisos.push(`${todos.turnsTotal} turnos neste cenário. O resultado mínimo da prova pede 30 ou mais, somando cenários.`);
  return { scenario: referencia.scenario ?? '?', scopes: escopos, participants: scoreParticipants(sinais, pessoas, referencia.startedAtMs + opcoes.offsetMs), warnings: avisos };
}

// ── soma de cenários e números finais ────────────────────────────────────────

export function mergeScenarios(cenarios: ScenarioScore[]): ScenarioScore {
  if (cenarios.length === 1) return cenarios[0]!;
  const escopos = (['todos', 'remotos'] as const).map((scope): ScopeScore => {
    const porRotulo = new Map<string, GroupScore>();
    let turnsTotal = 0;
    let turnsEligible = 0;
    for (const cenario of cenarios) {
      const escopo = cenario.scopes.find((e) => e.scope === scope)!;
      turnsTotal += escopo.turnsTotal;
      turnsEligible += escopo.turnsEligible;
      for (const g of escopo.groups) {
        const soma = porRotulo.get(g.label) ?? emptyGroup(g.label);
        soma.signals += g.signals;
        soma.correct += g.correct;
        soma.wrong += g.wrong;
        soma.ambiguous += g.ambiguous;
        soma.unmapped += g.unmapped;
        soma.turnsTotal += g.turnsTotal;
        soma.turnsEligible += g.turnsEligible;
        soma.turnsCovered += g.turnsCovered;
        soma.turnsCoveredRight += g.turnsCoveredRight;
        soma.openIntervals += g.openIntervals;
        soma.delays.push(...g.delays);
        soma.delaysFromEnd.push(...g.delaysFromEnd);
        soma.corrections.push(...g.corrections);
        porRotulo.set(g.label, soma);
      }
    }
    return { scope, turnsTotal, turnsEligible, groups: [...porRotulo.values()] };
  });
  const participants = cenarios.map((c) => c.participants);
  return {
    scenario: cenarios.map((c) => c.scenario).join(' + '),
    scopes: escopos,
    participants: {
      lists: participants.reduce((s, p) => s + p.lists, 0),
      expected: Math.max(...participants.map((p) => p.expected)),
      found: Math.max(...participants.map((p) => p.found)),
      unmappedNames: Math.max(...participants.map((p) => p.unmappedNames)),
      firstListDelayMs: median(participants.flatMap((p) => (p.firstListDelayMs === null ? [] : [p.firstListDelayMs]))),
    },
    warnings: [...new Set(cenarios.flatMap((c) => c.warnings.filter((w) => !w.includes('turnos neste cenário'))))].concat(
      escopos[0]!.turnsTotal < 30 ? [`${escopos[0]!.turnsTotal} turnos no total. O resultado mínimo da prova pede 30 ou mais.`] : [],
    ),
  };
}

export interface GroupSummary {
  label: string;
  signals: number;
  precision: number | null;
  correct: number;
  turnsTotal: number;
  turnsEligible: number;
  turnsCovered: number;
  coverage: number | null;
  coverageEligible: number | null;
  coverageRight: number | null;
  delayN: number;
  delayMedianMs: number | null;
  delayP90Ms: number | null;
  delayFromEndMedianMs: number | null;
  delayFromEndP90Ms: number | null;
  correctionMs: number | null;
  ambiguous: number;
  unmapped: number;
  openIntervals: number;
}

const ratio = (a: number, b: number) => (b === 0 ? null : a / b);

export function summarize(g: GroupScore): GroupSummary {
  return {
    label: g.label,
    signals: g.signals,
    correct: g.correct,
    precision: ratio(g.correct, g.signals),
    turnsTotal: g.turnsTotal,
    turnsEligible: g.turnsEligible,
    turnsCovered: g.turnsCovered,
    coverage: ratio(g.turnsCovered, g.turnsTotal),
    coverageEligible: ratio(g.turnsCovered, g.turnsEligible),
    coverageRight: ratio(g.turnsCoveredRight, g.turnsEligible),
    delayN: g.delays.length,
    delayMedianMs: median(g.delays),
    delayP90Ms: percentile(g.delays, 0.9),
    delayFromEndMedianMs: median(g.delaysFromEnd),
    delayFromEndP90Ms: percentile(g.delaysFromEnd, 0.9),
    correctionMs: median(g.corrections),
    ambiguous: g.ambiguous,
    unmapped: g.unmapped,
    openIntervals: g.openIntervals,
  };
}

// ── leitura de sinais.jsonl ──────────────────────────────────────────────────

export interface ParsedSignals {
  signals: Signal[];
  skippedLines: number;
}

/** Cada linha é `{"receivedAt":N,"message":{…}}`. Só mensagens `signal` entram; o resto (hello, diag…) é ignorado. */
export function parseSignals(texto: string): ParsedSignals {
  const sinais: Signal[] = [];
  let ignoradas = 0;
  for (const linha of texto.split('\n')) {
    if (linha.trim() === '') continue;
    let registro: { receivedAt?: unknown; message?: Record<string, unknown> };
    try {
      registro = JSON.parse(linha) as typeof registro;
    } catch {
      ignoradas++;
      continue;
    }
    const m = registro.message;
    if (!m || m.type !== 'signal') continue;
    const kind = m.kind;
    if ((kind !== 'speaking' && kind !== 'caption' && kind !== 'participants') || typeof m.observedAt !== 'number') {
      ignoradas++;
      continue;
    }
    const x = (m.x ?? {}) as Record<string, unknown>;
    sinais.push({
      kind,
      observedAt: m.observedAt,
      ...(typeof registro.receivedAt === 'number' ? { receivedAt: registro.receivedAt } : {}),
      ...(typeof m.name === 'string' ? { name: m.name } : {}),
      ...(m.state === 'start' || m.state === 'end' ? { state: m.state } : {}),
      ...(Array.isArray(m.names) ? { names: m.names.filter((n): n is string => typeof n === 'string') } : {}),
      ...(typeof x.src === 'string' ? { src: x.src } : {}),
      ...(typeof x.pid === 'string' ? { pid: x.pid } : {}),
    });
  }
  return { signals: sinais, skippedLines: ignoradas };
}

// ── texto para o RESULTADOS-B.md ─────────────────────────────────────────────

const pct = (v: number | null) => (v === null ? 'n/d' : `${(v * 100).toLocaleString('pt-BR', { minimumFractionDigits: 1, maximumFractionDigits: 1 })}%`);
const seg = (ms: number | null) => (ms === null ? 'n/d' : `${(ms / 1000).toLocaleString('pt-BR', { minimumFractionDigits: 2, maximumFractionDigits: 2 })} s`);

export function renderMarkdown(resultado: ScenarioScore): string {
  const linhas: string[] = [`### Pontuação · ${resultado.scenario}`, ''];
  for (const escopo of resultado.scopes) {
    linhas.push(
      `**${escopo.scope === 'todos' ? 'Todos os falantes' : 'Só vozes remotas (sem você)'}** · ${escopo.turnsTotal} turnos, ${escopo.turnsEligible} com 2 s ou mais`,
      '',
      '| Sinal | Sinais | Precisão | Cobertura (turnos) | Cobertura (elegíveis) | Nome certo no turno | Atraso mediana | Atraso p90 | Atrasos (n) | Correção |',
      '|---|---|---|---|---|---|---|---|---|---|',
    );
    for (const grupo of escopo.groups) {
      const s = summarize(grupo);
      const extras = [s.ambiguous ? `${s.ambiguous} ambíguos` : '', s.unmapped ? `${s.unmapped} sem pessoa` : '', s.openIntervals ? `${s.openIntervals} sem fim` : ''].filter(Boolean);
      linhas.push(
        `| ${s.label} | ${s.signals} (${s.correct} certos${extras.length ? `; ${extras.join(', ')}` : ''}) | ${pct(s.precision)} | ${pct(s.coverage)} (${s.turnsCovered}/${s.turnsTotal}) | ${pct(s.coverageEligible)} (${s.turnsCovered}/${s.turnsEligible}) | ${pct(s.coverageRight)} | ${seg(s.delayMedianMs)} | ${seg(s.delayP90Ms)} | ${s.delayN} | ${seg(s.correctionMs)} |`,
      );
    }
    linhas.push('');
  }
  const legendas = resultado.scopes[0]?.groups.find((g) => g.label === 'caption');
  if (legendas && legendas.delaysFromEnd.length > 0) {
    const s = summarize(legendas);
    linhas.push(`Legenda, atraso em relação ao **fim** da fala: mediana ${seg(s.delayFromEndMedianMs)}, p90 ${seg(s.delayFromEndP90Ms)} (${legendas.delaysFromEnd.length} falas).`, '');
  }
  const p = resultado.participants;
  linhas.push(
    `**Lista de participantes:** ${p.lists} listas · ${p.found} de ${p.expected} pessoas da referência encontradas · ${p.unmappedNames} nomes sem pessoa na referência · primeira lista ${seg(p.firstListDelayMs)} depois do início da referência.`,
    '',
  );
  for (const aviso of resultado.warnings) linhas.push(`> ${aviso}`);
  return `${linhas.join('\n').trimEnd()}\n`;
}
