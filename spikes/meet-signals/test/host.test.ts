// Integração do host nativo compilado (Swift) com o contrato v1: o que ele responde segue o esquema de Protocol/.
// Pula quando o binário não foi compilado (pnpm host:build).
import { spawn, spawnSync, type ChildProcessWithoutNullStreams } from 'node:child_process';
import { existsSync, mkdtempSync, readFileSync, readdirSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterEach, describe, expect, it } from 'vitest';
import { raizDoRepositorio, validaDoApp } from './schema';

const binario = join(import.meta.dirname, '..', 'host', '.build', 'release', 'timbro-spike-host');
const existe = existsSync(binario);
const pastas: string[] = [];
const processos: ChildProcessWithoutNullStreams[] = [];

afterEach(() => {
  for (const p of processos.splice(0)) p.kill();
});

const novaPasta = () => {
  const pasta = mkdtempSync(join(tmpdir(), 'timbro-host-'));
  pastas.push(pasta);
  return pasta;
};

const comando = (pasta: string, ...args: string[]) => spawnSync(binario, args, { env: { ...process.env, TIMBRO_SPIKE_DIR: pasta }, encoding: 'utf8' });

function quadro(objeto: object): Buffer {
  const corpo = Buffer.from(JSON.stringify(objeto));
  const cabecalho = Buffer.alloc(4);
  cabecalho.writeUInt32LE(corpo.length);
  return Buffer.concat([cabecalho, corpo]);
}

/** Cliente de Native Messaging: o que o Firefox faz com o host. */
function abrir(pasta: string, env: Record<string, string> = {}) {
  const filho = spawn(binario, ['/caminho/do/manifesto.json', 'timbro-spike@kauanbarateli'], { env: { ...process.env, TIMBRO_SPIKE_DIR: pasta, ...env } });
  processos.push(filho);
  const recebidas: Record<string, unknown>[] = [];
  let sobra = Buffer.alloc(0);
  filho.stdout.on('data', (pedaco: Buffer) => {
    sobra = Buffer.concat([sobra, pedaco]);
    while (sobra.length >= 4 && sobra.length >= 4 + sobra.readUInt32LE(0)) {
      const tamanho = sobra.readUInt32LE(0);
      recebidas.push(JSON.parse(sobra.subarray(4, 4 + tamanho).toString('utf8')));
      sobra = sobra.subarray(4 + tamanho);
    }
  });
  const saida = new Promise<number | null>((resolver) => filho.on('close', resolver));
  const esperar = async (condicao: () => boolean, ms = 3000) => {
    const limite = Date.now() + ms;
    while (!condicao() && Date.now() < limite) await new Promise((r) => setTimeout(r, 20));
    return condicao();
  };
  return { filho, recebidas, saida, esperar, enviar: (m: object) => filho.stdin.write(quadro(m)) };
}

const L = '6f1d2c3a-8b4e-4f5a-9c7d-0e1f2a3b4c5d';

describe.skipIf(!existe)('host nativo de prova (binário Swift)', () => {
  it('modo normal: hello → status, link.request → link.ack, ping → pong, todos conformes ao esquema', async () => {
    const pasta = novaPasta();
    const host = abrir(pasta);
    host.enviar({ v: 1, type: 'hello', browser: 'firefox', extensionVersion: '0.1.0' });
    host.enviar({ v: 1, type: 'link.request', linkId: L, tabId: 7, meetingCode: 'abc-defg-hij', observedAt: Date.now() });
    host.enviar({ v: 1, type: 'ping' });
    expect(await host.esperar(() => host.recebidas.length >= 3)).toBe(true);

    expect(host.recebidas.map((m) => m.type)).toEqual(['status', 'link.ack', 'pong']);
    for (const resposta of host.recebidas) expect(validaDoApp(resposta), JSON.stringify(resposta)).toMatchObject({ ok: true });
    expect(host.recebidas[1]).toMatchObject({ linkId: L, collect: true, captionText: true });
    expect(host.recebidas[1]?.sessionId).toBe(host.recebidas[0]?.sessionId);
  });

  it('registra cada mensagem com receivedAt em <cenário>/sinais.jsonl', async () => {
    const pasta = novaPasta();
    expect(comando(pasta, 'cenario', 'B1').status).toBe(0);
    const host = abrir(pasta);
    const antes = Date.now();
    host.enviar({ v: 1, type: 'hello', browser: 'firefox', extensionVersion: '0.1.0' });
    host.enviar({ v: 1, type: 'ping' });
    await host.esperar(() => host.recebidas.length >= 2);
    host.filho.stdin.end();
    expect(await host.saida).toBe(0);

    const linhas = readFileSync(join(pasta, 'B1', 'sinais.jsonl'), 'utf8').trim().split('\n').map((l) => JSON.parse(l));
    expect(linhas.map((l) => l.message.type)).toEqual(['hello', 'ping']);
    for (const linha of linhas) {
      expect(linha.receivedAt).toBeGreaterThanOrEqual(antes);
      expect(linha.receivedAt).toBeLessThanOrEqual(Date.now());
    }
    const eventos = readFileSync(join(pasta, 'B1', 'host.jsonl'), 'utf8').trim().split('\n').map((l) => JSON.parse(l).event);
    expect(eventos).toContain('start');
    expect(eventos).toContain('exit');
  });

  it('app fechado: avisa na partida com bridge.error app_closed e responde o mesmo a tudo', async () => {
    const pasta = novaPasta();
    expect(comando(pasta, 'modo', 'app_closed').status).toBe(0);
    const host = abrir(pasta);
    expect(await host.esperar(() => host.recebidas.length >= 1)).toBe(true);
    expect(host.recebidas[0]).toEqual({ v: 1, type: 'bridge.error', code: 'app_closed' });

    host.enviar({ v: 1, type: 'hello', browser: 'firefox', extensionVersion: '0.1.0' });
    host.enviar({ v: 1, type: 'link.request', linkId: L, tabId: 7, meetingCode: 'abc-defg-hij', observedAt: Date.now() });
    await host.esperar(() => host.recebidas.length >= 3);
    for (const resposta of host.recebidas) {
      expect(validaDoApp(resposta).ok).toBe(true);
      expect(resposta).toEqual({ v: 1, type: 'bridge.error', code: 'app_closed' });
    }
  });

  it('o comando push entrega uma mensagem à extensão sem reiniciar o host', async () => {
    const pasta = novaPasta();
    const host = abrir(pasta);
    host.enviar({ v: 1, type: 'hello', browser: 'firefox', extensionVersion: '0.1.0' });
    await host.esperar(() => host.recebidas.length >= 1);
    expect(comando(pasta, 'push', JSON.stringify({ v: 1, type: 'collect', linkId: L, enabled: false })).status).toBe(0);
    expect(await host.esperar(() => host.recebidas.some((m) => m.type === 'collect'))).toBe(true);
    expect(host.recebidas.at(-1)).toEqual({ v: 1, type: 'collect', linkId: L, enabled: false });
    expect(readdirSync(join(pasta, '.push')).filter((n) => n.endsWith('.json'))).toEqual([]);
  });

  it('quadro acima do limite derruba a conexão com código 1 e registra o motivo', async () => {
    const pasta = novaPasta();
    const host = abrir(pasta, { TIMBRO_SPIKE_MAX_FRAME: '65536' });
    const cabecalho = Buffer.alloc(4);
    cabecalho.writeUInt32LE(65537);
    host.filho.stdin.write(cabecalho);
    expect(await host.saida).toBe(1);
    const eventos = readFileSync(join(pasta, 'sem-cenario', 'host.jsonl'), 'utf8');
    expect(eventos).toContain('frameTooLarge');
  });

  it('as fixtures válidas da extensão nunca produzem resposta fora do contrato', async () => {
    const pasta = novaPasta();
    const manifesto = JSON.parse(readFileSync(join(raizDoRepositorio, 'Protocol', 'fixtures', 'messages', 'manifest.json'), 'utf8')) as { fixtures: { file: string; direction: string; expect: string }[] };
    const validas = manifesto.fixtures.filter((f) => f.expect === 'valid' && f.direction === 'extension_to_app');
    const host = abrir(pasta);
    for (const f of validas) host.enviar(JSON.parse(readFileSync(join(raizDoRepositorio, 'Protocol', 'fixtures', 'messages', f.file), 'utf8')));
    host.filho.stdin.end();
    expect(await host.saida).toBe(0);
    for (const resposta of host.recebidas) expect(validaDoApp(resposta), JSON.stringify(resposta)).toMatchObject({ ok: true });
    const linhas = readFileSync(join(pasta, 'sem-cenario', 'sinais.jsonl'), 'utf8').trim().split('\n');
    expect(linhas).toHaveLength(validas.length);
  });
});
