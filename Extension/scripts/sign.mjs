// Assina a extensão como não listada na AMO (addons.mozilla.org) e guarda o XPI em build/extension/.
//   AMO_JWT_ISSUER=... AMO_JWT_SECRET=... node scripts/sign.mjs [--out=<pasta>]   (make ext-sign)
//
// As chaves vêm só das variáveis de ambiente AMO_JWT_ISSUER e AMO_JWT_SECRET, que você cria em
// https://addons.mozilla.org/developers/addon/api/key/ e guarda fora do repositório. Elas vão ao
// web-ext por variáveis de ambiente dele (WEB_EXT_API_KEY e WEB_EXT_API_SECRET), nunca como
// argumento: um argumento aparece na lista de processos. Tudo o que o web-ext escreve passa por um
// filtro que troca as chaves por `***` antes de chegar ao terminal.
//
// Sem as chaves, o script para antes de compilar ou de falar com a AMO.
//
// TIMBRO_AMO_BASE_URL troca o endereço da API da AMO. É só para o teste do próprio script, que
// aponta para um servidor local e nunca chega à AMO de verdade.
import { rename } from "node:fs/promises";
import { join } from "node:path";
import {
  KEY_VARIABLES,
  buildDist,
  ensureDir,
  listXpi,
  missingKeys,
  outDirFromArgs,
  readManifest,
  redact,
  root,
  webExt,
} from "./lib/release.mjs";

const missing = missingKeys(process.env);
if (missing.length > 0) {
  console.error(`Faltam as chaves da AMO: ${missing.join(", ")}.`);
  console.error(`O script lê ${KEY_VARIABLES.join(" e ")} do ambiente e de nenhum arquivo.`);
  console.error("Crie as chaves em https://addons.mozilla.org/developers/addon/api/key/ e rode, por exemplo:");
  console.error("  export AMO_JWT_ISSUER='user:...'     # \"Chave JWT\" da página da AMO");
  console.error("  export AMO_JWT_SECRET='...'          # \"Segredo JWT\" da página da AMO");
  console.error("  make ext-sign");
  process.exit(1);
}

const issuer = process.env.AMO_JWT_ISSUER ?? "";
const secret = process.env.AMO_JWT_SECRET ?? "";
const outDir = outDirFromArgs(process.argv.slice(2));
const manifest = await readManifest();

const built = await buildDist();
if (built.code !== 0) process.exit(built.code);

await ensureDir(outDir);
const before = new Set((await listXpi(outDir)).map((file) => file.path));

// O processo filho recebe as chaves no ambiente dele e não herda as variáveis da AMO.
const env = { ...process.env, WEB_EXT_API_KEY: issuer, WEB_EXT_API_SECRET: secret };
for (const name of KEY_VARIABLES) delete env[name];

const args = [
  "sign",
  "--source-dir",
  join(root, "dist"),
  "--artifacts-dir",
  outDir,
  "--channel",
  "unlisted",
  "--no-input",
];
if (process.env.TIMBRO_AMO_BASE_URL) args.push("--amo-base-url", process.env.TIMBRO_AMO_BASE_URL);

console.info(`Assinando Timbro ${manifest.version} (não listada) na AMO. Pode levar alguns minutos…`);
const signed = await webExt(args, { env, secrets: [issuer, secret] });

if (signed.code !== 0) {
  console.error(redact("\nA assinatura falhou.", [issuer, secret]));
  if (/already exists|duplicate/i.test(signed.output)) {
    console.error(
      `A AMO já tem a versão ${manifest.version}. Aumente "version" em Extension/manifests/firefox.json e rode de novo.`,
    );
  }
  process.exit(signed.code);
}

const created = (await listXpi(outDir)).filter((file) => !before.has(file.path));
if (created.length === 1 && created[0]) {
  const destination = join(outDir, `timbro-${manifest.version}-assinada.xpi`);
  await rename(created[0].path, destination);
  console.info(`XPI assinado: ${destination}`);
} else if (created.length > 0) {
  for (const file of created) console.info(`XPI assinado: ${file.path}`);
} else {
  console.error("O web-ext terminou sem erro, mas não deixou nenhum .xpi em " + outDir);
  process.exit(1);
}
