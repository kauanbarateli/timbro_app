// Empacota a extensão em build/extension/ (fora do git): o XPI sem assinatura, do Firefox, e o zip
// do Chrome e do Chromium.
//   node scripts/package.mjs [--out=<pasta>]        (pelo repositório: make ext-package)
//
// O XPI sem assinatura serve para conferir o conteúdo. O Firefox de versão normal recusa instalá-lo
// (só o Developer Edition e o Nightly aceitam, com `xpinstall.signatures.required` desligado); para
// o uso do dia a dia, assine com `make ext-sign`.
// O zip do Chrome não é assinado por ninguém: quem o recebe descompacta e carrega a pasta em
// chrome://extensions (Carregar sem compactação). A `key` do manifesto fixa o ID.
import { join } from "node:path";
import { buildDist, ensureDir, outDirFromArgs, readManifest, root, webExt } from "./lib/release.mjs";
import { targets } from "./lib/targets.mjs";

const outDir = outDirFromArgs(process.argv.slice(2));

await pack("firefox", (version) => `timbro-${version}-sem-assinatura.xpi`, "XPI sem assinatura");
await pack("chrome", (version) => `timbro-${version}-chrome.zip`, "Zip do Chrome e do Chromium");

async function pack(browser, filenameFor, label) {
  const filename = filenameFor((await readManifest(browser)).version);

  const built = await buildDist(browser);
  if (built.code !== 0) process.exit(built.code);

  await ensureDir(outDir);
  const packed = await webExt([
    "build",
    "--source-dir",
    join(root, targets[browser].outDir),
    "--artifacts-dir",
    outDir,
    "--filename",
    filename,
    "--overwrite-dest",
  ]);
  if (packed.code !== 0) process.exit(packed.code);

  console.info(`${label}: ${join(outDir, filename)}`);
}
