// @vitest-environment jsdom
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

import { captionBlocks, cleanName, currentParticipants, findTiles, observeMeet, SpeakingTracker } from "../src/content/meet-adapter";
import type { SignalDraft } from "../src/protocol/messages";
import { captions, grid, microtasks, mount, people, size, tile } from "./meet-dom";

const signals: SignalDraft[] = [];
const captionsEmitted = () => signals.filter((s): s is Extract<SignalDraft, { kind: "caption" }> => s.kind === "caption");
const speech = () => signals.flatMap((s) => (s.kind === "speaking" ? [`${s.name}:${s.state}`] : []));
let stop: (() => void) | null = null;

beforeEach(() => {
  vi.useFakeTimers();
  vi.setSystemTime(1_764_612_000_000);
  signals.length = 0;
});
afterEach(() => {
  stop?.();
  stop = null;
  vi.useRealTimers();
  document.body.innerHTML = "";
});

const begin = (captionText = true, now?: () => number) => {
  stop = observeMeet(document, (s) => signals.push(s), { captionText, ...(now ? { now } : {}) });
};

describe("blocos de participante", () => {
  it("lê o nome, marca o próprio bloco e ignora os itens da lista de pessoas", () => {
    mount(document, grid(tile("1", "Ana Teste"), tile("2", "Bruno Teste (Você)")) + people("Ana Teste", "Bruno Teste"));
    const tiles = findTiles(document);
    expect(tiles.map((t) => t.name)).toEqual(["Ana Teste", "Bruno Teste"]);
    expect(tiles.map((t) => t.self)).toEqual([false, true]);
  });

  it("usa data-self-name quando existe, e o rótulo \"Você\" sozinho não é nome de ninguém", () => {
    mount(document, grid(`<div data-participant-id="x"><div data-self-name="Você"></div><span>Ruído</span></div>`));
    const [block] = findTiles(document);
    expect(block).toMatchObject({ name: null, self: true });
  });

  it("tira as anotações do Meet do nome e normaliza", () => {
    expect(cleanName("Ana Souza (apresentando)")).toEqual({ name: "Ana Souza", self: false });
    expect(cleanName("Ana Souza (Você)")).toEqual({ name: "Ana Souza", self: true });
    expect(cleanName("  Ana \u0007Souza ")).toEqual({ name: "Ana Souza", self: false });
    expect(cleanName("   ")).toEqual({ name: null, self: false });
    expect(cleanName("You")).toEqual({ name: null, self: true });
    expect(cleanName("x".repeat(101)).name).toBeNull();
  });

  it("um nome vazio ou de 101 caracteres não vira sinal", () => {
    mount(document, grid(tile("1", "x".repeat(101)), tile("2", "Ana Teste")));
    begin();
    expect(signals).toEqual([expect.objectContaining({ kind: "participants", names: ["Ana Teste"] })]);
  });
});

describe("legendas", () => {
  it("só emite o bloco que aparece depois do início, 700 ms depois de parar de mudar", async () => {
    mount(document, grid(tile("1", "Ana Teste")) + captions());
    begin();
    document.querySelector('[role="region"]')!.insertAdjacentHTML("beforeend", captions({ name: "Ana Teste", text: "Envio a primeira" }).replace(/^<div[^>]*>|<\/div>$/gu, ""));
    await microtasks();
    expect(captionBlocks(document.querySelector('[role="region"]')!)).toHaveLength(1);

    await vi.advanceTimersByTimeAsync(699);
    expect(captionsEmitted()).toHaveLength(0);
    await vi.advanceTimersByTimeAsync(1);
    expect(captionsEmitted()).toEqual([{ kind: "caption", name: "Ana Teste", text: "Envio a primeira", observedAt: expect.any(Number) }]);
  });

  it("a legenda que já estava na tela ao começar é só linha de base: nada dela é emitido", async () => {
    mount(document, captions({ name: "Ana Teste", text: "Isto foi dito antes." }));
    begin();
    await vi.advanceTimersByTimeAsync(5000);
    expect(captionsEmitted()).toHaveLength(0);
  });

  it("depois da linha de base, o que o bloco acrescenta sai como acréscimo, só depois do silêncio", async () => {
    mount(document, captions({ name: "Ana Teste", text: "Envio a primeira" }));
    begin();
    const speechBlock = document.querySelector(".fala")!;

    speechBlock.textContent = "Envio a primeira versão";
    await microtasks();
    await vi.advanceTimersByTimeAsync(400);
    speechBlock.textContent = "Envio a primeira versão amanhã.";
    await microtasks();
    await vi.advanceTimersByTimeAsync(600);
    expect(captionsEmitted()).toHaveLength(0); // o segundo acréscimo reiniciou a contagem de 700 ms
    await vi.advanceTimersByTimeAsync(300);

    expect(captionsEmitted().map((c) => c.text)).toEqual(["versão amanhã."]);
  });

  // Na reunião real de 02/12 o Meet reescrevia o bloco (corrigia as últimas palavras, tirava as
  // primeiras linhas de uma fala longa) e a extensão reenviava o bloco inteiro, até 500 caracteres.
  const rewrite = async (before: string, after: string) => {
    mount(document, captions({ name: "Ana Teste", text: before }));
    begin();
    document.querySelector(".fala")!.textContent = after;
    await microtasks();
    await vi.advanceTimersByTimeAsync(800);
    return captionsEmitted().map((c) => c.text);
  };

  it("quando o Meet corrige as últimas palavras, sai só o trecho a partir da correção", async () => {
    expect(await rewrite("Envio a primeira parte do relatório", "Envio a primeira versão do relatório amanhã cedo.")).toEqual([
      "versão do relatório amanhã cedo.",
    ]);
  });

  it("acento corrigido numa palavra já enviada não a reenvia", async () => {
    expect(await rewrite("Envio a primeira versao", "Envio a primeira versão amanhã.")).toEqual(["amanhã."]);
  });

  it("pontuação e maiúscula novas no que já foi enviado não reenviam o bloco", async () => {
    expect(await rewrite("envio a primeira versão", "Envio a primeira versão, amanhã.")).toEqual(["amanhã."]);
  });

  it("quando o bloco perde as primeiras linhas, sai só o que é novo", async () => {
    expect(
      await rewrite(
        "Bom dia a todos, obrigado por entrarem. A pauta de hoje tem três itens",
        "A pauta de hoje tem três itens: cronograma, orçamento e contratações.",
      ),
    ).toEqual(["cronograma, orçamento e contratações."]);
  });

  it("um bloco que trocou de texto por inteiro sai inteiro", async () => {
    expect(await rewrite("Bom dia a todos", "O orçamento fecha na sexta.")).toEqual(["O orçamento fecha na sexta."]);
  });

  it("um texto novo longo demais guarda o fim, que é o mais recente", async () => {
    mount(document, captions());
    begin();
    const text = `${"palavra ".repeat(80)}fim da fala`;
    document.querySelector('[role="region"]')!.innerHTML = captions({ name: "Ana Teste", text }).replace(/^<div[^>]*>|<\/div>$/gu, "");
    await microtasks();
    await vi.advanceTimersByTimeAsync(2000);
    const sent = captionsEmitted()[0]?.text ?? "";
    expect([...sent]).toHaveLength(500);
    expect(sent.endsWith("fim da fala")).toBe(true);
  });

  it("sem permissão para o texto (captionText falso), emite só o nome", async () => {
    mount(document, captions());
    begin(false);
    document.querySelector('[role="region"]')!.innerHTML = captions({ name: "Ana Teste", text: "Segredo de reunião" }).replace(/^<div[^>]*>|<\/div>$/gu, "");
    await microtasks();
    await vi.advanceTimersByTimeAsync(2000);
    expect(captionsEmitted()).toHaveLength(1);
    expect(captionsEmitted()[0]).toEqual({ kind: "caption", name: "Ana Teste", observedAt: expect.any(Number) });
    expect(JSON.stringify(signals)).not.toContain("Segredo");
  });

  it("corta o texto em 500 pontos de código", async () => {
    mount(document, captions());
    begin();
    document.querySelector('[role="region"]')!.innerHTML = captions({ name: "Ana Teste", text: "😀".repeat(600) }).replace(/^<div[^>]*>|<\/div>$/gu, "");
    await microtasks();
    await vi.advanceTimersByTimeAsync(2000);
    expect([...(captionsEmitted()[0]?.text ?? "")]).toHaveLength(500);
  });

  it("um bloco removido com texto pendente é emitido na hora", async () => {
    mount(document, captions());
    begin();
    document.querySelector('[role="region"]')!.innerHTML = captions({ name: "Ana Teste", text: "Última frase" }).replace(/^<div[^>]*>|<\/div>$/gu, "");
    await microtasks();
    await vi.advanceTimersByTimeAsync(300);
    document.querySelector(".bloco")!.remove();
    await microtasks();
    await vi.advanceTimersByTimeAsync(130);
    expect(captionsEmitted().map((c) => c.text)).toEqual(["Última frase"]);
  });
});

describe("lista de participantes", () => {
  it("emite ao começar e depois só na mudança, no máximo uma vez a cada 5 s", async () => {
    mount(document, grid(tile("1", "Ana Teste")));
    begin();
    expect(signals).toEqual([expect.objectContaining({ kind: "participants", names: ["Ana Teste"] })]);

    document.querySelector("#grade")!.insertAdjacentHTML("beforeend", tile("2", "Bruno Teste"));
    await microtasks();
    await vi.advanceTimersByTimeAsync(2000);
    expect(signals).toHaveLength(1); // dentro dos 5 s
    await vi.advanceTimersByTimeAsync(3100);
    expect(signals).toHaveLength(2);
    expect(signals[1]).toMatchObject({ kind: "participants", names: ["Ana Teste", "Bruno Teste"] });
  });

  it("não repete quando nada mudou, prefere o painel de pessoas e mantém os homônimos", async () => {
    mount(document, grid(tile("1", "Ana Teste")) + people("Ana Teste", "Bruno Teste", "Bruno Teste"));
    begin();
    await vi.advanceTimersByTimeAsync(20_000);
    expect(signals).toHaveLength(1);
    expect(signals[0]).toMatchObject({ names: ["Ana Teste", "Bruno Teste", "Bruno Teste"] });
    expect(currentParticipants(document, findTiles(document))).toHaveLength(3);
  });

  it("no máximo 100 nomes", () => {
    mount(document, grid(...Array.from({ length: 130 }, (_, i) => tile(String(i), `Pessoa ${i}`))));
    begin();
    expect(signals[0]).toMatchObject({ kind: "participants" });
    expect((signals[0] as Extract<SignalDraft, { kind: "participants" }>).names).toHaveLength(100);
  });
});

describe("quem está falando", () => {
  it("o maior bloco, quando destoa dos demais, vira speaking start e end ao trocar", async () => {
    mount(document, grid(tile("1", "Ana Teste"), tile("2", "Bruno Teste")));
    const [a, b] = [...document.querySelectorAll(".tile")];
    size(a!, 800, 600);
    size(b!, 200, 150);
    begin();
    expect(speech()).toEqual(["Ana Teste:start"]);

    size(a!, 200, 150);
    size(b!, 800, 600);
    await vi.advanceTimersByTimeAsync(500);
    expect(speech()).toEqual(["Ana Teste:start", "Ana Teste:end", "Bruno Teste:start"]);
  });

  it("na grade, com tamanhos parecidos, não há destaque", () => {
    mount(document, grid(tile("1", "Ana Teste"), tile("2", "Bruno Teste")));
    for (const el of document.querySelectorAll(".tile")) size(el, 400, 300);
    begin();
    expect(speech()).toEqual([]);
  });

  it("o indicador que troca de classe: o valor menos frequente é \"falando\", e start e end saem na hora", async () => {
    mount(document, grid(tile("1", "Ana Teste"), tile("2", "Bruno Teste")));
    for (const el of document.querySelectorAll(".tile")) size(el, 400, 300);
    let clock = 0;
    begin(true, () => clock);
    const indicator = document.querySelector(".tile .ind")!;

    for (const [at, className] of [[1000, "ind loud"], [1500, "ind quiet"], [3000, "ind loud"], [3400, "ind quiet"]] as const) {
      clock = at;
      indicator.className = className;
      await microtasks();
    }
    expect(signals.filter((s) => s.kind === "speaking")).toEqual([
      { kind: "speaking", name: "Ana Teste", state: "start", observedAt: 3000 },
      { kind: "speaking", name: "Ana Teste", state: "end", observedAt: 3400 },
    ]);
  });

  it("com menos de três trocas ainda não sabe qual valor é o raro e não emite", async () => {
    mount(document, grid(tile("1", "Ana Teste")));
    for (const el of document.querySelectorAll(".tile")) size(el, 400, 300);
    let clock = 0;
    begin(true, () => clock);
    clock = 1000;
    document.querySelector(".ind")!.className = "ind loud";
    await microtasks();
    clock = 1500;
    document.querySelector(".ind")!.className = "ind quiet";
    await microtasks();
    expect(speech()).toEqual([]);
  });

  it("duas estratégias que concordam mandam um start só, e o end só quando a última desliga", () => {
    const out: string[] = [];
    const tracker = new SpeakingTracker((name, state) => out.push(`${name}:${state}`));
    tracker.set("Ana Teste", "featured", true);
    tracker.set("Ana Teste", "indicator:div:1", true);
    tracker.set("Ana Teste", "featured", false);
    expect(out).toEqual(["Ana Teste:start"]);
    tracker.set("Ana Teste", "indicator:div:1", false);
    tracker.set("Ana Teste", "featured", false); // já desligada: nada
    expect(out).toEqual(["Ana Teste:start", "Ana Teste:end"]);
  });
});

describe("parada", () => {
  it("depois de parar, nada mais é emitido nem fica agendado", async () => {
    mount(document, captions());
    begin();
    document.querySelector('[role="region"]')!.innerHTML = captions({ name: "Ana Teste", text: "Oi" }).replace(/^<div[^>]*>|<\/div>$/gu, "");
    await microtasks();
    stop?.();
    await vi.advanceTimersByTimeAsync(5000);
    expect(captionsEmitted()).toHaveLength(0);
    expect(vi.getTimerCount()).toBe(0);
  });

  it("sem os seletores (página que o adaptador não entende), não emite nada e não quebra", async () => {
    mount(document, `<div><p>Qualquer outra coisa</p></div>`);
    begin();
    await vi.advanceTimersByTimeAsync(10_000);
    expect(signals).toEqual([]);
  });
});
