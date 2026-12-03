// Empacota a extensão: um código comum e um manifesto por navegador.
//   node scripts/build.mjs                     as duas saídas: dist/ (Firefox) e dist-chrome/ (Chrome e Chromium)
//   node scripts/build.mjs --browser=firefox   só uma delas
//   node scripts/build.mjs --out-root=<pasta>  as saídas dentro de outra pasta (os testes usam uma temporária)
import { build } from "esbuild";
import { cp, mkdir, readdir, readFile, rm, writeFile } from "node:fs/promises";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { targets } from "./lib/targets.mjs";

const root = join(dirname(fileURLToPath(import.meta.url)), "..");
const argument = (name) => process.argv.find((arg) => arg.startsWith(`--${name}=`))?.slice(name.length + 3);
const wanted = argument("browser") ? [argument("browser")] : Object.keys(targets);
const outRoot = argument("out-root") ? resolve(argument("out-root")) : root;

for (const name of wanted) {
  const target = targets[name];
  if (!target) {
    console.error(`Não conheço o navegador "${name}". Use ${Object.keys(targets).join(" ou ")}.`);
    process.exit(1);
  }
  await buildOne(name, target);
}

async function buildOne(name, target) {
  const outDir = join(outRoot, target.outDir);
  const manifest = JSON.parse(await readFile(join(root, "manifests", `${name}.json`), "utf8"));

  await rm(outDir, { recursive: true, force: true });
  await mkdir(join(outDir, "icons"), { recursive: true });

  await build({
    entryPoints: {
      background: join(root, "src", "background.ts"),
      content: join(root, "src", "content.ts"),
      popup: join(root, "src", "popup.ts"),
    },
    outdir: outDir,
    bundle: true,
    format: "iife",
    target: target.esbuild,
    sourcemap: false,
    logLevel: "warning",
  });

  await cp(join(root, "popup.html"), join(outDir, "popup.html"));
  await cp(join(root, "popup.css"), join(outDir, "popup.css"));
  for (const file of await readdir(join(root, target.icons))) {
    if (file.endsWith(target.iconType)) await cp(join(root, target.icons, file), join(outDir, "icons", file));
  }

  await writeFile(join(outDir, "manifest.json"), `${JSON.stringify(manifest, null, 2)}\n`);
  console.info(`Extensão (${name}) empacotada em ${outDir}`);
}
