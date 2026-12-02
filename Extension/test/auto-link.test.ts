// O vínculo automático (especificação, 8.5 e D8): a gravação com o Firefox como origem vale como consentimento.
import { describe, expect, it } from "vitest";

import { LinkController } from "../src/link/controller";
import { harness, IDS, MEET_URL, status, type Harness } from "./helpers";

const flush = () => new Promise<void>((resolve) => setTimeout(resolve, 0));
const OTHER_URL = "https://meet.google.com/xyz-wxyz-abc";
const THIRD_URL = "https://meet.google.com/qrs-tuvw-xyz";

/** `status` de gravação com o Firefox como origem, como o app o manda. */
const recording = (sessionId: string = IDS.session, linkId: string | null = null) => status("recording", sessionId, linkId, "firefox");
const paused = (sessionId: string = IDS.session, linkId: string | null = null) => status("paused", sessionId, linkId, "firefox");

async function boot(h: Harness = harness()) {
  const controller = new LinkController(h.deps);
  await controller.start();
  return { controller, h };
}

/** Uma reunião aberta na aba 7 e o controlador de pé, ainda sem `status`. */
async function oneMeeting(h: Harness = harness()) {
  h.tabs.set(7, { url: MEET_URL, title: "Revisão de produto" });
  return boot(h);
}

const requests = (h: Harness) => h.port().posted.filter((m) => m.type === "link.request");

/** O app aceita o último pedido enviado. */
function accept(h: Harness, sessionId: string = IDS.session) {
  const linkId = h.port().last("link.request")!.linkId as string;
  h.port().receive({ v: 1, type: "link.ack", linkId, sessionId, collect: true, captionText: true });
  return linkId;
}

/** Vincula a aba 7 sozinho, pelo `status`. */
async function autoLinked(h: Harness = harness()) {
  const booted = await oneMeeting(h);
  h.port().receive(recording());
  await flush();
  const linkId = accept(h);
  await flush();
  return { ...booted, linkId };
}

describe("vínculo automático quando a gravação começa", () => {
  it("uma aba de reunião: o status 'recording' com o Firefox como origem vincula sozinho", async () => {
    const { controller, h } = await oneMeeting();
    h.port().receive(status("idle"));
    await flush();
    expect(requests(h)).toEqual([]);

    h.port().receive(recording());
    await flush();
    expect(requests(h)).toEqual([expect.objectContaining({ tabId: 7, meetingCode: "abc-defg-hij", meetingTitle: "Revisão de produto" })]);

    const linkId = accept(h);
    expect(controller.snapshot(7).link).toMatchObject({ tabId: 7, linkId, collect: true });
    expect(h.badges.get(7)).toBe(true);
    expect(h.content).toContainEqual({ tabId: 7, message: { type: "observe.start", collect: true, captionText: true } });
  });

  it("a extensão que conecta com a gravação já em curso também vincula", async () => {
    const { h } = await oneMeeting();
    h.port().receive(recording());
    await flush();
    expect(requests(h)).toHaveLength(1);
  });

  it("sem o Firefox como origem (só microfone, outro app, outro navegador) não vincula", async () => {
    for (const source of [undefined, "chrome", "chromium"]) {
      const { controller, h } = await oneMeeting();
      h.port().receive(status("recording", IDS.session, null, source));
      await flush();
      expect(requests(h), String(source)).toEqual([]);
      expect(controller.snapshot(7), String(source)).toMatchObject({ link: null, app: "recording" });
    }
  });

  it("com a gravação pausada espera: vincula quando volta a gravar", async () => {
    const { h } = await oneMeeting();
    h.port().receive(paused());
    await flush();
    expect(requests(h)).toEqual([]);
    h.port().receive(recording());
    await flush();
    expect(requests(h)).toHaveLength(1);
  });

  it("só conta aba numa reunião: tela de entrada, outro site e aba descarregada ficam de fora", async () => {
    const h = harness();
    h.tabs.set(1, { url: "https://meet.google.com/landing", audible: true });
    h.tabs.set(2, { url: "https://example.com/", audible: true });
    h.tabs.set(3, { url: OTHER_URL, discarded: true });
    h.tabs.set(7, { url: MEET_URL });
    await boot(h);
    h.port().receive(recording());
    await flush();
    expect(requests(h)).toEqual([expect.objectContaining({ tabId: 7 })]);
  });

  it("duas abas, uma tocando som: vincula a que toca", async () => {
    const h = harness();
    h.tabs.set(7, { url: MEET_URL });
    h.tabs.set(8, { url: OTHER_URL, audible: true });
    await boot(h);
    h.port().receive(recording());
    await flush();
    expect(requests(h)).toEqual([expect.objectContaining({ tabId: 8, meetingCode: "xyz-wxyz-abc" })]);
  });

  it("duas abas sem som: não vincula, e o popup segue pedindo o clique", async () => {
    const h = harness();
    h.tabs.set(7, { url: MEET_URL });
    h.tabs.set(8, { url: OTHER_URL });
    const { controller } = await boot(h);
    h.port().receive(recording());
    await flush();
    expect(requests(h)).toEqual([]);
    expect(controller.snapshot(7)).toMatchObject({ app: "recording", link: null, linkedElsewhere: false, lastFailure: null });
  });

  it("duas abas tocando som: também não há como decidir", async () => {
    const h = harness();
    h.tabs.set(7, { url: MEET_URL, audible: true });
    h.tabs.set(8, { url: OTHER_URL, audible: true });
    await boot(h);
    h.port().receive(recording());
    await flush();
    expect(requests(h)).toEqual([]);
  });

  it("duas abas sem som: quando uma começa a tocar, vincula essa", async () => {
    const h = harness();
    h.tabs.set(7, { url: MEET_URL });
    h.tabs.set(8, { url: OTHER_URL });
    const { controller } = await boot(h);
    h.port().receive(recording());
    await flush();
    h.tabs.set(8, { url: OTHER_URL, audible: true });
    await controller.tabChanged(OTHER_URL); // o background chama quando `audible` muda numa aba
    expect(requests(h)).toEqual([expect.objectContaining({ tabId: 8 })]);
  });

  it("a reunião aberta depois do começo da gravação é vinculada quando a página carrega", async () => {
    const h = harness();
    const { controller } = await boot(h);
    h.port().receive(recording());
    await flush();
    expect(requests(h)).toEqual([]);
    h.tabs.set(7, { url: MEET_URL });
    controller.contentReady(7, { url: MEET_URL, namesObserver: true });
    await flush();
    expect(requests(h)).toEqual([expect.objectContaining({ tabId: 7 })]);
    accept(h);
    expect(controller.snapshot(7).namesObserver).toBe(true);
  });

  it("gatilhos juntos fazem um pedido só", async () => {
    const { controller, h } = await oneMeeting();
    h.port().receive(recording());
    void controller.autoLink();
    controller.contentReady(7, { url: MEET_URL, namesObserver: true });
    await controller.autoLink();
    await flush();
    expect(requests(h)).toHaveLength(1);
  });

  it("o status que chega enquanto o pedido espera o link.ack não repete o pedido", async () => {
    const { controller, h } = await oneMeeting();
    h.port().receive(recording());
    await flush();
    h.port().receive(recording());
    await controller.autoLink();
    expect(requests(h)).toHaveLength(1);
  });

  it("o app já tem um vínculo (outro navegador): a extensão não toma", async () => {
    const { controller, h } = await oneMeeting();
    h.port().receive(recording(IDS.session, IDS.otherLink));
    await flush();
    expect(requests(h)).toEqual([]);
    expect(controller.snapshot(7).linkedElsewhere).toBe(true);
  });

  it("o app passou o vínculo para outra extensão: não toma de volta nesta sessão", async () => {
    const { controller, h, linkId } = await autoLinked();
    h.port().receive({ v: 1, type: "link.revoked", linkId, reason: "relinked_elsewhere" });
    h.port().receive(paused());
    h.port().receive(recording());
    await controller.autoLink();
    expect(requests(h)).toHaveLength(1);
  });

  it("sem a permissão do site, não pede nada: o clique no popup é que pede a permissão", async () => {
    const { h } = await oneMeeting();
    h.permission.value = false;
    h.port().receive(recording());
    await flush();
    expect(requests(h)).toEqual([]);
  });

  it("recusado pelo app, não insiste sozinho", async () => {
    const { controller, h } = await oneMeeting();
    h.port().receive(recording());
    await flush();
    h.port().receive({ v: 1, type: "link.reject", linkId: h.port().last("link.request")!.linkId, reason: "version" });
    await flush();
    expect(requests(h)).toHaveLength(1);
    expect(controller.snapshot(7)).toMatchObject({ link: null, lastFailure: "version" });
  });
});

describe("preferência 'Vincular automaticamente'", () => {
  it("vem ligada para quem nunca mexeu", async () => {
    const { controller } = await oneMeeting();
    expect(controller.snapshot(7).autoLink).toBe(true);
  });

  it("desligada, não vincula; o clique continua valendo", async () => {
    const { controller, h } = await oneMeeting(harness({ autoLink: false }));
    h.port().receive(recording());
    await controller.autoLink();
    controller.contentReady(7, { url: MEET_URL, namesObserver: true });
    await flush();
    expect(requests(h)).toEqual([]);
    expect(controller.snapshot(7).autoLink).toBe(false);

    const result = controller.link({ id: 7, url: MEET_URL });
    await flush();
    accept(h);
    expect(await result).toEqual({ ok: true });
  });

  it("é guardada, e ligá-la durante a gravação vincula na hora", async () => {
    const { controller, h } = await oneMeeting();
    await controller.setAutoLink(false);
    expect(h.autoLinkStored.value).toBe(false);
    h.port().receive(recording());
    await flush();
    expect(requests(h)).toEqual([]);

    await controller.setAutoLink(true);
    await flush();
    expect(h.autoLinkStored.value).toBe(true);
    expect(requests(h)).toHaveLength(1);
  });

  it("desligá-la não desfaz o vínculo que já existe", async () => {
    const { controller, h } = await autoLinked();
    await controller.setAutoLink(false);
    expect(controller.snapshot(7).link).not.toBeNull();
    expect(h.port().types()).not.toContain("link.close");
  });
});

describe("desvincular à mão durante a gravação", () => {
  it("não revincula sozinho na mesma sessão, venha o gatilho que vier", async () => {
    const { controller, h } = await autoLinked();
    controller.unlink(7);
    h.port().receive(recording());
    h.port().receive(paused());
    h.port().receive(recording());
    controller.contentReady(7, { url: MEET_URL, namesObserver: true });
    await controller.autoLink();
    await controller.setAutoLink(false);
    await controller.setAutoLink(true);
    await flush();
    expect(requests(h)).toHaveLength(1);
    expect(controller.snapshot(7)).toMatchObject({ link: null, linkedElsewhere: false });
  });

  it("vale também depois de o background reiniciar", async () => {
    const first = await autoLinked();
    first.controller.unlink(7);
    await flush();
    const h = harness({ storage: first.h.storage.value });
    await oneMeeting(h);
    h.port().receive(recording());
    await flush();
    expect(requests(h)).toEqual([]);
  });

  it("a sessão seguinte volta a vincular sozinha", async () => {
    const { controller, h } = await autoLinked();
    controller.unlink(7);
    h.port().receive(status("processing", IDS.session));
    h.port().receive(status("idle", null));
    h.port().receive(recording(IDS.otherSession));
    await flush();
    expect(requests(h)).toHaveLength(2);
  });

  it("quem clica em Vincular de novo volta a ter o automático na mesma sessão", async () => {
    const { controller, h } = await autoLinked();
    controller.unlink(7);
    const result = controller.link({ id: 7, url: MEET_URL });
    await flush();
    accept(h);
    await result;
    h.tabs.delete(7);
    controller.tabRemoved(7);
    h.tabs.set(9, { url: MEET_URL });
    controller.contentReady(9, { url: MEET_URL, namesObserver: true });
    await flush();
    expect(h.port().last("link.request")).toMatchObject({ tabId: 9 });
    expect(requests(h)).toHaveLength(3);
  });
});

describe("recarga, navegação e fechamento seguem o contrato", () => {
  it("recarregar a aba vinculada retoma o mesmo vínculo, sem pedido novo", async () => {
    const { controller, h, linkId } = await autoLinked();
    h.content.length = 0;
    controller.tabNavigated(7, MEET_URL);
    controller.contentReady(7, { url: MEET_URL, namesObserver: true });
    await controller.autoLink();
    expect(requests(h)).toHaveLength(1);
    expect(controller.snapshot(7).link?.linkId).toBe(linkId);
    expect(h.content).toContainEqual({ tabId: 7, message: { type: "observe.start", collect: true, captionText: true } });
  });

  it("a aba vinculada que muda de reunião envia link.close e vincula a nova", async () => {
    const { controller, h, linkId } = await autoLinked();
    h.tabs.set(7, { url: THIRD_URL });
    controller.tabNavigated(7, THIRD_URL);
    await controller.tabChanged(THIRD_URL);
    expect(h.port().last("link.close")).toEqual({ v: 1, type: "link.close", linkId, reason: "navigated" });
    expect(h.port().last("link.request")).toMatchObject({ tabId: 7, meetingCode: "qrs-tuvw-xyz" });
  });

  it("sair da reunião na aba vinculada não pula para outra reunião aberta", async () => {
    const { controller, h, linkId } = await autoLinked();
    h.tabs.set(8, { url: OTHER_URL });
    for (const url of ["https://meet.google.com/landing", "https://example.com/"]) {
      h.tabs.set(7, { url });
      controller.tabNavigated(7, url);
      await controller.tabChanged(url);
      controller.contentReady(7, { url, namesObserver: true });
    }
    await flush();
    expect(h.port().last("link.close")).toEqual({ v: 1, type: "link.close", linkId, reason: "navigated" });
    expect(requests(h)).toHaveLength(1);
  });

  it("fechar a aba vinculada só envia link.close: o fechamento não é gatilho", async () => {
    const { controller, h, linkId } = await autoLinked();
    h.tabs.delete(7);
    h.tabs.set(8, { url: OTHER_URL });
    controller.tabRemoved(7);
    await flush();
    expect(h.port().last("link.close")).toEqual({ v: 1, type: "link.close", linkId, reason: "tab_closed" });
    expect(requests(h)).toHaveLength(1);
  });

  it("a porta que cai e volta retoma o vínculo com o mesmo linkId, sem criar outro", async () => {
    const { h, linkId } = await autoLinked();
    h.port().drop();
    h.clock.advance(1_000);
    h.port().receive(recording());
    await flush();
    expect(requests(h)).toEqual([expect.objectContaining({ linkId })]);
  });
});
