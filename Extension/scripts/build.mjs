// Empacota a extensão em dist/: um código comum e um manifesto por navegador.
//   node scripts/build.mjs [--browser=firefox]
import { build } from "esbuild";
import { cp, mkdir, readFile, rm, writeFile } from "node:fs/promises";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const root = join(dirname(fileURLToPath(import.meta.url)), "..");
const browserArg = process.argv.find((arg) => arg.startsWith("--browser="));
const browserName = browserArg ? browserArg.split("=")[1] : "firefox";
const outDir = join(root, "dist");

const manifest = JSON.parse(await readFile(join(root, "manifests", `${browserName}.json`), "utf8"));

await rm(outDir, { recursive: true, force: true });
await mkdir(outDir, { recursive: true });

await build({
  entryPoints: { background: join(root, "src", "background.ts") },
  outdir: outDir,
  bundle: true,
  format: "iife",
  target: "firefox140",
  sourcemap: false,
  logLevel: "warning",
});

await writeFile(join(outDir, "manifest.json"), `${JSON.stringify(manifest, null, 2)}\n`);
console.info(`Extensão (${browserName}) empacotada em ${outDir}`);
