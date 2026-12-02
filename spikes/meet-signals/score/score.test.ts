import { describe, expect, it } from 'vitest';
import { mergeScenarios, parseSignals, percentile, renderMarkdown, scoreScenario, summarize, type Reference, type Signal } from './score.ts';

const BASE = 1_796_000_000_000;
const em = (s: number) => BASE + Math.round(s * 1000);

const referencia: Reference = {
  scenario: 'T',
  startedAtMs: BASE,
  people: { voce: { names: ['Você'], self: true }, b: ['Teste B'], c: ['Teste C'] },
  turns: [
    { turn: 1, speakers: ['voce'], start: 0, end: 10 },
    { turn: 2, speakers: ['b'], start: 12, end: 22 },
    { turn: 3, speakers: ['c'], start: 24, end: 34 },
    { turn: 4, speakers: ['voce'], start: 36, end: 40 },
    { turn: 5, speakers: ['b'], start: 42, end: 43.5 },
    { turn: 6, speakers: ['b', 'c'], start: 45, end: 48 },
  ],
};

const inicio = (nome: string, s: number, src = 'tile'): Signal => ({ kind: 'speaking', state: 'start', name: nome, observedAt: em(s), src });
const fim = (nome: string, s: number, src = 'tile'): Signal => ({ kind: 'speaking', state: 'end', name: nome, observedAt: em(s), src });
const legenda = (nome: string, s: number): Signal => ({ kind: 'caption', name: nome, observedAt: em(s), src: 'caption' });

const sinais: Signal[] = [
  inicio('Você', 0.8), fim('Você', 11),
  inicio('Teste B', 12.8), fim('Teste B', 23),
  inicio('Teste C', 20), // errado: era a vez do B
  inicio('Teste C', 24.8), fim('Teste C', 35),
  inicio('Fulano', 30), fim('Fulano', 31), // ninguém da referência
  inicio('Você', 36.8), fim('Você', 41),
  inicio('Teste B', 43.0), fim('Teste B', 44),
  inicio('Teste B', 45.9), inicio('Teste C', 46.1), fim('Teste B', 49), fim('Teste C', 49),
];

const grupo = (r: ReturnType<typeof scoreScenario>, escopo: 'todos' | 'remotos', rotulo: string) =>
  summarize(r.scopes.find((e) => e.scope === escopo)!.groups.find((g) => g.label === rotulo)!);

describe('percentil', () => {
  it('interpola linearmente e devolve null sem amostras', () => {
    expect(percentile([], 0.5)).toBeNull();
    expect(percentile([7], 0.9)).toBe(7);
    expect(percentile([1, 2, 3, 4], 0.5)).toBe(2.5);
    expect(percentile([0.8, 0.8, 0.8, 0.8, 0.9, 1.1], 0.9)).toBeCloseTo(1.0, 10);
    expect(percentile([5, 1, 3], 0), 'ordena antes').toBe(1);
  });
});

describe('indicador de fala · todos os falantes', () => {
  const r = scoreScenario(sinais, referencia);
  const g = grupo(r, 'todos', 'speaking');

  it('precisão: nome certo no turno, contando o nome fora da referência como erro', () => {
    expect(g.signals).toBe(9); // 8 inícios + o de Fulano
    expect(g.correct).toBe(7);
    expect(g.unmapped).toBe(1);
    expect(g.precision).toBeCloseTo(7 / 9, 10);
  });

  it('atraso: início do primeiro sinal certo de cada falante, em turnos de 2 s ou mais, sem correção', () => {
    expect(g.delayN).toBe(6); // turnos 1, 2, 3, 4 e os dois falantes do 6
    expect(g.delayMedianMs).toBeCloseTo(800, 5);
    expect(g.delayP90Ms).toBeCloseTo(1000, 5);
    expect(g.correctionMs).toBeCloseTo(800, 5);
  });

  it('cobertura: divide pelo total de turnos, e pelos elegíveis à parte', () => {
    expect(g.turnsTotal).toBe(6);
    expect(g.turnsEligible).toBe(5); // o turno 5 tem 1,5 s
    expect(g.turnsCovered).toBe(5);
    expect(g.coverage).toBeCloseTo(5 / 6, 10);
    expect(g.coverageEligible).toBe(1);
    expect(g.coverageRight).toBe(1);
  });
});

describe('escopo "remotos" ignora você', () => {
  const r = scoreScenario(sinais, referencia);
  const g = grupo(r, 'remotos', 'speaking');

  it('tira os turnos e os sinais da própria pessoa', () => {
    expect(g.turnsTotal).toBe(4);
    expect(g.turnsEligible).toBe(3);
    expect(g.signals).toBe(7);
    expect(g.correct).toBe(5);
    expect(g.precision).toBeCloseTo(5 / 7, 10);
    expect(g.delayN).toBe(4);
    expect(g.delayMedianMs).toBeCloseTo(850, 5);
  });
});

describe('legendas', () => {
  const comLegenda = [...sinais, legenda('Teste B', 14), legenda('Teste B', 18), legenda('Teste B', 21.5), legenda('Teste C', 26), legenda('Teste C', 35.9), legenda('Teste B', 28)];
  const r = scoreScenario(comLegenda, referencia);
  const g = grupo(r, 'todos', 'caption');

  it('aceita legenda até a cauda depois do fim do turno e conta a fora de hora como erro', () => {
    expect(g.signals).toBe(6);
    expect(g.correct).toBe(5); // a do Teste B aos 28 s caiu no turno do Teste C
    expect(g.precision).toBeCloseTo(5 / 6, 10);
  });

  it('atraso é o da primeira legenda certa; o fim da legenda sai à parte', () => {
    expect(g.delayN).toBe(2); // turnos 2 e 3
    expect(g.delayMedianMs).toBeCloseTo(2000, 5);
    expect(g.delayFromEndMedianMs).toBeCloseTo((-500 + 1900) / 2, 5);
  });

  it('a união conta indicador e legenda juntos', () => {
    const uniao = grupo(r, 'todos', 'speaking + caption');
    expect(uniao.signals).toBe(9 + 6);
    expect(uniao.correct).toBe(7 + 5);
  });
});

describe('legenda não leva correção de atraso', () => {
  it('uma legenda 0,3 s antes do turno ainda cabe na tolerância; deslocá-la a faria errar', () => {
    const g = grupo(scoreScenario([legenda('Teste B', 11.7)], referencia), 'todos', 'caption');
    expect(g.correct).toBe(1);
    expect(g.correctionMs).toBeNull();
  });
});

describe('sem sinais', () => {
  it('avisa e devolve razões nulas, sem dividir por zero', () => {
    const r = scoreScenario([], referencia);
    expect(r.warnings.join(' ')).toContain('Nenhum sinal de nome');
    const g = grupo(r, 'todos', 'speaking');
    expect(g.precision).toBeNull();
    expect(g.delayMedianMs).toBeNull();
    expect(g.coverage).toBe(0);
  });
});

describe('estratégia do adaptador (x.src)', () => {
  it('pontua cada seletor separado quando há mais de um', () => {
    const mistos = sinais.map((s, i) => (s.kind === 'speaking' && i % 2 === 0 ? { ...s, src: 'featured' } : s));
    const r = scoreScenario(mistos, referencia);
    const rotulos = r.scopes[0]!.groups.map((g) => g.label);
    expect(rotulos).toContain('speaking/featured');
    expect(rotulos).toContain('speaking/tile');
  });
});

describe('nomes iguais (B6)', () => {
  const duas: Reference = {
    startedAtMs: BASE,
    people: { b: { names: ['Teste B'], pids: ['p1'] }, c: { names: ['Teste B'], pids: ['p2'] } },
    turns: [
      { turn: 1, speakers: ['b'], start: 0, end: 10 },
      { turn: 2, speakers: ['c'], start: 12, end: 22 },
    ],
  };
  const comPid = (s: number, pid?: string): Signal => ({ kind: 'speaking', state: 'start', name: 'Teste B', observedAt: em(s), ...(pid ? { pid } : {}) });

  it('com o identificador do bloco os homônimos se separam', () => {
    const g = grupo(scoreScenario([comPid(0.5, 'p1'), comPid(12.5, 'p2')], duas), 'todos', 'speaking');
    expect(g.correct).toBe(2);
    expect(g.ambiguous).toBe(0);
  });

  it('sem ele o sinal é ambíguo e conta como erro', () => {
    const g = grupo(scoreScenario([comPid(0.5), comPid(12.5, 'p2')], duas), 'todos', 'speaking');
    expect(g.ambiguous).toBe(1);
    expect(g.correct).toBe(1);
    expect(g.precision).toBe(0.5);
  });
});

describe('lista de participantes', () => {
  it('conta quem da referência apareceu e os nomes sem pessoa', () => {
    const lista: Signal = { kind: 'participants', observedAt: em(2), names: ['Você', 'Teste B', 'Alguém'] };
    const lista2: Signal = { kind: 'participants', observedAt: em(30), names: ['Você', 'Teste B', 'Teste C'] };
    const p = scoreScenario([lista, lista2], referencia).participants;
    expect(p).toMatchObject({ lists: 2, expected: 3, found: 3, unmappedNames: 1 });
    expect(p.firstListDelayMs).toBe(2000);
  });
});

describe('deslocamento do relógio da referência', () => {
  it('offsetMs corrige a gravação de áudio que começou depois do relógio assumido', () => {
    const atrasados = sinais.map((s) => ({ ...s, observedAt: s.observedAt + 1500 }));
    const sem = grupo(scoreScenario(atrasados, referencia, { correction: 0 }), 'todos', 'speaking');
    const com = grupo(scoreScenario(atrasados, referencia, { correction: 0, offsetMs: 1500 }), 'todos', 'speaking');
    expect(sem.delayMedianMs).toBeCloseTo(2300, 5);
    expect(com.delayMedianMs).toBeCloseTo(800, 5);
  });
});

describe('soma de cenários', () => {
  it('soma contagens e recalcula mediana e p90 sobre as amostras juntas', () => {
    const a = scoreScenario(sinais, referencia);
    const b = scoreScenario(sinais.map((s) => ({ ...s, observedAt: s.observedAt + 400 })), referencia);
    const juntos = mergeScenarios([a, b]);
    const g = grupo(juntos, 'todos', 'speaking');
    expect(g.turnsTotal).toBe(12);
    expect(g.signals).toBe(18);
    expect(g.delayN).toBe(12);
    // 800 ×4, 900, 1100 no primeiro; 1200 ×4, 1300, 1500 no segundo. Com as 12 juntas, o meio é (1100 + 1200) / 2.
    expect(g.delayMedianMs).toBeCloseTo(1150, 5);
    expect(juntos.warnings.join(' ')).toContain('12 turnos no total');
  });
});

describe('leitura de sinais.jsonl', () => {
  it('aceita só mensagens signal e conta as linhas quebradas', () => {
    const linhas = [
      JSON.stringify({ receivedAt: 5, message: { type: 'hello' } }),
      JSON.stringify({ receivedAt: 6, message: { type: 'diag', event: 'bg.start' } }),
      JSON.stringify({ receivedAt: 7, message: { type: 'signal', kind: 'speaking', state: 'start', name: 'Teste B', observedAt: 1000, x: { src: 'tile', pid: 'p1', vis: 'visible' } } }),
      JSON.stringify({ receivedAt: 8, message: { type: 'signal', kind: 'participants', names: ['A', 'B', 3], observedAt: 2000 } }),
      '{ quebrado',
      JSON.stringify({ receivedAt: 9, message: { type: 'signal', kind: 'nada', observedAt: 1 } }),
      '',
    ].join('\n');
    const { signals, skippedLines } = parseSignals(linhas);
    expect(skippedLines).toBe(2);
    expect(signals).toEqual([
      { kind: 'speaking', observedAt: 1000, receivedAt: 7, name: 'Teste B', state: 'start', src: 'tile', pid: 'p1' },
      { kind: 'participants', observedAt: 2000, receivedAt: 8, names: ['A', 'B'] },
    ]);
  });
});

describe('texto do relatório', () => {
  it('traz o número de turnos e sinais em cada linha, em português', () => {
    const texto = renderMarkdown(scoreScenario(sinais, referencia));
    expect(texto).toContain('### Pontuação · T');
    expect(texto).toContain('Só vozes remotas (sem você)');
    expect(texto).toContain('| speaking | 9 (7 certos; 1 sem pessoa) | 77,8% | 83,3% (5/6) | 100,0% (5/5) |');
    expect(texto).toContain('0,80 s');
    expect(texto).toContain('6 turnos neste cenário');
  });
});
