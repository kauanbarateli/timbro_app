// E2E da extensão real contra o host de prova da Prova B, sem o app.
//
// Pré-requisitos: `pnpm build`, scripts/install-test-host.sh, rede (a aba abre meet.google.com/abc-defg-hij, que é um
// código falso) e o Firefox. O script abre o próprio Firefox, com perfil novo e Marionette numa porta livre, e só
// encerra o que abriu. Salva as imagens do popup e o resultado em docs/evidencias/12/.
//
//   node scripts/e2e/run.mjs
import { execFileSync } from "node:child_process";
import { existsSync, mkdirSync, mkdtempSync, readFileSync, renameSync, rmSync, writeFileSync } from "node:fs";
import { homedir, tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

import { GECKO_ID, launchFirefox } from "./launch.mjs";

const root = join(dirname(fileURLToPath(import.meta.url)), "..", "..");
const evidence = join(root, "..", "docs", "evidencias", "12");
const hostBinary = join(homedir(), "Library", "Application Support", "Timbro", "ext-test", "timbro-spike-host");
const manifest = join(homedir(), "Library", "Application Support", "Mozilla", "NativeMessagingHosts", "com.kauanbarateli.timbro.json");
const MEET = "https://meet.google.com/abc-defg-hij";
const OTHER_MEET = "https://meet.google.com/xyz-wxyz-abc";
const SCENARIO = "E12";

if (!existsSync(hostBinary) || !existsSync(manifest)) {
  console.error("Rode scripts/install-test-host.sh antes.");
  process.exit(2);
}
mkdirSync(evidence, { recursive: true });

const dataDir = mkdtempSync(join(tmpdir(), "timbro-e12-"));
const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));
const host = (...args) => execFileSync(hostBinary, args, { encoding: "utf8", env: { ...process.env, TIMBRO_SPIKE_DIR: dataDir } }).trim();
const jsonl = (name) => {
  const file = join(dataDir, SCENARIO, name);
  return existsSync(file) ? readFileSync(file, "utf8").trim().split("\n").filter(Boolean).map((line) => JSON.parse(line)) : [];
};
const received = (type) => jsonl("sinais.jsonl").filter((l) => l.message?.type === type);
const hostEvents = (event) => jsonl("host.jsonl").filter((l) => l.event === event);

const results = [];
const note = (name, ok, detail = "") => {
  results.push({ name, ok, detail });
  console.log(`${ok ? "OK    " : "FALHOU"} ${name}${detail ? ` · ${detail}` : ""}`);
  return ok;
};

host("cenario", SCENARIO);
host("modo", "normal");

const firefox = await launchFirefox({
  env: { TIMBRO_SPIKE_DIR: dataDir },
  // A event page cai depois de 30 s ociosa. Com 5 s, a porta nativa aberta tem de segurá-la acordada, ou o teste mostra.
  prefs: { "extensions.background.idle.timeout": 5000 },
  startUrl: "about:blank",
});
const m = firefox.marionette;
const ref = (r) => Object.values(r.value ?? r)[0];
const unwrap = (r) => r?.value ?? r;
const script = (code, args = []) => m.executar(code, args);
const asyncScript = async (code) => unwrap(await m.enviar("WebDriver:ExecuteAsyncScript", { script: code, args: [], sandbox: "default", newSandbox: true }));

const tabs = { meet: null, popup: null };
const switchTo = (handle) => m.enviar("WebDriver:SwitchToWindow", { handle });
const currentURL = async () => String(unwrap(await m.enviar("WebDriver:GetCurrentURL")));

async function waitLoaded() {
  for (let i = 0; i < 60; i++) {
    if ((await script("return document.readyState")) === "complete") return;
    await sleep(500);
  }
}

async function until(description, predicate, ms = 15_000) {
  const limit = Date.now() + ms;
  let last;
  while (Date.now() < limit) {
    last = await predicate();
    if (last) return last;
    await sleep(200);
  }
  throw new Error(`${description}: não aconteceu em ${ms} ms`);
}

/** Abre uma aba de página da extensão com o principal do sistema (o Marionette não navega para moz-extension://). */
async function openExtensionPage(path) {
  await m.enviar("Marionette:SetContext", { value: "chrome" });
  const url = await script(
    `const url = WebExtensionPolicy.getByID(arguments[0]).getURL(arguments[1]);
     const tab = gBrowser.addTab(url, { triggeringPrincipal: Services.scriptSecurityManager.getSystemPrincipal() });
     gBrowser.selectedTab = tab;
     return url;`,
    [GECKO_ID, path],
  );
  await m.enviar("Marionette:SetContext", { value: "content" });
  await sleep(800);
  for (const handle of await m.enviar("WebDriver:GetWindowHandles")) {
    await switchTo(handle);
    if ((await currentURL()) === url) return handle;
  }
  throw new Error(`aba ${url} não apareceu`);
}

const browserTabs = async () => JSON.parse(await asyncScript(`const done = arguments[arguments.length - 1];
  window.wrappedJSObject.browser.tabs.query({}).then((t) => done(JSON.stringify(t.map((x) => ({ id: x.id, url: x.url }))))).catch((e) => done('ERR ' + e));`));
const tabIdOf = async (prefix) => (await browserTabs()).find((t) => (t.url ?? "").startsWith(prefix))?.id;
const ext = (code) => asyncScript(`const done = arguments[arguments.length - 1]; const browser = window.wrappedJSObject.browser; (async () => { ${code} })().then((v) => done(JSON.stringify(v ?? null))).catch((e) => done(JSON.stringify('ERR ' + e)));`).then((v) => JSON.parse(v));

const popupState = () => script("return document.getElementById('panel').dataset.state");
const popupTitle = () => script("return document.getElementById('title').textContent");
const popupDetail = () => script("const d = document.getElementById('detail'); return d.hidden ? null : d.textContent");
const popupNote = () => script("const n = document.getElementById('note'); return n.hidden ? null : n.textContent");
const popupButton = () => script("const b = document.getElementById('primary'); return b.hidden ? null : b.textContent");

async function waitState(wanted, ms = 15_000) {
  const states = Array.isArray(wanted) ? wanted : [wanted];
  let last = "";
  try {
    return await until(`estado ${states.join(" ou ")}`, async () => ((last = await popupState()), states.includes(last) ? last : false), ms);
  } catch (error) {
    throw new Error(`${error.message} (estado final: ${last} · ${await popupTitle()})`);
  }
}

async function clickPrimary() {
  const element = ref(await m.enviar("WebDriver:FindElement", { using: "css selector", value: "#primary" }));
  await m.enviar("WebDriver:ElementClick", { id: element });
}

async function shot(name) {
  const element = ref(await m.enviar("WebDriver:FindElement", { using: "css selector", value: "#panel" }));
  const png = unwrap(await m.enviar("WebDriver:TakeScreenshot", { id: element, full: false, hash: false, scroll: true }));
  writeFileSync(join(evidence, `${name}.png`), Buffer.from(png, "base64"));
}

/** Aponta o popup (a aba do popup) para uma aba do navegador e espera ele desenhar. */
async function pointPopupAt(tabId) {
  await switchTo(tabs.popup);
  await script("window.location.href = arguments[0]", [`${await popupBase()}?tab=${tabId}`]);
  await sleep(500);
  await until("popup desenhado", async () => (await script("return document.getElementById('title') !== null && document.getElementById('title').textContent.length > 0")) === true);
}
let popupBaseURL = null;
const popupBase = async () => (popupBaseURL ??= (await currentURL()).split("?")[0]);

async function navigateMeet(url) {
  await switchTo(tabs.meet);
  await m.enviar("WebDriver:Navigate", { url });
  await waitLoaded();
}

const step = async (name, fn) => {
  try {
    await fn();
  } catch (error) {
    note(name, false, String(error.message ?? error));
    if (tabs.popup) await switchTo(tabs.popup).catch(() => undefined); // o passo seguinte parte da aba do popup
  }
};

try {
  // ── 0. a extensão carregou ────────────────────────────────────────────────
  await m.enviar("Marionette:SetContext", { value: "chrome" });
  const policy = await script("const p = WebExtensionPolicy.getByID(arguments[0]); return p ? { version: p.extension.version, name: p.name } : null", [GECKO_ID]);
  await m.enviar("Marionette:SetContext", { value: "content" });
  note("A extensão temporária carregou com o id timbro@kauanbarateli", policy?.name === "Timbro", JSON.stringify(policy));

  // ── 1. handshake ──────────────────────────────────────────────────────────
  await step("Handshake", async () => {
    const [first] = await m.enviar("WebDriver:GetWindowHandles");
    tabs.meet = first;
    await navigateMeet(MEET);
    tabs.popup = await openExtensionPage("popup.html");
    const meetTabId = await until("aba do Meet na lista", () => tabIdOf("https://meet.google.com/"));
    await pointPopupAt(meetTabId);
    const state = await waitState("pronto");
    note("Handshake: hello → status deixa o popup em 'Pronto para vincular.'", state === "pronto" && (await popupTitle()) === "Pronto para vincular.", `botão: ${await popupButton()}`);
    const hello = received("hello")[0]?.message;
    note("O host recebeu o hello com browser=firefox e a versão da extensão", hello?.browser === "firefox" && hello?.extensionVersion === policy?.version && hello?.v === 1, JSON.stringify(hello));
    await shot("pronto");
  });

  // ── 2. vincular ───────────────────────────────────────────────────────────
  let linkId = null;
  await step("Vincular", async () => {
    await clickPrimary();
    await waitState("vinculada");
    const request = received("link.request").at(-1)?.message;
    linkId = request?.linkId ?? null;
    note(
      "Vincular esta aba → link.request (código, aba, observedAt) → link.ack → 'Vinculada'",
      request?.meetingCode === "abc-defg-hij" && Number.isInteger(request?.tabId) && Number.isInteger(request?.observedAt) && Boolean(linkId),
      `${await popupTitle()} · ${await popupDetail()}`,
    );
    const tabId = await tabIdOf("https://meet.google.com/");
    note("O ícone da barra ganha o selo na aba vinculada", (await ext(`return await browser.action.getBadgeText({ tabId: ${tabId} });`)) === "●");
    note(
      "O script de conteúdo está na página do Meet (permissão de host valendo) e fica inerte",
      (await ext(`try { await browser.tabs.sendMessage(${tabId}, { type: 'observe.collect', enabled: true }); return 'recebeu'; } catch (e) { return 'ERR ' + e.message; }`)) === "recebeu",
    );
    await shot("vinculada");
  });

  // ── 3. recarregar a aba retoma sem novo clique ────────────────────────────
  await step("Recarregar", async () => {
    const requestsBefore = received("link.request").length;
    await switchTo(tabs.meet);
    await m.enviar("WebDriver:Refresh");
    await waitLoaded();
    await sleep(1500);
    await switchTo(tabs.popup);
    const tabId = await tabIdOf("https://meet.google.com/");
    note("Recarregar a aba mantém 'Vinculada', sem clique", (await popupState()) === "vinculada");
    note("Recarregar não pede link.request de novo nem manda link.close", received("link.request").length === requestsBefore && !received("link.close").length);
    note("O selo volta depois da recarga", (await ext(`return await browser.action.getBadgeText({ tabId: ${tabId} });`)) === "●");
  });

  // ── 4. a event page não dorme com a porta aberta ──────────────────────────
  await step("Event page", async () => {
    await navigateMeet(MEET); // página nova: o Meet sem login redireciona uns 55 s depois de abrir
    await switchTo(tabs.popup);
    await sleep(2000);
    const startsBefore = hostEvents("start").length;
    const pingsBefore = received("ping").length;
    await sleep(32_000); // mais que o idle de 5 s da preferência e que o intervalo de 25 s do ping
    const startsAfter = hostEvents("start").length;
    const pingsAfter = received("ping").length;
    note("Com o idle em 5 s, a porta nativa aberta mantém o background vivo: nenhuma reconexão em 32 s", startsAfter === startsBefore, `starts ${startsBefore}→${startsAfter}`);
    note("O ping periódico saiu (25 s) e o pong chegou", pingsAfter > pingsBefore, `pings ${pingsBefore}→${pingsAfter}`);
    note("Continua 'Vinculada'", (await popupState()) === "vinculada");
  });

  // ── 5. o host morre: Desconectado, reconexão sozinha e retomada ───────────
  await step("Queda do host", async () => {
    const pid = hostEvents("start").at(-1)?.pid;
    const requestsBefore = received("link.request").length;
    process.kill(pid, "SIGKILL"); // o host é o processo que o Firefox abriu para este perfil (pid vem do host.jsonl desta execução)
    const seen = [];
    const deadline = Date.now() + 15_000;
    while (Date.now() < deadline) {
      const state = await popupState();
      if (seen.at(-1) !== state) seen.push(state);
      if (state === "vinculada" && seen.length > 1) break;
      await sleep(100);
    }
    note("O host cai, o popup mostra a queda e volta sozinho para 'Vinculada'", seen.at(-1) === "vinculada" && seen.length > 1, `sequência: ${seen.join(" → ")}`);
    const resumed = received("link.request").slice(requestsBefore);
    note("A retomada repete o link.request com o MESMO linkId", resumed.length >= 1 && resumed.every((r) => r.message.linkId === linkId), `${resumed.length} pedido(s)`);
    note("Foi um segundo host: o primeiro morreu e o Firefox abriu outro", hostEvents("start").length >= 2 && hostEvents("start").at(-1).pid !== pid);
  });

  // ── 6. o app manda pausar, retomar e revogar ──────────────────────────────
  await step("Mensagens do app", async () => {
    host("push", JSON.stringify({ v: 1, type: "collect", linkId, enabled: false }));
    await waitState("pausado", 6000);
    note("collect enabled=false → 'Gravação pausada. Sinais suspensos.'", (await popupTitle()) === "Gravação pausada. Sinais suspensos.");
    await shot("pausado");
    host("push", JSON.stringify({ v: 1, type: "collect", linkId, enabled: true }));
    await waitState("vinculada", 6000);
    note("collect enabled=true → volta a 'Vinculada'", true);

    host("push", JSON.stringify({ v: 1, type: "link.revoked", linkId, reason: "session_ended" }));
    await waitState("pronto", 6000);
    const tabId = await tabIdOf("https://meet.google.com/");
    note("link.revoked → o popup volta a 'Pronto' e o selo some", (await ext(`return await browser.action.getBadgeText({ tabId: ${tabId} });`)) === "");
  });

  // ── 7. desvincular, navegar e fechar ──────────────────────────────────────
  const relink = async () => {
    await switchTo(tabs.popup);
    await waitState("pronto");
    await clickPrimary();
    await waitState("vinculada");
    return received("link.request").at(-1).message.linkId;
  };
  await step("Desvincular", async () => {
    const id = await relink();
    await clickPrimary();
    await waitState("pronto");
    await sleep(400);
    const close = received("link.close").at(-1)?.message;
    note("Desvincular → link.close reason=user", close?.linkId === id && close?.reason === "user", JSON.stringify(close));
  });
  await step("Navegar", async () => {
    await navigateMeet(MEET);
    const id = await relink();
    await navigateMeet("https://meet.google.com/landing");
    await switchTo(tabs.popup);
    await sleep(1200);
    const close = received("link.close").at(-1)?.message;
    note("Navegar para fora da reunião → link.close reason=navigated", close?.linkId === id && close?.reason === "navigated", JSON.stringify(close));
    await navigateMeet(MEET);
    await switchTo(tabs.popup);
    note("Sem vínculo, a aba volta a 'Pronto'", (await waitState("pronto")) === "pronto");
  });
  await step("Vinculada em outra aba", async () => {
    const id = await relink();
    await m.enviar("WebDriver:NewWindow", { type: "tab", focus: true });
    const second = (await m.enviar("WebDriver:GetWindowHandles")).at(-1);
    await switchTo(second);
    await m.enviar("WebDriver:Navigate", { url: OTHER_MEET });
    await waitLoaded();
    await switchTo(tabs.popup); // as APIs de `browser` só existem na página da extensão
    const otherId = await until("segunda aba do Meet", async () => (await browserTabs()).find((t) => t.url === OTHER_MEET)?.id);
    await pointPopupAt(otherId);
    const state = await waitState("vinculada-em-outra-aba");
    note("Com outra aba vinculada, esta mostra 'Vinculada em outra aba'", state === "vinculada-em-outra-aba");
    await shot("vinculada-em-outra-aba");
    await clickPrimary();
    await waitState("vinculada");
    const moved = received("link.request").at(-1).message;
    note("Vincular aqui move o vínculo: novo link.request para a segunda reunião", moved.meetingCode === "xyz-wxyz-abc" && moved.linkId !== id, moved.meetingCode);
    // volta o popup para a primeira aba: o vínculo dela foi apagado localmente
    await pointPopupAt(await until("primeira aba", () => tabIdOf("https://meet.google.com/abc")));
    note("A primeira aba perdeu o vínculo", (await waitState(["pronto", "vinculada-em-outra-aba"])) === "vinculada-em-outra-aba");
    // fecha a segunda aba, ainda vinculada
    const secondId = otherId;
    await switchTo(second);
    await m.enviar("WebDriver:CloseWindow");
    await switchTo(tabs.popup);
    await sleep(1200);
    const close = received("link.close").at(-1)?.message;
    note("Fechar a aba vinculada → link.close reason=tab_closed", close?.reason === "tab_closed", `aba ${secondId}`);
  });

  // ── 8. app fechado, sem gravação, ponte ausente ───────────────────────────
  await step("Fora do Meet", async () => {
    await switchTo(tabs.meet);
    await m.enviar("WebDriver:NewWindow", { type: "tab", focus: true });
    const blank = (await m.enviar("WebDriver:GetWindowHandles")).at(-1);
    await switchTo(blank);
    await m.enviar("WebDriver:Navigate", { url: "about:blank" });
    await switchTo(tabs.popup);
    const blankId = await until("aba em branco", async () => (await browserTabs()).find((t) => t.url === undefined || t.url === "about:blank")?.id); // o Firefox esconde a URL de abas fora das permissões
    await pointPopupAt(blankId);
    note("Fora do Meet: 'Abra uma reunião do Meet.' e nenhum botão", (await waitState("fora-do-meet")) === "fora-do-meet" && (await popupButton()) === null);
    await shot("fora-do-meet");
    await switchTo(blank);
    await m.enviar("WebDriver:CloseWindow");
    await switchTo(tabs.popup);
    await pointPopupAt(await tabIdOf("https://meet.google.com/"));
  });

  await step("Sem gravação", async () => {
    host("modo", "idle");
    await clickReconnectViaBackground();
    note("App ocioso → 'Inicie a gravação no Timbro para vincular.'", (await waitState("sem-gravacao")) === "sem-gravacao");
    await shot("sem-gravacao");
  });

  await step("App fechado", async () => {
    host("modo", "app_closed");
    await clickReconnectViaBackground();
    const state = await waitState("app-fechado");
    note("bridge.error app_closed → 'Abra o Timbro.'", state === "app-fechado" && (await popupButton()) === null);
    await shot("app-fechado");
    host("modo", "normal");
    const recovered = await waitState("pronto", 12_000);
    note("Sem clique: quando o app abre, o hello repetido leva de volta a 'Pronto' (até 5 s)", recovered === "pronto");
  });

  await step("Ponte indisponível", async () => {
    renameSync(manifest, `${manifest}.off`);
    try {
      await clickReconnectViaBackground();
      const state = await waitState("ponte-indisponivel");
      note("Sem manifesto → 'Instale a ponte em Timbro › Configurações › Integrações.' com Reconectar", state === "ponte-indisponivel" && (await popupButton()) === "Reconectar");
      await shot("ponte-indisponivel");
    } finally {
      renameSync(`${manifest}.off`, manifest);
    }
    await clickPrimary(); // Reconectar
    note("Com o manifesto de volta, Reconectar leva a 'Pronto'", (await waitState("pronto")) === "pronto");
  });
} catch (error) {
  note("E2E interrompido", false, String(error.stack ?? error));
} finally {
  await firefox.stop();
}

/** O mesmo que o botão Reconectar, pelo background: o popup só mostra o botão nos estados que o pedem. */
async function clickReconnectViaBackground() {
  await ext("return await browser.runtime.sendMessage({ type: 'popup.reconnect' });");
}

const failed = results.filter((r) => !r.ok);
const lines = [
  "# Integração da extensão com o host de prova (ticket 12)",
  "",
  `Execução: ${new Date().toISOString()} · Firefox ${execFileSync(process.env.TIMBRO_FIREFOX_BIN ?? "/Applications/Firefox.app/Contents/MacOS/firefox", ["--version"], { encoding: "utf8" }).trim()} · extensão temporária \`${GECKO_ID}\``,
  "",
  `${results.length - failed.length} de ${results.length} verificações passaram.`,
  "",
  "| | Verificação | Detalhe |",
  "|---|---|---|",
  ...results.map((r) => `| ${r.ok ? "✓" : "✗"} | ${r.name} | ${r.detail.replaceAll("|", "\\|").replaceAll("\n", " ")} |`),
  "",
];
writeFileSync(join(evidence, "e2e.md"), lines.join("\n"));
rmSync(dataDir, { recursive: true, force: true });
console.log(`\n${results.length - failed.length} de ${results.length} verificações passaram · relatório em docs/evidencias/12/e2e.md`);
process.exit(failed.length === 0 ? 0 : 1);
