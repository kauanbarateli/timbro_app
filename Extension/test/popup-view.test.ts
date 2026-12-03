import { describe, expect, it } from "vitest";

import type { LinkRecord, PopupSnapshot } from "../src/link/types";
import { derivePopupView, failureMessage, NAMES_SILENCE_MS } from "../src/popup/view";

const MEET = "https://meet.google.com/abc-defg-hij";
const NOW = 1_764_612_000_000;

const base: PopupSnapshot = {
  bridge: "connected",
  bridgeDetail: null,
  app: "recording",
  link: null,
  linkedElsewhere: false,
  namesObserver: false,
  autoLink: true,
  lastFailure: null,
  now: NOW,
};

const link = (extra: Partial<LinkRecord> = {}): LinkRecord => ({
  tabId: 7,
  linkId: "6f1d2c3a-8b4e-4f5a-9c7d-0e1f2a3b4c5d",
  meetingCode: "abc-defg-hij",
  sessionId: "7f9c2e1a-3b4d-4c5e-9f60-1a2b3c4d5e6f",
  collect: true,
  captionText: true,
  linkedAt: NOW - 10_000,
  signalsSent: 4,
  lastNameSignalAt: NOW - 1_000,
  ...extra,
});

/** Os estados da tabela da especificação, seção 8.5, com o texto e a ação de cada um. */
describe("estados do popup (especificação, 8.5)", () => {
  it.each([
    ["Fora do Meet", base, "https://example.com/", "fora-do-meet", "Abra uma reunião do Meet.", null],
    ["Fora do Meet, sem URL legível", base, undefined, "fora-do-meet", "Abra uma reunião do Meet.", null],
    ["Fora do Meet, na tela de entrada", base, "https://meet.google.com/landing", "fora-do-meet", "Abra uma reunião do Meet.", null],
    ["Conectando", { ...base, bridge: "connecting", app: null }, MEET, "conectando", "Conectando à ponte…", null],
    ["Conectando antes da primeira tentativa", { ...base, bridge: "idle", app: null }, MEET, "conectando", "Conectando à ponte…", null],
    ["Ponte indisponível", { ...base, bridge: "unavailable", app: null }, MEET, "ponte-indisponivel", "Instale a ponte em Timbro › Configurações › Integrações.", { action: "reconnect", label: "Reconectar" }],
    ["App fechado", { ...base, bridge: "app_closed", app: null }, MEET, "app-fechado", "Abra o Timbro.", null],
    ["Sem gravação", { ...base, app: "idle" }, MEET, "sem-gravacao", "Inicie a gravação no Timbro para vincular.", null],
    ["Sem gravação enquanto o app processa", { ...base, app: "processing" }, MEET, "sem-gravacao", "Inicie a gravação no Timbro para vincular.", null],
    ["Sem gravação depois de um link.reject", { ...base, lastFailure: "no_session" }, MEET, "sem-gravacao", "Inicie a gravação no Timbro para vincular.", null],
    ["Pronto para vincular", base, MEET, "pronto", "Pronto para vincular.", { action: "link", label: "Vincular esta aba" }],
    ["Pronto para vincular com a gravação pausada", { ...base, app: "paused" }, MEET, "pronto", "Pronto para vincular.", { action: "link", label: "Vincular esta aba" }],
    ["Vinculada", { ...base, link: link() }, MEET, "vinculada", "Vinculada à gravação", { action: "unlink", label: "Desvincular" }],
    ["Vinculada em outra aba", { ...base, linkedElsewhere: true }, MEET, "vinculada-em-outra-aba", "Vinculada em outra aba", { action: "link", label: "Vincular esta aba" }],
    ["Pausado", { ...base, link: link({ collect: false }) }, MEET, "pausado", "Gravação pausada. Sinais suspensos.", { action: "unlink", label: "Desvincular" }],
    ["Desconectado", { ...base, bridge: "disconnected", app: null }, MEET, "desconectado", "Ponte desconectada.", { action: "reconnect", label: "Reconectar" }],
  ] as const)("%s", (_nome, snapshot, url, id, title, primary) => {
    const view = derivePopupView(snapshot as PopupSnapshot, url);
    expect(view.id).toBe(id);
    expect(view.title).toBe(title);
    expect(view.primary).toEqual(primary);
  });

  it("Sem sinal de nomes: texto da especificação, e a pessoa ainda pode desvincular", () => {
    const view = derivePopupView({ ...base, namesObserver: true, now: NOW + NAMES_SILENCE_MS, link: link({ lastNameSignalAt: NOW }) }, MEET);
    expect(view).toMatchObject({
      id: "sem-sinal-de-nomes",
      title: "Sem sinal de nomes. Ative as legendas do Meet para melhorar as sugestões.",
      primary: { action: "unlink", label: "Desvincular" },
    });
  });

  it("o contador diz quantos sinais foram enviados, no singular e no plural", () => {
    const detail = (n: number) => derivePopupView({ ...base, link: link({ signalsSent: n }) }, MEET).detail;
    expect(detail(0)).toBe("0 sinais enviados");
    expect(detail(1)).toBe("1 sinal enviado");
    expect(detail(42)).toBe("42 sinais enviados");
  });
});

describe("gatilho de 'Sem sinal de nomes'", () => {
  const view = (extra: Partial<PopupSnapshot>, record: Partial<LinkRecord> = {}) =>
    derivePopupView({ ...base, namesObserver: true, link: link(record), ...extra }, MEET).id;

  it("dispara aos 60 s sem speaking ou caption, contados do último sinal", () => {
    expect(view({ now: NOW + NAMES_SILENCE_MS - 1 }, { lastNameSignalAt: NOW })).toBe("vinculada");
    expect(view({ now: NOW + NAMES_SILENCE_MS }, { lastNameSignalAt: NOW })).toBe("sem-sinal-de-nomes");
  });

  it("antes de qualquer sinal, os 60 s contam do vínculo", () => {
    expect(view({ now: NOW - 10_000 + NAMES_SILENCE_MS - 1 }, { lastNameSignalAt: null, linkedAt: NOW - 10_000 })).toBe("vinculada");
    expect(view({ now: NOW - 10_000 + NAMES_SILENCE_MS }, { lastNameSignalAt: null, linkedAt: NOW - 10_000 })).toBe("sem-sinal-de-nomes");
  });

  it("sem o observador de nomes (ticket 13) o aviso nunca aparece", () => {
    expect(view({ namesObserver: false, now: NOW + 10 * NAMES_SILENCE_MS }, { lastNameSignalAt: null })).toBe("vinculada");
  });

  it("com a coleta suspensa vale 'Pausado', não 'Sem sinal'", () => {
    expect(view({ now: NOW + 10 * NAMES_SILENCE_MS }, { collect: false })).toBe("pausado");
  });
});

describe("prioridade entre estados", () => {
  it("a ponte vence o vínculo: com a porta caída o popup pede Reconectar", () => {
    expect(derivePopupView({ ...base, bridge: "disconnected", app: null, link: link() }, MEET).id).toBe("desconectado");
  });

  it("fora do Meet vence tudo", () => {
    expect(derivePopupView({ ...base, bridge: "unavailable", app: null }, "https://example.com").id).toBe("fora-do-meet");
  });

  it("o vínculo desta aba vence 'vinculada em outra aba'", () => {
    expect(derivePopupView({ ...base, link: link(), linkedElsewhere: true }, MEET).id).toBe("vinculada");
  });
});

describe("mensagens de falha ao vincular", () => {
  it.each([
    ["no_permission", "Permita o acesso a meet.google.com em about:addons › Timbro › Permissões."],
    ["version", "A extensão e o Timbro estão em versões diferentes. Atualize os dois."],
    ["timeout", "O Timbro não respondeu. Tente de novo."],
    ["bridge_error", "A ponte recusou o pedido. Tente de novo."],
  ] as const)("%s", (reason, text) => {
    expect(failureMessage(reason, "firefox")).toBe(text);
  });

  it.each(["chrome", "chromium"] as const)("no %s, a permissão se dá em chrome://extensions", (browser) => {
    expect(failureMessage("no_permission", browser)).toBe("Permita o acesso a meet.google.com em chrome://extensions › Timbro › Detalhes.");
  });

  it("falhas que o próprio estado do popup já explica não repetem a mensagem", () => {
    for (const reason of ["not_meet", "bridge_not_ready", "app_closed", "disconnected", "no_session"] as const) {
      expect(failureMessage(reason, "firefox"), reason).toBeNull();
    }
  });
});
