// Cenários das regras da seção 8.3. Os valores esperados vêm da especificação e estão escritos à mão nos
// arquivos de cenário. O modelo de referência (reference-link.mjs) só prova que os cenários são coerentes
// entre si: o app em Swift (ticket 11) roda os mesmos cenários contra a implementação real.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import Ajv2020 from 'ajv/dist/2020.js';
import { LinkModel } from './reference-link.mjs';

const raiz = join(dirname(fileURLToPath(import.meta.url)), '..');
const pasta = join(raiz, 'fixtures', 'scenarios');
const manifesto = JSON.parse(readFileSync(join(pasta, 'manifest.json'), 'utf8'));
const esquema = JSON.parse(readFileSync(join(raiz, 'timbro-bridge.v1.schema.json'), 'utf8'));
const ajv = new Ajv2020({ strict: true });
ajv.addSchema(esquema);
const doApp = ajv.getSchema(`${esquema.$id}#/$defs/fromApp`);
const daExtensao = ajv.getSchema(`${esquema.$id}#/$defs/fromExtension`);

const proximo = (valor) => JSON.parse(JSON.stringify(valor));
const ler = (entrada) => JSON.parse(readFileSync(join(pasta, entrada.file), 'utf8'));

// timelineAt é um número decimal em segundos: compara com tolerância de 1 µs.
function igualComTolerancia(real, esperado, contexto) {
  assert.equal(real.length, esperado.length, `${contexto}: quantidade de sinais aceitos`);
  real.forEach((r, i) => {
    const { timelineAt: rt, ...restoReal } = r;
    const { timelineAt: et, ...restoEsperado } = esperado[i];
    assert.deepEqual(restoReal, restoEsperado, `${contexto}: sinal aceito ${i}`);
    assert.ok(Math.abs(rt - et) < 1e-6, `${contexto}: timelineAt ${rt} != ${et}`);
  });
}

for (const entrada of manifesto.scenarios) {
  test(`cenário · ${entrada.id}`, () => {
    const cenario = ler(entrada);
    const modelo = new LinkModel(proximo(cenario.app));
    cenario.steps.forEach((passo, indice) => {
      const contexto = `passo ${indice + 1}`;
      const resultado = passo.event
        ? modelo.event(passo.event, passo.at)
        : modelo.handle(proximo(passo.send), passo.at);
      assert.deepEqual(resultado.replies, passo.replies, `${contexto}: respostas`);
      igualComTolerancia(resultado.accepted, passo.accepted, contexto);
      assert.equal(resultado.dropped, passo.dropped, `${contexto}: motivo do descarte`);
    });
  });

  test(`cenário · ${entrada.id} · respostas esperadas seguem o esquema`, () => {
    const cenario = ler(entrada);
    for (const passo of cenario.steps) {
      for (const resposta of passo.replies) {
        assert.ok(doApp(resposta), `${JSON.stringify(resposta)} ${JSON.stringify(doApp.errors)}`);
      }
      // Mensagens que o app deveria aceitar são mensagens conformes, salvo as que testam a normalização da regra 6.
      if (passo.send && passo.accepted.length > 0 && cenario.rule !== '8.3-6') {
        assert.ok(daExtensao(passo.send), `${JSON.stringify(passo.send)} ${JSON.stringify(daExtensao.errors)}`);
      }
    }
  });
}

test('cada regra da seção 8.3 tem cenário baseado na especificação', () => {
  for (let n = 1; n <= 7; n++) {
    const regra = `8.3-${n}`;
    assert.ok(
      manifesto.scenarios.some((c) => c.rule === regra && c.basis === 'spec'),
      `nenhum cenário da especificação para a regra ${regra}`,
    );
  }
});

test('comportamentos que a especificação não define estão marcados como proposta', () => {
  const propostas = manifesto.scenarios.filter((c) => c.basis === 'proposta').map((c) => c.id);
  assert.ok(propostas.length >= 3, `propostas: ${propostas}`);
  for (const entrada of manifesto.scenarios) assert.ok(['spec', 'proposta'].includes(entrada.basis));
});
