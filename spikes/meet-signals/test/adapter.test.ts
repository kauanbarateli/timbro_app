// @vitest-environment jsdom
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { captionBlocks, census, cleanName, currentParticipants, findTiles, observe } from '../extension/src/adapter';
import type { SignalDraft } from '../extension/src/contract';
import { grade, legendas, medir, microtarefas, montar, pessoas, tile } from './fake-meet';

const sinais: SignalDraft[] = [];
const legendasEmitidas = () => sinais.filter((s): s is Extract<SignalDraft, { kind: 'caption' }> => s.kind === 'caption');
let parar: (() => void) | null = null;

beforeEach(() => {
  vi.useFakeTimers();
  vi.setSystemTime(1_764_612_000_000);
  sinais.length = 0;
});
afterEach(() => {
  parar?.();
  parar = null;
  vi.useRealTimers();
  document.body.innerHTML = '';
});

const comecar = (captionText = true, now?: () => number) => {
  parar = observe(document, (s) => sinais.push(s), { captionText, ...(now ? { now } : {}) });
};

describe('blocos de participante', () => {
  it('lê nome e identificador, marca o próprio bloco e ignora itens da lista de pessoas', () => {
    montar(document, grade(tile('1', 'Bernardo'), tile('2', 'Teste C (Você)')) + pessoas('Bernardo', 'Teste C'));
    const tiles = findTiles(document);
    expect(tiles.map((t) => t.name)).toEqual(['Bernardo', 'Teste C']);
    expect(tiles.map((t) => t.self)).toEqual([false, true]);
    expect(new Set(tiles.map((t) => t.pid)).size).toBe(2);
    expect(tiles[0]?.pid).toMatch(/^[0-9a-f]{8}$/u);
  });

  it('usa data-self-name quando existe e trata "Você" como o próprio bloco', () => {
    montar(document, grade(`<div data-participant-id="x"><div data-self-name="Você"></div><span>Ruído</span></div>`));
    const [bloco] = findTiles(document);
    expect(bloco).toMatchObject({ name: 'Você', self: true, nameSrc: 'data-self-name' });
  });

  it('tira anotações do Meet do nome', () => {
    expect(cleanName('Ana Souza (apresentando)')).toEqual({ name: 'Ana Souza', self: false });
    expect(cleanName('Ana Souza (Você)')).toEqual({ name: 'Ana Souza', self: true });
    expect(cleanName('   ')).toEqual({ name: null, self: false });
  });

  it('o censo conta blocos, fontes de nome e layout', () => {
    montar(document, grade(tile('1', 'Bernardo'), tile('2', 'Teste C')) + legendas({ nome: 'Bernardo', texto: 'oi' }) + pessoas('Bernardo'));
    const censo = census(document);
    expect(censo).toMatchObject({ tiles: 2, tilesWithName: 2, layoutHint: 'grade', captionRegion: { blocks: 1 }, peopleList: { items: 1 } });
    expect(censo.tileNameSources['leaf-last']).toBe(2);
  });
});

describe('legendas', () => {
  it('acha o bloco pelo avatar e emite quando o texto para de mudar por 700 ms', async () => {
    montar(document, grade(tile('1', 'Bernardo')) + legendas({ nome: 'Bernardo', texto: 'Envio a primeira' }));
    expect(captionBlocks(document.querySelector('[role="region"]')!)).toHaveLength(1);
    comecar();

    await vi.advanceTimersByTimeAsync(699);
    expect(legendasEmitidas()).toHaveLength(0);
    await vi.advanceTimersByTimeAsync(1);
    expect(legendasEmitidas()).toHaveLength(1);
    expect(legendasEmitidas()[0]).toMatchObject({ name: 'Bernardo', text: 'Envio a primeira', x: { src: 'caption:avatar', full: true } });
  });

  it('enquanto o texto cresce, só emite depois do silêncio, e envia só o acréscimo', async () => {
    montar(document, legendas({ nome: 'Bernardo', texto: 'Envio a primeira' }));
    comecar();
    await vi.advanceTimersByTimeAsync(700);
    const fala = document.querySelector('.fala')!;

    fala.textContent = 'Envio a primeira versão';
    await microtarefas();
    await vi.advanceTimersByTimeAsync(400);
    fala.textContent = 'Envio a primeira versão amanhã.';
    await microtarefas();
    await vi.advanceTimersByTimeAsync(600);
    expect(legendasEmitidas()).toHaveLength(1); // o segundo acréscimo reiniciou a contagem de 700 ms
    await vi.advanceTimersByTimeAsync(100);

    expect(legendasEmitidas()).toHaveLength(2);
    expect(legendasEmitidas()[1]).toMatchObject({ text: 'versão amanhã.', x: { full: false } });
  });

  it('sem permissão para o texto (captionText falso), emite só o nome', async () => {
    montar(document, legendas({ nome: 'Bernardo', texto: 'Segredo de reunião' }));
    comecar(false);
    await vi.advanceTimersByTimeAsync(700);
    expect(legendasEmitidas()).toHaveLength(1);
    expect(legendasEmitidas()[0]).toMatchObject({ name: 'Bernardo' });
    expect(JSON.stringify(sinais)).not.toContain('Segredo');
  });

  it('um bloco removido com texto pendente é emitido na hora', async () => {
    montar(document, legendas({ nome: 'Bernardo', texto: 'Última frase' }));
    comecar();
    await vi.advanceTimersByTimeAsync(300);
    document.querySelector('.bloco')!.remove();
    await microtarefas();
    await vi.advanceTimersByTimeAsync(130);
    expect(legendasEmitidas().map((s) => s.text)).toEqual(['Última frase']);
  });
});

describe('lista de participantes', () => {
  it('emite na mudança, no máximo uma vez a cada 5 s', async () => {
    montar(document, grade(tile('1', 'Bernardo')));
    comecar();
    expect(sinais).toEqual([expect.objectContaining({ kind: 'participants', names: ['Bernardo'] })]);

    document.querySelector('#grade')!.insertAdjacentHTML('beforeend', tile('2', 'Teste C'));
    await microtarefas();
    await vi.advanceTimersByTimeAsync(2000);
    expect(sinais).toHaveLength(1); // dentro dos 5 s
    await vi.advanceTimersByTimeAsync(3100);
    expect(sinais).toHaveLength(2);
    expect(sinais[1]).toMatchObject({ kind: 'participants', names: ['Bernardo', 'Teste C'] });
  });

  it('não repete quando nada mudou e prefere o painel de pessoas aos blocos', async () => {
    montar(document, grade(tile('1', 'Bernardo')) + pessoas('Bernardo', 'Teste C', 'Teste C'));
    comecar();
    await vi.advanceTimersByTimeAsync(20_000);
    expect(sinais).toHaveLength(1);
    expect(sinais[0]).toMatchObject({ names: ['Bernardo', 'Teste C', 'Teste C'] }); // homônimos ficam repetidos
    expect(currentParticipants(document, findTiles(document))).toHaveLength(3);
  });
});

describe('orador em destaque', () => {
  it('o maior bloco, quando destoa dos demais, vira speaking start e end ao trocar', async () => {
    montar(document, grade(tile('1', 'Bernardo'), tile('2', 'Teste C')));
    const [a, b] = [...document.querySelectorAll('.tile')];
    medir(a!, 800, 600);
    medir(b!, 200, 150);
    comecar();
    expect(sinais.filter((s) => s.kind === 'speaking')).toEqual([expect.objectContaining({ name: 'Bernardo', state: 'start', x: expect.objectContaining({ src: 'featured' }) })]);

    medir(a!, 200, 150);
    medir(b!, 800, 600);
    await vi.advanceTimersByTimeAsync(500);
    const fala = sinais.filter((s) => s.kind === 'speaking').map((s) => s.kind === 'speaking' && `${s.name}:${s.state}`);
    expect(fala).toEqual(['Bernardo:start', 'Bernardo:end', 'Teste C:start']);
  });

  it('na grade, com tamanhos parecidos, não há destaque', () => {
    montar(document, grade(tile('1', 'Bernardo'), tile('2', 'Teste C')));
    for (const el of document.querySelectorAll('.tile')) medir(el, 400, 300);
    comecar();
    expect(sinais.filter((s) => s.kind === 'speaking')).toHaveLength(0);
    expect(census(document).layoutHint).toBe('grade');
  });
});

describe('indicador de fala por troca de classe', () => {
  it('trata o estado menos frequente como "falando" e emite start e end com o caminho do elemento', async () => {
    montar(document, grade(tile('1', 'Bernardo'), tile('2', 'Teste C')));
    for (const el of document.querySelectorAll('.tile')) medir(el, 400, 300);
    let relogio = 0;
    comecar(true, () => relogio);
    const indicador = document.querySelector('.tile .ind')!;

    for (const [t, classe] of [[1000, 'ind loud'], [1500, 'ind quiet'], [3000, 'ind loud'], [3400, 'ind quiet']] as const) {
      relogio = t;
      indicador.className = classe;
      await microtarefas();
    }

    const fala = sinais.filter((s) => s.kind === 'speaking');
    expect(fala).toEqual([
      expect.objectContaining({ name: 'Bernardo', state: 'start', observedAt: 3000, x: expect.objectContaining({ src: 'flip:div:1' }) }),
      expect.objectContaining({ name: 'Bernardo', state: 'end', observedAt: 3400 }),
    ]);
  });

  it('com menos de três trocas ainda não sabe qual estado é o raro e não emite', async () => {
    montar(document, grade(tile('1', 'Bernardo')));
    for (const el of document.querySelectorAll('.tile')) medir(el, 400, 300);
    let relogio = 0;
    comecar(true, () => relogio);
    relogio = 1000;
    document.querySelector('.ind')!.className = 'ind loud';
    await microtarefas();
    relogio = 1500;
    document.querySelector('.ind')!.className = 'ind quiet';
    await microtarefas();
    expect(sinais.filter((s) => s.kind === 'speaking')).toHaveLength(0);
  });
});

describe('parada', () => {
  it('depois de parar, nada mais é emitido', async () => {
    montar(document, legendas({ nome: 'Bernardo', texto: 'Oi' }));
    comecar();
    parar?.();
    await vi.advanceTimersByTimeAsync(5000);
    expect(sinais.filter((s) => s.kind === 'caption')).toHaveLength(0);
  });
});
