// As fixtures de enquadramento são coerentes com um decodificador de referência.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { Decodificador, montarFluxo, pedacos } from './reference-framing.mjs';

const raiz = join(dirname(fileURLToPath(import.meta.url)), '..');
const framing = JSON.parse(readFileSync(join(raiz, 'fixtures', 'framing.json'), 'utf8'));
const mensagens = join(raiz, 'fixtures', 'messages');

for (const caso of framing.cases) {
  test(`enquadramento · ${caso.id}`, () => {
    const fluxo = montarFluxo(caso, mensagens);
    const decodificador = new Decodificador(framing.limiteDoCorpoEmBytes);
    const corpos = [];
    for (const pedaco of pedacos(fluxo, caso.chunking)) corpos.push(...decodificador.alimentar(pedaco));
    decodificador.fim();

    assert.equal(corpos.length, caso.expect.messages ?? 0);
    assert.equal(decodificador.erro, caso.expect.error ?? null);
    for (const corpo of corpos) assert.doesNotThrow(() => JSON.parse(corpo.toString('utf8')));
  });
}

test('o limite de 64 KB é o do contrato: 65536 bytes', () => {
  assert.equal(framing.limiteDoCorpoEmBytes, 64 * 1024);
});
