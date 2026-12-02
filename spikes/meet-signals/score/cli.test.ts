import { spawnSync } from 'node:child_process';
import { mkdtempSync, readFileSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { describe, expect, it } from 'vitest';

const cli = join(dirname(fileURLToPath(import.meta.url)), 'cli.ts');
const rodar = (...args: string[]) => spawnSync(process.execPath, [cli, ...args], { encoding: 'utf8' });

const BASE = 1_796_000_000_000;
const pasta = mkdtempSync(join(tmpdir(), 'timbro-score-'));

const referencia = {
  scenario: 'T',
  startedAtMs: BASE,
  people: { voce: { names: ['Você'], self: true }, b: ['Teste B'] },
  turns: [
    { turn: 1, speakers: ['voce'], start: 0, end: 5 },
    { turn: 2, speakers: ['b'], start: 7, end: 12 },
  ],
};
const sinal = (nome: string, s: number, state: 'start' | 'end' = 'start') => JSON.stringify({ receivedAt: BASE + s * 1000 + 30, message: { type: 'signal', kind: 'speaking', state, name: nome, observedAt: BASE + s * 1000 } });

describe('pontuar', () => {
  it('lê os dois arquivos e imprime a tabela com a precisão', () => {
    writeFileSync(join(pasta, 'ref.json'), JSON.stringify(referencia));
    writeFileSync(join(pasta, 'sinais.jsonl'), [sinal('Você', 0.6), sinal('Você', 5.2, 'end'), sinal('Teste B', 7.6), sinal('Teste B', 12.1, 'end')].join('\n'));
    const r = rodar('pontuar', '--sinais', join(pasta, 'sinais.jsonl'), '--referencia', join(pasta, 'ref.json'));
    expect(r.status).toBe(0);
    expect(r.stdout).toContain('### Pontuação · T');
    expect(r.stdout).toContain('| speaking | 2 (2 certos) | 100,0% |');
  });

  it('com --json devolve os números para outra ferramenta', () => {
    const r = rodar('pontuar', '--sinais', join(pasta, 'sinais.jsonl'), '--referencia', join(pasta, 'ref.json'), '--json');
    const saida = JSON.parse(r.stdout) as { scenarios: { summary: { scope: string; groups: { label: string; precision: number }[] }[] }[] };
    expect(saida.scenarios[0]!.summary[0]!.groups[0]).toMatchObject({ label: 'speaking', precision: 1 });
  });

  it('recusa --sinais sem --referencia com uma mensagem útil', () => {
    const r = rodar('pontuar', '--sinais', join(pasta, 'sinais.jsonl'));
    expect(r.status).toBe(1);
    expect(r.stderr).toContain('um --referencia para cada --sinais');
  });
});

describe('derivar', () => {
  const csv = (mic: [number, number][], remota: [number, number][]) => {
    const linhas = ['t_s,microfone_rms,microfone_dbfs,remota_rms,remota_dbfs'];
    for (let i = 0; i < 200; i++) {
      const t = i / 10;
      const ativo = (trechos: [number, number][]) => trechos.some(([a, b]) => t >= a && t < b);
      linhas.push(`${t.toFixed(1)},0.1,${ativo(mic) ? '-20.0' : '-90.0'},0.1,${ativo(remota) ? '-20.0' : '-90.0'}`);
    }
    return linhas.join('\n');
  };

  it('gera a referência e avisa quando startedAt vem sem frações de segundo', () => {
    writeFileSync(join(pasta, 'niveis.csv'), csv([[1, 6]], [[8, 13]]));
    writeFileSync(join(pasta, 'linha-do-tempo.json'), JSON.stringify({ startedAt: '2026-12-01T23:40:00Z' }));
    const saida = join(pasta, 'derivada.json');
    const r = rodar('derivar', '--niveis', join(pasta, 'niveis.csv'), '--linha-do-tempo', join(pasta, 'linha-do-tempo.json'), '--ordem', 'voce,teste-b', '--cenario', 'B3', '--saida', saida);
    expect(r.status).toBe(0);
    expect(r.stderr).toContain('não tem frações de segundo');
    const derivada = JSON.parse(readFileSync(saida, 'utf8')) as { startedAtMs: number; turns: unknown[]; people: Record<string, unknown> };
    expect(derivada.startedAtMs).toBe(Date.parse('2026-12-01T23:40:00Z'));
    expect(derivada.turns).toEqual([
      { turn: 1, speakers: ['voce'], start: 1, end: 6 },
      { turn: 2, speakers: ['teste-b'], start: 8, end: 13 },
    ]);
    expect(derivada.people['teste-b']).toEqual(['Teste B']);
  });

  it('com contagens que não fecham sai com código 2 e lista as falas achadas', () => {
    const r = rodar('derivar', '--niveis', join(pasta, 'niveis.csv'), '--linha-do-tempo', join(pasta, 'linha-do-tempo.json'), '--ordem', 'voce,teste-b,teste-c');
    expect(r.status).toBe(2);
    expect(r.stderr).toContain('problema:');
    expect(r.stderr).toContain('Falas achadas — remota: 8.0–13.0');
  });
});
