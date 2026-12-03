// O popup de verdade: o popup.html do pacote, o render e a lógica dos cliques, em jsdom, com um background falso.
// Um teste por estado da tabela da especificação (8.5), mais os caminhos dos botões.
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

import { JSDOM } from "jsdom";
import { describe, expect, it, vi } from "vitest";

import type { LinkResult, PopupSnapshot } from "../src/link/types";
import { startPopup, type PopupApi } from "../src/popup/app";
import type { BrowserName } from "../src/protocol/messages";
import { connected, linkRecord, MEET, NOW, popupCases } from "./popup-cases";

const ROOT = join(dirname(fileURLToPath(import.meta.url)), "..");
const html = readFileSync(join(ROOT, "popup.html"), "utf8");
interface Fake {
  api: PopupApi;
  calls: string[];
  snapshot: { value: PopupSnapshot };
  linkResult: { value: LinkResult };
  permission: { value: boolean };
  changed(): void;
  tab: { value: { id: number; url?: string } | null };
}

function fake(snapshot: PopupSnapshot, url: string | undefined = MEET, browser: BrowserName = "firefox"): Fake {
  const calls: string[] = [];
  const state = { value: snapshot };
  const linkResult = { value: { ok: true } as LinkResult };
  const permission = { value: true };
  let listener: () => void = () => undefined;
  const tab = { value: { id: 7, url } as { id: number; url?: string } | null };
  const api: PopupApi = {
    browser,
    targetTab: async () => tab.value,
    state: async () => state.value,
    link: async () => {
      calls.push("link");
      if (linkResult.value.ok) state.value = { ...state.value, link: linkRecord() };
      return linkResult.value;
    },
    unlink: async () => {
      calls.push("unlink");
      state.value = { ...state.value, link: null };
    },
    reconnect: async () => void calls.push("reconnect"),
    setAutoLink: async (enabled) => {
      calls.push(`autoLink:${enabled}`);
      state.value = { ...state.value, autoLink: enabled };
    },
    requestMeetPermission: async () => {
      calls.push("permission");
      return permission.value;
    },
    onChanged: (l) => void (listener = l),
  };
  return { api, calls, snapshot: state, linkResult, permission, changed: () => listener(), tab };
}

async function open(f: Fake) {
  const dom = new JSDOM(html, { url: "moz-extension://test/popup.html" });
  const doc = dom.window.document;
  const polls: (() => void)[] = [];
  const handle = await startPopup(doc, f.api, (cb) => polls.push(cb));
  const q = (id: string) => doc.getElementById(id)!;
  return {
    doc,
    handle,
    polls,
    state: () => q("panel").dataset.state,
    title: () => q("title").textContent,
    detail: () => (q("detail").hidden ? null : q("detail").textContent),
    note: () => (q("note").hidden ? null : q("note").textContent),
    button: () => (q("primary").hidden ? null : { label: q("primary").textContent, action: q("primary").dataset.action, disabled: (q("primary") as HTMLButtonElement).disabled }),
    glyph: () => q("glyph-use").getAttribute("href"),
    autoLink: () => (q("pref").hidden ? null : (q("auto-link") as HTMLInputElement).checked),
    toggleAutoLink: async () => {
      (q("auto-link") as HTMLInputElement).click();
      await new Promise((r) => setTimeout(r, 0));
      await new Promise((r) => setTimeout(r, 0));
    },
    click: async () => {
      (q("primary") as HTMLButtonElement).click();
      await new Promise((r) => setTimeout(r, 0));
      await new Promise((r) => setTimeout(r, 0));
    },
  };
}

describe("popup: um teste por estado da especificação (8.5)", () => {
  it.each(popupCases)("$name", async ({ snapshot, url, id, title, button }) => {
    const popup = await open(fake(snapshot, url));
    expect(popup.state()).toBe(id);
    expect(popup.title()).toBe(title);
    expect(popup.button()).toEqual(button && { ...button, disabled: false });
    expect(popup.glyph()).toMatch(/^#g-(info|check|pause|loader|alert)$/);
  });

  it("cobre os onze estados da tabela, sem repetir nenhum", () => {
    expect(new Set(popupCases.map((c) => c.id)).size).toBe(11);
  });

  it("o contador de sinais aparece só na aba vinculada", async () => {
    expect((await open(fake(connected({ link: linkRecord({ signalsSent: 12 }) })))).detail()).toBe("12 sinais enviados");
    expect((await open(fake(connected()))).detail()).toBeNull();
  });

  it("sem aba para descrever o popup cai em 'Fora do Meet'", async () => {
    const f = fake(connected());
    f.tab.value = null;
    expect((await open(f)).state()).toBe("fora-do-meet");
  });

  it("o popup é inteiro em português do Brasil e traz só texto estático no HTML", () => {
    expect(html).toContain('lang="pt-BR"');
    expect(html).not.toMatch(/innerHTML/);
  });
});

describe("popup: botões", () => {
  it("Vincular pede a permissão primeiro, no gesto do clique, e depois vincula", async () => {
    const f = fake(connected());
    const popup = await open(f);
    await popup.click();
    expect(f.calls).toEqual(["permission", "link"]);
    expect(popup.state()).toBe("vinculada");
    expect(popup.note()).toBeNull();
  });

  it("permissão negada: não tenta vincular e explica onde conceder", async () => {
    const f = fake(connected());
    f.permission.value = false;
    const popup = await open(f);
    await popup.click();
    expect(f.calls).toEqual(["permission"]);
    expect(popup.state()).toBe("pronto");
    expect(popup.note()).toBe("Permita o acesso a meet.google.com em about:addons › Timbro › Permissões.");
  });

  it("permissão negada no Chrome: a explicação aponta para chrome://extensions", async () => {
    const f = fake(connected(), MEET, "chrome");
    f.permission.value = false;
    const popup = await open(f);
    await popup.click();
    expect(popup.note()).toBe("Permita o acesso a meet.google.com em chrome://extensions › Timbro › Detalhes.");
  });

  it("falha ao vincular que o estado não explica vira uma nota, e some no clique seguinte", async () => {
    const f = fake(connected());
    f.linkResult.value = { ok: false, reason: "timeout" };
    const popup = await open(f);
    await popup.click();
    expect(popup.note()).toBe("O Timbro não respondeu. Tente de novo.");
    f.linkResult.value = { ok: true };
    await popup.click();
    expect(popup.note()).toBeNull();
    expect(popup.state()).toBe("vinculada");
  });

  it("link.reject por falta de sessão mostra 'Sem gravação', sem nota repetida", async () => {
    const f = fake(connected());
    f.linkResult.value = { ok: false, reason: "no_session" };
    const popup = await open(f);
    f.snapshot.value = connected({ app: "idle", lastFailure: "no_session" });
    await popup.click();
    expect(popup.state()).toBe("sem-gravacao");
    expect(popup.note()).toBeNull();
  });

  it("Desvincular manda desvincular e o popup volta a 'Pronto'", async () => {
    const f = fake(connected({ link: linkRecord() }));
    const popup = await open(f);
    await popup.click();
    expect(f.calls).toEqual(["unlink"]);
    expect(popup.state()).toBe("pronto");
  });

  it("Reconectar manda reconectar", async () => {
    const f = fake(connected({ bridge: "disconnected", app: null }));
    const popup = await open(f);
    await popup.click();
    expect(f.calls).toEqual(["reconnect"]);
  });

  it("o botão fica desligado enquanto a ação roda, então clique duplo não vincula duas vezes", async () => {
    const f = fake(connected());
    let release: (r: LinkResult) => void = () => undefined;
    f.api.link = vi.fn(() => new Promise<LinkResult>((resolve) => (release = resolve)));
    const popup = await open(f);
    const button = popup.doc.getElementById("primary") as HTMLButtonElement;
    button.click();
    await new Promise((r) => setTimeout(r, 0));
    expect(button.disabled).toBe(true);
    button.click();
    await new Promise((r) => setTimeout(r, 0));
    expect(f.api.link).toHaveBeenCalledTimes(1);
    release({ ok: true });
  });
});

describe("popup: preferência 'Vincular automaticamente'", () => {
  it.each(popupCases)("a chave está à mão em '$name', com o valor guardado", async ({ snapshot, url }) => {
    expect((await open(fake(snapshot, url))).autoLink()).toBe(true);
    expect((await open(fake({ ...snapshot, autoLink: false }, url))).autoLink()).toBe(false);
  });

  it("desligar e religar manda a escolha ao background", async () => {
    const f = fake(connected());
    const popup = await open(f);
    await popup.toggleAutoLink();
    expect(popup.autoLink()).toBe(false);
    await popup.toggleAutoLink();
    expect(popup.autoLink()).toBe(true);
    expect(f.calls).toEqual(["autoLink:false", "autoLink:true"]);
  });

  it("tem nome e explicação para quem usa leitor de tela, e é uma chave liga/desliga", async () => {
    const popup = await open(fake(connected()));
    const input = popup.doc.getElementById("auto-link") as HTMLInputElement;
    expect(input.getAttribute("role")).toBe("switch");
    expect(popup.doc.getElementById(input.getAttribute("aria-labelledby")!)!.textContent).toBe("Vincular automaticamente");
    expect(popup.doc.getElementById(input.getAttribute("aria-describedby")!)!.textContent).toBe("Ao gravar o áudio do Firefox no Timbro, vincula a aba da reunião.");
  });

  it.each([
    ["chrome", "Chrome"],
    ["chromium", "Chromium"],
  ] as const)("no %s, a explicação cita o navegador em uso", async (browser, label) => {
    const popup = await open(fake(connected(), MEET, browser));
    expect(popup.doc.getElementById("auto-link-hint")!.textContent).toBe(`Ao gravar o áudio do ${label} no Timbro, vincula a aba da reunião.`);
  });

  it("o HTML do popup não fixa um navegador", () => {
    expect(html).not.toMatch(/Firefox|Chrome|Chromium/u);
  });

  it("sem aba para descrever não há de onde ler a preferência: a chave não aparece", async () => {
    const f = fake(connected());
    f.tab.value = null;
    expect((await open(f)).autoLink()).toBeNull();
  });
});

describe("popup: atualização ao vivo", () => {
  it("troca de 'Conectando' para 'Pronto' quando o background avisa que mudou", async () => {
    const f = fake(connected({ bridge: "connecting", app: null }));
    const popup = await open(f);
    expect(popup.state()).toBe("conectando");
    f.snapshot.value = connected();
    f.changed();
    await new Promise((r) => setTimeout(r, 0));
    expect(popup.state()).toBe("pronto");
  });

  it("o relógio também mexe no estado: 'Vinculada' vira 'Sem sinal de nomes' aos 60 s", async () => {
    const f = fake(connected({ namesObserver: true, link: linkRecord({ lastNameSignalAt: NOW }) }));
    const popup = await open(f);
    expect(popup.state()).toBe("vinculada");
    f.snapshot.value = { ...f.snapshot.value, now: NOW + 60_000 };
    popup.polls.forEach((tick) => tick());
    await new Promise((r) => setTimeout(r, 0));
    expect(popup.state()).toBe("sem-sinal-de-nomes");
  });
});
