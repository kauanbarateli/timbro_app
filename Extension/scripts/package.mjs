// Empacota a extensão num XPI sem assinatura, em build/extension/ (fora do git).
//   node scripts/package.mjs [--out=<pasta>]        (pelo repositório: make ext-package)
//
// O XPI sem assinatura serve para conferir o conteúdo. O Firefox de versão normal recusa instalá-lo
// (só o Developer Edition e o Nightly aceitam, com `xpinstall.signatures.required` desligado); para
// o uso do dia a dia, assine com `make ext-sign`.
import { join } from "node:path";
import { buildDist, ensureDir, outDirFromArgs, readManifest, root, webExt } from "./lib/release.mjs";

const outDir = outDirFromArgs(process.argv.slice(2));
const manifest = await readManifest();
const filename = `timbro-${manifest.version}-sem-assinatura.xpi`;

const built = await buildDist();
if (built.code !== 0) process.exit(built.code);

await ensureDir(outDir);
const packed = await webExt([
  "build",
  "--source-dir",
  join(root, "dist"),
  "--artifacts-dir",
  outDir,
  "--filename",
  filename,
  "--overwrite-dest",
]);
if (packed.code !== 0) process.exit(packed.code);

console.info(`XPI sem assinatura: ${join(outDir, filename)}`);
