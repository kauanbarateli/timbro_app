// Compila a extensão de prova para extension/dist. Um bundle por ponto de entrada, sem módulos ES
// (scripts de conteúdo do MV3 no Firefox não aceitam import).
import { build } from 'esbuild';
import { copyFileSync, mkdirSync, rmSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const raiz = join(dirname(fileURLToPath(import.meta.url)), '..');
const dist = join(raiz, 'extension', 'dist');

rmSync(dist, { recursive: true, force: true });
mkdirSync(dist, { recursive: true });

await build({
  entryPoints: ['background', 'content', 'popup'].map((nome) => join(raiz, 'extension', 'src', `${nome}.ts`)),
  outdir: dist,
  bundle: true,
  format: 'iife',
  target: 'firefox140',
  sourcemap: false,
  logLevel: 'info',
});

for (const arquivo of ['manifest.json', 'popup.html']) copyFileSync(join(raiz, 'extension', arquivo), join(dist, arquivo));
console.log(`extensão de prova em ${dist}`);
