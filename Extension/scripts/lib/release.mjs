// Peças comuns do empacotamento (package.mjs) e da assinatura (sign.mjs).
import { spawn } from "node:child_process";
import { mkdir, readFile, readdir, stat } from "node:fs/promises";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";

export const root = join(dirname(fileURLToPath(import.meta.url)), "..", "..");
export const defaultOutDir = join(root, "..", "build", "extension");
const webExtBin = join(root, "node_modules", ".bin", "web-ext");

/** Variáveis de ambiente com as chaves da AMO. Só o ambiente local as guarda, nunca um arquivo. */
export const KEY_VARIABLES = ["AMO_JWT_ISSUER", "AMO_JWT_SECRET"];

/** Quais das variáveis das chaves faltam (ou estão vazias). */
export function missingKeys(env) {
  return KEY_VARIABLES.filter((name) => !env[name] || env[name].trim() === "");
}

/** Troca cada segredo que aparecer no texto por `***`. Os segredos curtos demais não entram. */
export function redact(text, secrets) {
  let result = text;
  for (const secret of secrets) {
    if (secret && secret.length >= 4) result = result.split(secret).join("***");
  }
  return result;
}

/** Lê `--out=<pasta>`; sem ele, `build/extension/` na raiz do repositório. */
export function outDirFromArgs(argv) {
  const arg = argv.find((item) => item.startsWith("--out="));
  return arg ? resolve(arg.slice("--out=".length)) : defaultOutDir;
}

export async function readManifest(browser = "firefox") {
  return JSON.parse(await readFile(join(root, "manifests", `${browser}.json`), "utf8"));
}

/**
 * Roda um programa e devolve o código de saída. Com `secrets`, a saída passa por `redact` antes de
 * chegar ao terminal. A saída fica toda em memória (é curta) para a redação pegar um segredo que o
 * programa tenha escrito em dois pedaços.
 */
export function run(command, args, { env = process.env, secrets = [] } = {}) {
  return new Promise((resolveRun) => {
    const child = spawn(command, args, { cwd: root, env, stdio: ["ignore", "pipe", "pipe"] });
    let stdout = "";
    let stderr = "";
    child.stdout.on("data", (chunk) => (stdout += chunk));
    child.stderr.on("data", (chunk) => (stderr += chunk));
    child.on("error", (error) => {
      process.stderr.write(`${redact(String(error.message), secrets)}\n`);
      resolveRun({ code: 127, output: "" });
    });
    child.on("close", (code) => {
      const out = redact(stdout, secrets);
      const err = redact(stderr, secrets);
      if (out) process.stdout.write(out);
      if (err) process.stderr.write(err);
      resolveRun({ code: code ?? 1, output: `${out}\n${err}` });
    });
  });
}

/** `node scripts/build.mjs`: recria a saída de um navegador (`dist/` ou `dist-chrome/`). */
export function buildDist(browser = "firefox") {
  return run(process.execPath, [join(root, "scripts", "build.mjs"), `--browser=${browser}`]);
}

export function webExt(args, options) {
  return run(webExtBin, ["--no-config-discovery", ...args], options);
}

export async function ensureDir(path) {
  await mkdir(path, { recursive: true });
}

/** Os `.xpi` da pasta, com a hora de modificação. */
export async function listXpi(dir) {
  let names = [];
  try {
    names = await readdir(dir);
  } catch {
    return [];
  }
  const files = [];
  for (const name of names.filter((n) => n.endsWith(".xpi"))) {
    const path = join(dir, name);
    files.push({ path, name, mtimeMs: (await stat(path)).mtimeMs });
  }
  return files;
}
