import { describe, expect, it } from 'vitest';
import { deriveReference, detectSegments, parseLevels, type Level } from './derive.ts';
import type { PeopleSpec } from './score.ts';

const CABECALHO = 't_s,microfone_rms,microfone_dbfs,remota_rms,remota_dbfs';

/** Gera niveis.csv sintético: cada trecho liga uma faixa (−20 dBFS) e o resto fica em silêncio (−90). */
function csv(duracao: number, mic: [number, number][], remota: [number, number][]) {
  const linhas = [CABECALHO];
  for (let i = 0; i < duracao * 10; i++) {
    const t = i / 10;
    const ativo = (trechos: [number, number][]) => trechos.some(([a, b]) => t >= a && t < b);
    linhas.push(`${t.toFixed(1)},0.1,${ativo(mic) ? '-20.0' : '-90.0'},0.1,${ativo(remota) ? '-20.0' : '-90.0'}`);
  }
  return linhas.join('\n');
}

describe('niveis.csv', () => {
  it('lê as colunas pelo nome e trata -inf como silêncio', () => {
    const niveis = parseLevels(`${CABECALHO}\n0.0,0,-inf,0,-120.0\n0.1,0.1,-20.0,0.2,-14.0\n`);
    expect(niveis).toEqual([
      { t: 0, micDb: -Infinity, remoteDb: -120 },
      { t: 0.1, micDb: -20, remoteDb: -14 },
    ]);
  });

  it('recusa o arquivo sem a coluna esperada, dizendo quais há', () => {
    expect(() => parseLevels('a,b\n1,2')).toThrow(/sem a coluna "t_s"/u);
  });
});

describe('detecção de falas', () => {
  const niveis = (db: number[]) => db.map((valor, i) => ({ t: i / 10, db: valor }));

  it('marca começo e fim do trecho acima do limiar', () => {
    const db = [...Array(10).fill(-90), ...Array(30).fill(-20), ...Array(10).fill(-90)];
    expect(detectSegments(niveis(db))).toEqual([{ start: 1, end: 4 }]);
  });

  it('junta falas separadas por menos de 0,6 s e descarta ruídos curtos', () => {
    const db = [...Array(10).fill(-20), ...Array(5).fill(-90), ...Array(10).fill(-20), ...Array(20).fill(-90), ...Array(2).fill(-20), ...Array(10).fill(-90)];
    const segmentos = detectSegments(niveis(db));
    expect(segmentos).toHaveLength(1);
    expect(segmentos[0]!.start).toBe(0);
    expect(segmentos[0]!.end).toBeCloseTo(2.5, 10);
  });

  it('um respiro de 0,6 s ou mais separa as falas', () => {
    const db = [...Array(10).fill(-20), ...Array(6).fill(-90), ...Array(10).fill(-20)];
    expect(detectSegments(niveis(db))).toHaveLength(2);
  });
});

describe('referência derivada do roteiro', () => {
  const pessoas: PeopleSpec = { voce: { names: ['Você'], self: true }, b: ['Teste B'], c: ['Teste C'] };
  const entrada = (niveis: Level[], ordem: string[][]) => ({ levels: niveis, order: ordem, selfKey: 'voce', startedAtMs: 5000, scenario: 'B3', people: pessoas });

  it('pareia as falas do microfone com os seus turnos e as da remota com os dos outros', () => {
    const niveis = parseLevels(csv(30, [[1, 6], [20, 24]], [[8, 14], [15, 18]]));
    const r = deriveReference(entrada(niveis, [['voce'], ['b'], ['c'], ['voce']]));
    expect(r.problems).toEqual([]);
    expect(r.reference.turns).toEqual([
      { turn: 1, speakers: ['voce'], start: 1, end: 6 },
      { turn: 2, speakers: ['b'], start: 8, end: 14 },
      { turn: 3, speakers: ['c'], start: 15, end: 18 },
      { turn: 4, speakers: ['voce'], start: 20, end: 24 },
    ]);
    expect(r.reference.startedAtMs).toBe(5000);
  });

  it('com contagens diferentes não inventa turnos: devolve os problemas e as falas achadas', () => {
    const niveis = parseLevels(csv(30, [[1, 6]], [[8, 18]])); // a remota veio colada: duas falas viraram uma
    const r = deriveReference(entrada(niveis, [['voce'], ['b'], ['c']]));
    expect(r.reference.turns).toEqual([]);
    expect(r.problems).toHaveLength(1);
    expect(r.problems[0]).toContain('1 falas detectadas e 2 turnos');
    expect(r.segments.remota).toEqual([{ start: 8, end: 18 }]);
  });
});
