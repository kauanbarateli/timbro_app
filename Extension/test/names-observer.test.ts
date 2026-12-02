// @vitest-environment jsdom
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

import { createNamesObserver } from "../src/content/names-observer";
import { startShell } from "../src/content/shell";
import { parseSignalDraft, type FromContent } from "../src/messages";
import type { SignalDraft } from "../src/protocol/messages";
import { captions, grid, microtasks, mount, tile } from "./meet-dom";

const URL_ = "https://meet.google.com/abc-defg-hij";

beforeEach(() => {
  vi.useFakeTimers();
  vi.setSystemTime(1_764_612_000_000);
});
afterEach(() => {
  vi.useRealTimers();
  document.body.innerHTML = "";
});

function setup() {
  const signals: SignalDraft[] = [];
  const sent: FromContent[] = [];
  const observer = createNamesObserver({ doc: document, emit: (draft) => signals.push(draft) });
  const shell = startShell({ url: URL_, send: (m) => sent.push(m), observer });
  return { signals, sent, shell, observer };
}

describe("observador de nomes no script de conteúdo", () => {
  it("fica inerte até o background mandar observar: a página não é lida", async () => {
    mount(document, grid(tile("1", "Ana Teste")));
    const { signals, sent } = setup();
    await vi.advanceTimersByTimeAsync(10_000);
    expect(signals).toEqual([]);
    expect(sent).toEqual([{ type: "content.ready", url: URL_, namesObserver: true }]);
    expect(vi.getTimerCount()).toBe(0);
  });

  it("observe.start liga o adaptador; observe.stop desliga tudo", async () => {
    mount(document, grid(tile("1", "Ana Teste")));
    const { signals, shell } = setup();
    shell.handle({ type: "observe.start", collect: true, captionText: true });
    expect(signals).toEqual([expect.objectContaining({ kind: "participants", names: ["Ana Teste"] })]);

    shell.handle({ type: "observe.stop" });
    document.querySelector("#grade")!.insertAdjacentHTML("beforeend", tile("2", "Bruno Teste"));
    await microtasks();
    await vi.advanceTimersByTimeAsync(20_000);
    expect(signals).toHaveLength(1);
    expect(vi.getTimerCount()).toBe(0);
  });

  it("com a gravação pausada (collect falso) a página não é lida; ao retomar, só o que vem depois sai", async () => {
    mount(document, grid(tile("1", "Ana Teste")) + captions({ name: "Ana Teste", text: "Antes da pausa." }));
    const { signals, shell } = setup();
    shell.handle({ type: "observe.start", collect: true, captionText: true });
    shell.handle({ type: "observe.collect", enabled: false });
    expect(vi.getTimerCount()).toBe(0);

    // Durante a pausa a legenda cresce. Nada disso pode ser lido nem enviado.
    document.querySelector(".fala")!.textContent = "Antes da pausa. Dita durante a pausa.";
    await microtasks();
    await vi.advanceTimersByTimeAsync(5000);
    expect(signals.filter((s) => s.kind === "caption")).toEqual([]);

    shell.handle({ type: "observe.collect", enabled: true });
    await vi.advanceTimersByTimeAsync(5000);
    expect(signals.filter((s) => s.kind === "caption")).toEqual([]); // o texto já na tela é linha de base
    document.querySelector(".fala")!.textContent = "Antes da pausa. Dita durante a pausa. Agora.";
    await microtasks();
    await vi.advanceTimersByTimeAsync(1000);
    expect(signals.filter((s) => s.kind === "caption")).toEqual([{ kind: "caption", name: "Ana Teste", text: "Agora.", observedAt: expect.any(Number) }]);
  });

  it("observe.start com collect falso (aba vinculada com a gravação pausada) só espera", () => {
    mount(document, grid(tile("1", "Ana Teste")));
    const { signals, shell } = setup();
    shell.handle({ type: "observe.start", collect: false, captionText: true });
    expect(signals).toEqual([]);
    shell.handle({ type: "observe.collect", enabled: true });
    expect(signals).toHaveLength(1);
  });

  it("observe.collect antes de observe.start não liga nada", () => {
    mount(document, grid(tile("1", "Ana Teste")));
    const { signals, shell } = setup();
    shell.handle({ type: "observe.collect", enabled: true });
    expect(signals).toEqual([]);
  });

  it("o interruptor da legenda (captionText) chega ao adaptador", async () => {
    mount(document, captions());
    const { signals, shell } = setup();
    shell.handle({ type: "observe.start", collect: true, captionText: false });
    document.querySelector('[role="region"]')!.innerHTML = captions({ name: "Ana Teste", text: "Segredo" }).replace(/^<div[^>]*>|<\/div>$/gu, "");
    await microtasks();
    await vi.advanceTimersByTimeAsync(2000);
    expect(signals).toEqual([{ kind: "caption", name: "Ana Teste", observedAt: expect.any(Number) }]);
  });
});

describe("sinal do script de conteúdo no background", () => {
  const at = 1_764_612_000_000;

  it("aceita os três tipos e devolve só os campos do contrato", () => {
    expect(parseSignalDraft({ kind: "speaking", name: " Ana Teste ", state: "start", observedAt: at, extra: 1 })).toEqual({ kind: "speaking", name: "Ana Teste", state: "start", observedAt: at });
    expect(parseSignalDraft({ kind: "caption", name: "Ana Teste", text: "Oi", observedAt: at })).toEqual({ kind: "caption", name: "Ana Teste", text: "Oi", observedAt: at });
    expect(parseSignalDraft({ kind: "caption", name: "Ana Teste", observedAt: at })).toEqual({ kind: "caption", name: "Ana Teste", observedAt: at });
    expect(parseSignalDraft({ kind: "participants", names: ["Ana Teste", "Ana Teste", "", 3], observedAt: at })).toEqual({ kind: "participants", names: ["Ana Teste", "Ana Teste"], observedAt: at });
  });

  it("recusa o que não tem forma de sinal", () => {
    for (const bad of [
      null,
      "speaking",
      [],
      { kind: "speaking", name: "Ana Teste", state: "start" },
      { kind: "speaking", name: "Ana Teste", state: "talking", observedAt: at },
      { kind: "speaking", name: "   ", state: "start", observedAt: at },
      { kind: "speaking", name: 7, state: "start", observedAt: at },
      { kind: "caption", name: "Ana Teste", text: 5, observedAt: at },
      { kind: "participants", names: "Ana", observedAt: at },
      { kind: "other", observedAt: at },
      { kind: "speaking", name: "Ana Teste", state: "start", observedAt: -1 },
      { kind: "speaking", name: "Ana Teste", state: "start", observedAt: 1.5 },
    ]) {
      expect(parseSignalDraft(bad)).toBeNull();
    }
  });

  it("corta o texto em 500 e limita a 100 nomes", () => {
    const caption = parseSignalDraft({ kind: "caption", name: "Ana Teste", text: "a".repeat(700), observedAt: at });
    expect(caption && caption.kind === "caption" && caption.text?.length).toBe(500);
    const list = parseSignalDraft({ kind: "participants", names: Array.from({ length: 150 }, (_, i) => `P${i}`), observedAt: at });
    expect(list && list.kind === "participants" && list.names.length).toBe(100);
  });
});
