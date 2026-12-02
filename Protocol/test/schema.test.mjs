// Conformidade das fixtures de mensagem com o esquema v1.
// O teste é a única coisa que lê as duas pontas: o esquema e as fixtures. Os testes Swift (ticket 11)
// e TypeScript (ticket 12) leem as mesmas fixtures por fixtures/messages/manifest.json.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync, readdirSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import Ajv2020 from 'ajv/dist/2020.js';

const raiz = join(dirname(fileURLToPath(import.meta.url)), '..');
const esquema = JSON.parse(readFileSync(join(raiz, 'timbro-bridge.v1.schema.json'), 'utf8'));
const pastaMensagens = join(raiz, 'fixtures', 'messages');
const manifesto = JSON.parse(readFileSync(join(pastaMensagens, 'manifest.json'), 'utf8'));

const ajv = new Ajv2020({ strict: true, allErrors: false });
ajv.addSchema(esquema);
const validador = {
  extension_to_app: ajv.getSchema(`${esquema.$id}#/$defs/fromExtension`),
  app_to_extension: ajv.getSchema(`${esquema.$id}#/$defs/fromApp`),
};
const outraDirecao = { extension_to_app: 'app_to_extension', app_to_extension: 'extension_to_app' };

const lerBruto = (entrada) => readFileSync(join(pastaMensagens, entrada.file), 'utf8');

test('o manifesto aponta para arquivos que existem e não deixa arquivo órfão', () => {
  const listados = new Set(manifesto.fixtures.map((f) => f.file));
  const emDisco = ['valid', 'invalid'].flatMap((pasta) =>
    readdirSync(join(pastaMensagens, pasta)).map((nome) => `${pasta}/${nome}`),
  );
  assert.deepEqual([...listados].sort(), emDisco.sort());
  const ids = manifesto.fixtures.map((f) => f.id);
  assert.equal(new Set(ids).size, ids.length, 'ids repetidos no manifesto');
});

for (const entrada of manifesto.fixtures.filter((f) => f.expect === 'valid')) {
  test(`válida · ${entrada.id}`, () => {
    const mensagem = JSON.parse(lerBruto(entrada));
    const certo = validador[entrada.direction];
    assert.ok(certo(mensagem), JSON.stringify(certo.errors));
    // Uma mensagem de um sentido nunca vale no sentido oposto.
    assert.equal(validador[outraDirecao[entrada.direction]](mensagem), false);
  });
}

for (const entrada of manifesto.fixtures.filter((f) => f.expect === 'invalid')) {
  test(`inválida · ${entrada.id} (${entrada.rule})`, () => {
    assert.ok(entrada.note, 'toda fixture inválida explica por que é inválida');
    const bruto = lerBruto(entrada);
    if (entrada.parse === false) {
      assert.throws(() => JSON.parse(bruto), 'a fixture deveria ser JSON malformado');
      return;
    }
    const mensagem = JSON.parse(bruto);
    assert.equal(validador[entrada.direction](mensagem), false, 'a mensagem inválida passou no esquema');
  });
}

// Lista tirada da especificação, seção 8.2, e não do esquema: se alguém apagar um tipo do esquema, o teste acusa.
const tiposDaEspecificacao = [
  ['extension_to_app', { type: 'hello' }],
  ['extension_to_app', { type: 'link.request' }],
  ['extension_to_app', { type: 'signal', kind: 'speaking', state: 'start' }],
  ['extension_to_app', { type: 'signal', kind: 'speaking', state: 'end' }],
  ['extension_to_app', { type: 'signal', kind: 'caption' }],
  ['extension_to_app', { type: 'signal', kind: 'participants' }],
  ['extension_to_app', { type: 'link.close', reason: 'tab_closed' }],
  ['extension_to_app', { type: 'link.close', reason: 'navigated' }],
  ['extension_to_app', { type: 'link.close', reason: 'user' }],
  ['extension_to_app', { type: 'ping' }],
  ['app_to_extension', { type: 'status', app: 'idle' }],
  ['app_to_extension', { type: 'status', app: 'recording' }],
  ['app_to_extension', { type: 'status', app: 'paused' }],
  ['app_to_extension', { type: 'status', app: 'processing' }],
  ['app_to_extension', { type: 'link.ack', collect: true }],
  ['app_to_extension', { type: 'link.ack', collect: false }],
  ['app_to_extension', { type: 'link.ack', captionText: true }],
  ['app_to_extension', { type: 'link.ack', captionText: false }],
  ['app_to_extension', { type: 'link.reject', reason: 'no_session' }],
  ['app_to_extension', { type: 'link.reject', reason: 'version' }],
  ['app_to_extension', { type: 'collect', enabled: true }],
  ['app_to_extension', { type: 'collect', enabled: false }],
  ['app_to_extension', { type: 'link.revoked', reason: 'session_ended' }],
  ['app_to_extension', { type: 'link.revoked', reason: 'relinked_elsewhere' }],
  ['app_to_extension', { type: 'pong' }],
  ['app_to_extension', { type: 'bridge.error', code: 'app_closed' }],
];

test('as fixtures válidas cobrem todas as mensagens e todos os valores fechados da seção 8.2', () => {
  const validas = manifesto.fixtures
    .filter((f) => f.expect === 'valid')
    .map((f) => ({ direction: f.direction, message: JSON.parse(lerBruto(f)) }));
  const faltando = tiposDaEspecificacao.filter(
    ([direcao, padrao]) =>
      !validas.some(
        (v) =>
          v.direction === direcao &&
          Object.entries(padrao).every(([chave, valor]) => v.message[chave] === valor),
      ),
  );
  assert.deepEqual(faltando, [], 'sem fixture válida para estes casos');
});

test('o texto da legenda é opcional: há fixture válida com e sem text', () => {
  const legendas = manifesto.fixtures
    .filter((f) => f.expect === 'valid')
    .map((f) => JSON.parse(lerBruto(f)))
    .filter((m) => m.type === 'signal' && m.kind === 'caption');
  assert.ok(legendas.some((m) => 'text' in m));
  assert.ok(legendas.some((m) => !('text' in m)));
});

test('há fixture inválida para cada regra de remetente que o esquema impõe', () => {
  const regras = new Set(manifesto.fixtures.filter((f) => f.expect === 'invalid').map((f) => f.rule));
  for (const esperada of [
    'versao',
    'tipo',
    'campo-obrigatorio',
    'tipo-de-dado',
    'valor-fechado',
    'campo-extra',
    'limite-nome',
    'limite-texto',
    'limite-lista',
    'json-malformado',
  ]) {
    assert.ok(regras.has(esperada), `nenhuma fixture inválida para a regra ${esperada}`);
  }
});
