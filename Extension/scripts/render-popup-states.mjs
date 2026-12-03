// Gera as imagens do popup, um estado por vez, sem gravação de tela nem permissão do macOS.
// Usa o popup.html, o popup.css e o render de verdade: o jsdom monta cada estado a partir dos mesmos casos dos testes
// (test/popup-cases.ts) e um Firefox sem janela (-headless, perfil temporário, -no-remote) desenha e fotografa o painel.
// Não mexe em nenhum outro Firefox: abre o próprio e encerra só ele.
//
//   node scripts/render-popup-states.mjs        → docs/evidencias/12/popup-*.png
import { spawn } from "node:child_process";
import { mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { createServer } from "node:net";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

import { build } from "esbuild";
import { JSDOM } from "jsdom";

import { Marionette } from "./e2e/marionette.mjs";

const root = join(dirname(fileURLToPath(import.meta.url)), "..");
const evidence = join(root, "..", "docs", "evidencias", "12");
const FIREFOX = process.env.TIMBRO_FIREFOX_BIN ?? "/Applications/Firefox.app/Contents/MacOS/firefox";
const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));
mkdirSync(evidence, { recursive: true });

const work = mkdtempSync(join(tmpdir(), "timbro-popup-"));

// 1. Traz render, view e os casos (TypeScript) para um módulo que o Node importa.
const bundled = await build({
  stdin: {
    contents: `export { render } from "./src/popup/render";
               export { autoLinkHint, derivePopupView } from "./src/popup/view";
               export { popupCases, popupFailureCase } from "./test/popup-cases";`,
    resolveDir: root,
    loader: "ts",
  },
  bundle: true,
  format: "esm",
  platform: "node",
  write: false,
  logLevel: "warning",
});
const modulePath = join(work, "popup-render.mjs");
writeFileSync(modulePath, bundled.outputFiles[0].text);
const { render, autoLinkHint, derivePopupView, popupCases, popupFailureCase } = await import(pathToFileURL(modulePath).href);

// 2. Uma página por estado.
const html = readFileSync(join(root, "popup.html"), "utf8");
const css = readFileSync(join(root, "popup.css"), "utf8");
const all = [...popupCases, popupFailureCase];
const pages = all.map((item, index) => {
  const dom = new JSDOM(html);
  const doc = dom.window.document;
  const view = derivePopupView(item.snapshot, item.url);
  if (view.id !== item.id) throw new Error(`${item.name}: o estado derivado é ${view.id}, esperado ${item.id}`);
  doc.getElementById("auto-link-hint").textContent = autoLinkHint("firefox");
  render(doc, view, item.note ?? null, item.snapshot.autoLink);
  doc.querySelectorAll("script").forEach((node) => node.remove());
  doc.querySelectorAll('link[rel="stylesheet"]').forEach((node) => {
    const style = doc.createElement("style");
    style.textContent = css;
    node.replaceWith(style);
  });
  const slug = item.note ? `${item.id}-com-falha` : item.id;
  const file = join(work, `${slug}.html`);
  writeFileSync(file, dom.serialize());
  return { item, slug, file, panel: doc.getElementById("panel").outerHTML, symbols: doc.querySelector("svg[aria-hidden]").outerHTML, index };
});

// A folha com todos os estados lado a lado: o mesmo CSS, sem as regras de html/body do popup.
const sheetCss = css.replace(/html,\s*body\s*\{[^}]*\}/u, "").replace(/body\s*\{\s*width:\s*300px;\s*\}/u, "");
const cells = pages
  .map((p) => `<figure><div class="frame">${p.panel}</div><figcaption>${String(p.index + 1).padStart(2, "0")} · ${p.item.name}</figcaption></figure>`)
  .join("\n");
const sheetFile = join(work, "folha.html");
writeFileSync(
  sheetFile,
  `<!doctype html><html lang="pt-BR"><head><meta charset="utf-8"><style>${sheetCss}
  body { margin: 0; background: #ececea; font: 12px/1.3 system-ui, sans-serif; color: #55554f; }
  #sheet { display: grid; grid-template-columns: repeat(4, 300px); gap: 26px 22px; padding: 28px; width: max-content; align-items: start; }
  figure { margin: 0; } figcaption { margin: 8px 2px 0; }
  .frame { border-radius: 14px; overflow: hidden; box-shadow: 0 1px 2px rgb(0 0 0 / .18), 0 8px 24px rgb(0 0 0 / .12); }
  .frame #panel { width: 300px; background: #151515; color: #fff; }
  </style></head><body>${pages[0].symbols}<div id="sheet">${cells}</div></body></html>`,
);

// 3. Firefox sem janela, perfil temporário.
const port = await new Promise((resolve, reject) => {
  const server = createServer();
  server.once("error", reject);
  server.listen(0, "127.0.0.1", () => {
    const { port: free } = server.address();
    server.close(() => resolve(free));
  });
});
const profile = join(work, "perfil");
mkdirSync(profile);
writeFileSync(
  join(profile, "user.js"),
  [
    `user_pref("marionette.port", ${port});`,
    'user_pref("layout.css.devPixelsPerPx", "2.0");', // imagens nítidas
    'user_pref("browser.shell.checkDefaultBrowser", false);',
    'user_pref("browser.startup.homepage", "about:blank");',
    'user_pref("datareporting.policy.dataSubmissionEnabled", false);',
    'user_pref("toolkit.telemetry.reportingpolicy.firstRun", false);',
  ].join("\n"),
);
const child = spawn(FIREFOX, ["-headless", "-marionette", "-no-remote", "-profile", profile, "about:blank"], {
  env: { ...process.env, MOZ_REMOTE_ALLOW_SYSTEM_ACCESS: "1" },
  stdio: "ignore",
});

const marionette = new Marionette(port);
const written = [];
try {
  await marionette.conectar();
  await marionette.enviar("WebDriver:NewSession", { capabilities: {} });
  await marionette.enviar("WebDriver:SetWindowRect", { width: 1400, height: 1000 });
  const ref = (r) => Object.values(r.value ?? r)[0];
  const capture = async (file, selector, out) => {
    await marionette.enviar("WebDriver:Navigate", { url: pathToFileURL(file).href });
    await sleep(300);
    const element = ref(await marionette.enviar("WebDriver:FindElement", { using: "css selector", value: selector }));
    const result = await marionette.enviar("WebDriver:TakeScreenshot", { id: element, full: false, hash: false, scroll: true });
    writeFileSync(join(evidence, out), Buffer.from(result.value ?? result, "base64"));
    written.push(out);
  };
  for (const page of pages) await capture(page.file, "#panel", `popup-${String(page.index + 1).padStart(2, "0")}-${page.slug}.png`);
  await capture(sheetFile, "#sheet", "popup-estados.png");
} finally {
  marionette.fechar();
  child.kill("SIGTERM");
  await sleep(1000);
  if (child.exitCode === null) child.kill("SIGKILL");
  rmSync(work, { recursive: true, force: true });
}
console.log(`${written.length} imagens em docs/evidencias/12/:\n${written.map((name) => `  ${name}`).join("\n")}`);
