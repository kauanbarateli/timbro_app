// Rascunho da verdade de referência a partir da gravação da Prova A (`niveis.csv` e `linha-do-tempo.json`).
// A referência de verdade é "a ordem dos turnos mais o início de cada fala, marcado na faixa remota".
// Aqui o início sai do nível de áudio de cada faixa; a ordem de quem fala vem de quem leu o roteiro.
// O resultado é um rascunho: confira os tempos ouvindo a gravação antes de confiar nele.

import type { PeopleSpec, Reference, TurnSpec } from './score.ts';

export interface Level {
  t: number;
  micDb: number;
  remoteDb: number;
}

export interface Segment {
  start: number;
  end: number;
}

export interface DetectOptions {
  /** Acima disso o bloco de 100 ms conta como voz. */
  thresholdDb: number;
  /** Silêncio menor que isso não separa duas falas. */
  minGapS: number;
  /** Fala menor que isso é ruído. */
  minLenS: number;
}

export const DETECT_DEFAULTS: DetectOptions = { thresholdDb: -45, minGapS: 0.6, minLenS: 0.4 };

const numero = (texto: string | undefined) => {
  const valor = Number(texto);
  return Number.isFinite(valor) ? valor : -Infinity;
};

/** Cabeçalho esperado: `t_s,microfone_rms,microfone_dbfs,remota_rms,remota_dbfs` (spikes/capture, ticket 02). */
export function parseLevels(csv: string): Level[] {
  const [cabecalho, ...linhas] = csv.trim().split('\n');
  const colunas = (cabecalho ?? '').split(',');
  const indice = (nome: string) => {
    const i = colunas.indexOf(nome);
    if (i < 0) throw new Error(`niveis.csv sem a coluna "${nome}". Colunas: ${colunas.join(', ')}`);
    return i;
  };
  const t = indice('t_s');
  const mic = indice('microfone_dbfs');
  const remota = indice('remota_dbfs');
  return linhas
    .filter((l) => l.trim() !== '')
    .map((linha) => {
      const campos = linha.split(',');
      return { t: numero(campos[t]), micDb: numero(campos[mic]), remoteDb: numero(campos[remota]) };
    });
}

export function detectSegments(niveis: { t: number; db: number }[], parcial: Partial<DetectOptions> = {}): Segment[] {
  const opcoes = { ...DETECT_DEFAULTS, ...parcial };
  if (niveis.length === 0) return [];
  const passo = niveis.length > 1 ? niveis[1]!.t - niveis[0]!.t : 0.1;
  const brutos: Segment[] = [];
  let atual: Segment | null = null;
  for (const nivel of niveis) {
    if (nivel.db > opcoes.thresholdDb) {
      if (atual) atual.end = nivel.t + passo;
      else atual = { start: nivel.t, end: nivel.t + passo };
    } else if (atual) {
      brutos.push(atual);
      atual = null;
    }
  }
  if (atual) brutos.push(atual);

  const juntos: Segment[] = [];
  for (const segmento of brutos) {
    const anterior = juntos[juntos.length - 1];
    if (anterior && segmento.start - anterior.end < opcoes.minGapS) anterior.end = segmento.end;
    else juntos.push({ ...segmento });
  }
  return juntos.filter((s) => s.end - s.start >= opcoes.minLenS);
}

export interface DeriveInput {
  levels: Level[];
  /** Falantes de cada turno, na ordem. Duas chaves = os dois falam juntos. */
  order: string[][];
  /** Chave de quem grava: sua voz está na faixa do microfone. As demais estão na remota. */
  selfKey: string;
  startedAtMs: number;
  scenario: string;
  people: PeopleSpec;
  detect?: Partial<DetectOptions>;
}

export interface DeriveResult {
  reference: Reference;
  problems: string[];
  segments: { microfone: Segment[]; remota: Segment[] };
}

export function deriveReference(entrada: DeriveInput): DeriveResult {
  const microfone = detectSegments(entrada.levels.map((n) => ({ t: n.t, db: n.micDb })), entrada.detect);
  const remota = detectSegments(entrada.levels.map((n) => ({ t: n.t, db: n.remoteDb })), entrada.detect);
  const problemas: string[] = [];

  const turnosDoMic = entrada.order.flatMap((falantes, i) => (falantes.includes(entrada.selfKey) ? [i] : []));
  const turnosRemotos = entrada.order.flatMap((falantes, i) => (falantes.some((f) => f !== entrada.selfKey) ? [i] : []));
  if (turnosDoMic.length !== microfone.length) problemas.push(`Microfone: ${microfone.length} falas detectadas e ${turnosDoMic.length} turnos seus no roteiro.`);
  if (turnosRemotos.length !== remota.length) {
    problemas.push(`Faixa remota: ${remota.length} falas detectadas e ${turnosRemotos.length} turnos de outras pessoas no roteiro. Falas coladas (menos de ${(entrada.detect?.minGapS ?? DETECT_DEFAULTS.minGapS).toLocaleString('pt-BR')} s) se juntam; deixe um respiro entre os turnos.`);
  }

  const turnos: TurnSpec[] = [];
  if (problemas.length === 0) {
    const porIndice = new Map<number, Segment>();
    turnosDoMic.forEach((i, k) => porIndice.set(i, microfone[k]!));
    turnosRemotos.forEach((i, k) => porIndice.set(i, remota[k]!));
    entrada.order.forEach((falantes, i) => {
      const segmento = porIndice.get(i)!;
      turnos.push({ turn: i + 1, speakers: falantes, start: round(segmento.start), end: round(segmento.end) });
    });
  }
  return {
    reference: { scenario: entrada.scenario, startedAtMs: entrada.startedAtMs, people: entrada.people, turns: turnos },
    problems: problemas,
    segments: { microfone, remota },
  };
}

const round = (segundos: number) => Math.round(segundos * 1000) / 1000;
