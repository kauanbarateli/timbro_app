// Valida mensagens contra o esquema v1 de Protocol/, a fonte única do contrato, e lê as fixtures compartilhadas.
import Ajv2020 from "ajv/dist/2020.js";
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

export const protocolDir = join(dirname(fileURLToPath(import.meta.url)), "..", "..", "Protocol");

const schema = JSON.parse(readFileSync(join(protocolDir, "timbro-bridge.v1.schema.json"), "utf8"));
const ajv = new Ajv2020({ strict: true });
ajv.addSchema(schema);

const fromExtension = ajv.getSchema(`${schema.$id}#/$defs/fromExtension`)!;
const fromApp = ajv.getSchema(`${schema.$id}#/$defs/fromApp`)!;

export function validateFromExtension(message: unknown): { ok: boolean; errors: string } {
  const ok = fromExtension(message) as boolean;
  return { ok, errors: JSON.stringify(fromExtension.errors) };
}

export function validateFromApp(message: unknown): { ok: boolean; errors: string } {
  const ok = fromApp(message) as boolean;
  return { ok, errors: JSON.stringify(fromApp.errors) };
}

export interface MessageFixture {
  id: string;
  file: string;
  direction: "extension_to_app" | "app_to_extension";
  expect: "valid" | "invalid";
  rule?: string;
  note?: string;
  parse?: boolean;
}

export const messageFixtures: MessageFixture[] = JSON.parse(
  readFileSync(join(protocolDir, "fixtures", "messages", "manifest.json"), "utf8"),
).fixtures;

/** Texto cru do arquivo da fixture (algumas nem são JSON). */
export const fixtureText = (fixture: MessageFixture) =>
  readFileSync(join(protocolDir, "fixtures", "messages", fixture.file), "utf8");

export const fixtureJSON = (id: string): Record<string, unknown> => {
  const fixture = messageFixtures.find((f) => f.id === id);
  if (!fixture) throw new Error(`fixture desconhecida: ${id}`);
  return JSON.parse(fixtureText(fixture)) as Record<string, unknown>;
};
