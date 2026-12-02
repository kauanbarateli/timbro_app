// Linha de comando da pontuação da Prova B. Roda direto no Node (sem compilar): `node score/cli.ts <comando>`.
//
//   pontuar  Lê sinais.jsonl + referência e imprime a tabela do RESULTADOS-B.md.
//   derivar  Monta um rascunho da referência a partir do niveis.csv e do linha-do-tempo.json da Prova A.

import { readFileSync, writeFileSync } from 'node:fs';
import { parseArgs } from 'node:util';
import { deriveReference, parseLevels } from './derive.ts';
import { DEFAULTS, mergeScenarios, parseSignals, renderMarkdown, scoreScenario, summarize, type Options, type PeopleSpec, type Reference } from './score.ts';

const AJUDA = `Uso:
  node score/cli.ts pontuar --sinais <sinais.jsonl> --referencia <referencia.json> [--sinais … --referencia …]
      [--tol 0.5] [--min-turno 2] [--cauda 2.5] [--atraso auto|<s>] [--offset <s>] [--json]
  node score/cli.ts derivar --niveis <niveis.csv> --linha-do-tempo <linha-do-tempo.json> --ordem "voce,teste-b,teste-c+teste-b,…"
      [--rodadas 1] [--eu voce] [--meu-nome "<nome de exibição>"] [--cenario B3] [--limiar -45] [--saida referencia.json]

Os tempos de --tol, --min-turno, --cauda, --atraso e --offset são em segundos.
Sem --saida, o rascunho vai para a saída padrão. Pares --sinais/--referencia repetidos são somados (B3 + B4 para chegar a 30 turnos).`;

function falhar(mensagem: string): never {
  console.error(`erro: ${mensagem}\n\n${AJUDA}`);
  process.exit(1);
}

const segundos = (texto: string | undefined, nome: string) => {
  if (texto === undefined) return undefined;
  const valor = Number(texto.replace(',', '.'));
  if (!Number.isFinite(valor)) falhar(`${nome} precisa ser um número, recebi "${texto}"`);
  return valor;
};

/** "teste-b" é a pessoa de nome "Teste B" do roteiro. Outras chaves valem como o próprio nome. */
const nomeDaChave = (chave: string) => chave.replace(/^teste-(\w)$/u, (_inteiro, letra: string) => `Teste ${letra.toUpperCase()}`);

function lerReferencia(caminho: string): Reference {
  const bruto = JSON.parse(readFileSync(caminho, 'utf8')) as Partial<Reference>;
  if (typeof bruto.startedAtMs !== 'number' || !bruto.people || !Array.isArray(bruto.turns)) {
    falhar(`${caminho} não parece uma referência (precisa de startedAtMs, people e turns)`);
  }
  return bruto as Reference;
}

function pontuar(argv: string[]) {
  const { values } = parseArgs({
    args: argv,
    options: {
      sinais: { type: 'string', multiple: true },
      referencia: { type: 'string', multiple: true },
      tol: { type: 'string' },
      'min-turno': { type: 'string' },
      cauda: { type: 'string' },
      atraso: { type: 'string' },
      offset: { type: 'string' },
      json: { type: 'boolean', default: false },
    },
  });
  const sinais = values.sinais ?? [];
  const referencias = values.referencia ?? [];
  if (sinais.length === 0 || sinais.length !== referencias.length) falhar('passe um --referencia para cada --sinais');

  const opcoes: Partial<Options> = {};
  const tol = segundos(values.tol, '--tol');
  const minTurno = segundos(values['min-turno'], '--min-turno');
  const cauda = segundos(values.cauda, '--cauda');
  const offset = segundos(values.offset, '--offset');
  if (tol !== undefined) opcoes.tolMs = tol * 1000;
  if (minTurno !== undefined) opcoes.minTurnMs = minTurno * 1000;
  if (cauda !== undefined) opcoes.captionTailMs = cauda * 1000;
  if (offset !== undefined) opcoes.offsetMs = offset * 1000;
  if (values.atraso !== undefined) opcoes.correction = values.atraso === 'auto' ? 'auto' : (segundos(values.atraso, '--atraso') ?? 0) * 1000;

  const cenarios = sinais.map((arquivo, i) => {
    const lidos = parseSignals(readFileSync(arquivo, 'utf8'));
    if (lidos.skippedLines > 0) console.error(`aviso: ${lidos.skippedLines} linhas de ${arquivo} foram ignoradas (JSON quebrado ou sinal sem campos).`);
    return scoreScenario(lidos.signals, lerReferencia(referencias[i]!), opcoes);
  });
  const somado = cenarios.length > 1 ? mergeScenarios(cenarios) : null;

  if (values.json) {
    const comResumo = (c: (typeof cenarios)[number]) => ({ ...c, summary: c.scopes.map((e) => ({ scope: e.scope, groups: e.groups.map(summarize) })) });
    console.log(JSON.stringify({ options: { ...DEFAULTS, ...opcoes }, scenarios: cenarios.map(comResumo), merged: somado ? comResumo(somado) : null }, null, 2));
    return;
  }
  for (const cenario of cenarios) console.log(renderMarkdown(cenario));
  if (somado) console.log(renderMarkdown({ ...somado, scenario: `soma de ${somado.scenario}` }));
}

function derivar(argv: string[]) {
  const { values } = parseArgs({
    args: argv,
    options: {
      niveis: { type: 'string' },
      'linha-do-tempo': { type: 'string' },
      ordem: { type: 'string' },
      rodadas: { type: 'string', default: '1' },
      eu: { type: 'string', default: 'voce' },
      'meu-nome': { type: 'string', multiple: true },
      cenario: { type: 'string', default: '?' },
      limiar: { type: 'string' },
      saida: { type: 'string' },
    },
  });
  if (!values.niveis || !values['linha-do-tempo'] || !values.ordem) falhar('derivar precisa de --niveis, --linha-do-tempo e --ordem');

  const rodada = values.ordem.split(',').map((turno) => turno.split('+').map((chave) => chave.trim()).filter(Boolean));
  const rodadas = Math.max(1, Math.trunc(Number(values.rodadas)));
  const ordem = Array.from({ length: rodadas }, () => rodada).flat();

  const linhaDoTempo = JSON.parse(readFileSync(values['linha-do-tempo'], 'utf8')) as { startedAt?: string };
  if (!linhaDoTempo.startedAt) falhar('linha-do-tempo.json sem startedAt');
  const inicio = Date.parse(linhaDoTempo.startedAt);
  if (Number.isNaN(inicio)) falhar(`startedAt ilegível: ${linhaDoTempo.startedAt}`);
  if (!/\.\d/u.test(linhaDoTempo.startedAt)) {
    console.error(`aviso: startedAt "${linhaDoTempo.startedAt}" não tem frações de segundo. O erro de alinhamento chega a 1 s (em média meio segundo), do mesmo tamanho do atraso que a prova mede. Ajuste com --offset no comando pontuar ou grave startedAt com milissegundos no ticket 02.`);
  }

  const chaves = [...new Set(ordem.flat())];
  const pessoas: PeopleSpec = {};
  for (const chave of chaves) {
    if (chave === values.eu) pessoas[chave] = { names: ['Você', ...(values['meu-nome'] ?? [])], self: true };
    else pessoas[chave] = [nomeDaChave(chave)];
  }

  const resultado = deriveReference({
    levels: parseLevels(readFileSync(values.niveis, 'utf8')),
    order: ordem,
    selfKey: values.eu,
    startedAtMs: inicio,
    scenario: values.cenario,
    people: pessoas,
    detect: values.limiar === undefined ? {} : { thresholdDb: segundos(values.limiar, '--limiar') ?? -45 },
  });

  const texto = `${JSON.stringify(resultado.problems.length === 0 ? resultado.reference : { ...resultado.reference, rascunho: { problemas: resultado.problems, falas: resultado.segments } }, null, 2)}\n`;
  if (values.saida) writeFileSync(values.saida, texto);
  else process.stdout.write(texto);

  for (const problema of resultado.problems) console.error(`problema: ${problema}`);
  if (resultado.problems.length > 0) {
    console.error(`Falas achadas — microfone: ${resultado.segments.microfone.map((s) => `${s.start.toFixed(1)}–${s.end.toFixed(1)}`).join(', ') || 'nenhuma'}`);
    console.error(`Falas achadas — remota: ${resultado.segments.remota.map((s) => `${s.start.toFixed(1)}–${s.end.toFixed(1)}`).join(', ') || 'nenhuma'}`);
    console.error('Escreva os turnos à mão a partir dessas falas (ouça a gravação), ou ajuste --limiar e grave de novo com respiros entre os turnos.');
    process.exit(2);
  }
  console.error(`${resultado.reference.turns.length} turnos derivados. Confira os tempos ouvindo a gravação antes de pontuar.`);
}

const [comando, ...resto] = process.argv.slice(2);
if (comando === 'pontuar') pontuar(resto);
else if (comando === 'derivar') derivar(resto);
else {
  console.log(AJUDA);
  process.exit(comando === undefined || comando === '--help' || comando === '-h' ? 0 : 1);
}
