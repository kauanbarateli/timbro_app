// Valida mensagens da extensão contra o esquema v1 de Protocol/, a fonte única do contrato.
import Ajv2020 from 'ajv/dist/2020.js';
import { readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

export const raizDoRepositorio = join(dirname(fileURLToPath(import.meta.url)), '..', '..', '..');
const esquema = JSON.parse(readFileSync(join(raizDoRepositorio, 'Protocol', 'timbro-bridge.v1.schema.json'), 'utf8'));
const ajv = new Ajv2020({ strict: true });
ajv.addSchema(esquema);

const validadores = {
  daExtensao: ajv.getSchema(`${esquema.$id}#/$defs/fromExtension`)!,
  doApp: ajv.getSchema(`${esquema.$id}#/$defs/fromApp`)!,
};

/** Os campos de prova ficam sob `x` e não fazem parte do contrato: saem antes de validar. */
export function semExtras<T extends object>(mensagem: T): Omit<T, 'x'> {
  const { x: _x, ...resto } = mensagem as T & { x?: unknown };
  return resto;
}

export function validaDaExtensao(mensagem: object): { ok: boolean; erros: string } {
  const ok = validadores.daExtensao(semExtras(mensagem)) as boolean;
  return { ok, erros: JSON.stringify(validadores.daExtensao.errors) };
}

export function validaDoApp(mensagem: object): { ok: boolean; erros: string } {
  const ok = validadores.doApp(mensagem) as boolean;
  return { ok, erros: JSON.stringify(validadores.doApp.errors) };
}
