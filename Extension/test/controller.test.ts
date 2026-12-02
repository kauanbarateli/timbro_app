import { describe, expect, it } from "vitest";

import { LinkController } from "../src/link/controller";
import { harness, IDS, MEET_URL, status, type Harness } from "./helpers";

const flush = () => new Promise<void>((resolve) => setTimeout(resolve, 0));
const TAB = { id: 7, url: MEET_URL, title: "Revisão de produto" };

async function boot(h: Harness = harness()) {
  const controller = new LinkController(h.deps);
  await controller.start();
  return { controller, h };
}

/** Controlador conectado, com o app no estado dado. */
async function connected(app: "idle" | "recording" | "paused" | "processing" = "recording", h: Harness = harness()) {
  const booted = await boot(h);
  h.port().receive(status(app));
  return booted;
}

/** Vincula a aba 7 e responde `link.ack`. */
async function linked(h: Harness = harness(), controller?: LinkController) {
  const ctl = controller ?? (await connected("recording", h)).controller;
  h.tabs.set(TAB.id, { url: TAB.url });
  const result = ctl.link(TAB);
  await flush();
  const request = h.port().last("link.request")!;
  h.port().receive({ v: 1, type: "link.ack", linkId: request.linkId, sessionId: IDS.session, collect: true, captionText: true });
  expect(await result).toEqual({ ok: true });
  return { controller: ctl, h, linkId: request.linkId as string };
}

describe("conexão com a ponte", () => {
  it("abre a porta com o hello e fica em 'Conectando' até o status do app", async () => {
    const { controller, h } = await boot();
    expect(h.port().posted).toEqual([{ v: 1, type: "hello", browser: "firefox", extensionVersion: "0.1.0" }]);
    expect(controller.snapshot(TAB.id).bridge).toBe("connecting");
    h.port().receive(status("recording"));
    expect(controller.snapshot(TAB.id)).toMatchObject({ bridge: "connected", app: "recording" });
  });

  it("connectNative que falha deixa a ponte indisponível, sem tentar de novo sozinha", async () => {
    const h = harness();
    h.connectError.value = "No such native application com.kauanbarateli.timbro";
    const { controller } = await boot(h);
    expect(controller.snapshot(TAB.id)).toMatchObject({ bridge: "unavailable", bridgeDetail: expect.stringContaining("No such native application") });
    h.clock.advance(120_000);
    expect(h.ports).toHaveLength(0);
  });

  it("porta que cai na hora com 'No such native application' também é ponte indisponível", async () => {
    const { controller, h } = await boot();
    h.port().drop("No such native application com.kauanbarateli.timbro");
    expect(controller.snapshot(TAB.id).bridge).toBe("unavailable");
    h.clock.advance(120_000);
    expect(h.ports).toHaveLength(1);
  });

  it("bridge.error app_closed mostra 'App fechado' e repete o hello até o app abrir", async () => {
    const { controller, h } = await boot();
    h.port().receive({ v: 1, type: "bridge.error", code: "app_closed" });
    expect(controller.snapshot(TAB.id).bridge).toBe("app_closed");
    const hellos = () => h.port().types().filter((t) => t === "hello").length;
    expect(hellos()).toBe(1);
    h.clock.advance(5_000);
    expect(hellos()).toBe(2);
    h.port().receive(status("recording"));
    expect(controller.snapshot(TAB.id).bridge).toBe("connected");
    h.clock.advance(20_000);
    expect(hellos()).toBe(2); // parou de insistir
  });

  it("sem resposta ao hello em 10 s, desiste da porta e mostra 'Desconectado'", async () => {
    const { controller, h } = await boot();
    h.clock.advance(10_000);
    expect(controller.snapshot(TAB.id)).toMatchObject({ bridge: "disconnected", bridgeDetail: "hello_timeout" });
    expect(h.port().closed).toBe(true);
  });

  it("porta que cai depois de conectada: 'Desconectado' e reconexão com espera crescente", async () => {
    const { controller, h } = await connected();
    h.port().drop();
    expect(controller.snapshot(TAB.id)).toMatchObject({ bridge: "disconnected", app: null });
    expect(h.ports).toHaveLength(1);
    h.clock.advance(1_000);
    expect(h.ports).toHaveLength(2);
    h.port().drop();
    h.clock.advance(1_999);
    expect(h.ports).toHaveLength(2);
    h.clock.advance(1);
    expect(h.ports).toHaveLength(3);
    h.port().receive(status("recording"));
    expect(controller.snapshot(TAB.id).bridge).toBe("connected");
    h.port().drop();
    h.clock.advance(1_000); // a espera voltou ao começo depois de conectar
    expect(h.ports).toHaveLength(4);
  });

  it("Reconectar abre uma porta nova na hora e zera a espera", async () => {
    const { controller, h } = await connected();
    h.port().drop();
    controller.reconnect();
    expect(h.ports).toHaveLength(2);
    expect(controller.snapshot(TAB.id).bridge).toBe("connecting");
  });

  it("Reconectar sobre uma ponte indisponível tenta de novo", async () => {
    const h = harness();
    h.connectError.value = "No such native application";
    const { controller } = await boot(h);
    h.connectError.value = null;
    controller.reconnect();
    h.port().receive(status("idle"));
    expect(controller.snapshot(TAB.id).bridge).toBe("connected");
  });

  it("ping a cada 25 s; sem pong em 10 s a porta é dada como morta", async () => {
    const { controller, h } = await connected();
    h.clock.advance(25_000);
    expect(h.port().types()).toContain("ping");
    h.port().receive({ v: 1, type: "pong" });
    h.clock.advance(10_000);
    expect(controller.snapshot(TAB.id).bridge).toBe("connected");
    h.clock.advance(15_000); // próximo ping
    expect(h.port().types().filter((t) => t === "ping")).toHaveLength(2);
    const quieta = h.port();
    h.clock.advance(10_000); // sem pong
    expect(quieta.closed).toBe(true);
    expect(controller.snapshot(TAB.id)).toMatchObject({ bridge: "disconnected", bridgeDetail: "pong_timeout" });
  });

  it("o status que o app empurra a cada mudança de estado chega ao popup sem reabri-lo (P11)", async () => {
    const { controller, h } = await connected("idle");
    expect(controller.snapshot(TAB.id).app).toBe("idle");
    h.port().receive(status("recording"));
    expect(controller.snapshot(TAB.id).app).toBe("recording");
    h.port().receive(status("paused"));
    expect(controller.snapshot(TAB.id).app).toBe("paused");
  });

  it("uma porta que já conversou e cai com erro de 'não encontrado' é queda, não ponte ausente", async () => {
    const { controller, h } = await connected();
    h.port().drop("No such native application com.kauanbarateli.timbro");
    expect(controller.snapshot(TAB.id).bridge).toBe("disconnected");
  });

  it("mensagens de uma porta antiga, depois do Reconectar, não mexem no estado", async () => {
    const { controller, h } = await connected("recording");
    const antiga = h.port();
    controller.reconnect();
    antiga.receive(status("idle"));
    expect(controller.snapshot(TAB.id)).toMatchObject({ bridge: "connecting", app: null });
    antiga.drop();
    expect(controller.snapshot(TAB.id).bridge).toBe("connecting");
  });

  it("ignora mensagens fora do contrato", async () => {
    const { controller, h } = await connected();
    h.port().receive({ v: 1, type: "novo.tipo" });
    h.port().receive("lixo");
    h.port().receive({ v: 2, type: "pong" });
    expect(controller.snapshot(TAB.id).bridge).toBe("connected");
  });

  it("notifica quem assina a cada mudança", async () => {
    const { controller, h } = await boot();
    let calls = 0;
    controller.onChange(() => calls++);
    h.port().receive(status("recording"));
    expect(calls).toBeGreaterThan(0);
  });
});

describe("vincular esta aba", () => {
  it("só depois do status: antes dele a resposta é 'bridge_not_ready' e nada é enviado", async () => {
    const { controller, h } = await boot();
    expect(await controller.link(TAB)).toEqual({ ok: false, reason: "bridge_not_ready" });
    expect(h.port().types()).toEqual(["hello"]);
  });

  it("recusa fora de uma reunião do Meet", async () => {
    const { controller } = await connected();
    expect(await controller.link({ id: 7, url: "https://meet.google.com/landing", title: "" })).toEqual({ ok: false, reason: "not_meet" });
  });

  it("confere a permissão do site antes de vincular", async () => {
    const { controller, h } = await connected();
    h.permission.value = false;
    expect(await controller.link(TAB)).toEqual({ ok: false, reason: "no_permission" });
    expect(h.port().types()).toEqual(["hello"]);
  });

  it("sem gravação (idle ou processing), responde 'no_session' sem incomodar o app", async () => {
    for (const app of ["idle", "processing"] as const) {
      const { controller, h } = await connected(app);
      expect(await controller.link(TAB), app).toEqual({ ok: false, reason: "no_session" });
      expect(h.port().types(), app).toEqual(["hello"]);
    }
  });

  it("envia link.request com o código, a aba e o título, e guarda o vínculo no link.ack", async () => {
    const { controller, h } = await connected();
    h.tabs.set(TAB.id, { url: TAB.url });
    const result = controller.link(TAB);
    await flush();
    const request = h.port().last("link.request")!;
    expect(request).toMatchObject({ v: 1, type: "link.request", tabId: 7, meetingCode: "abc-defg-hij", meetingTitle: "Revisão de produto", observedAt: h.clock.time });
    expect(request.linkId).toMatch(/^[0-9a-f-]{36}$/u);
    h.port().receive({ v: 1, type: "link.ack", linkId: request.linkId, sessionId: IDS.session, collect: true, captionText: false });
    expect(await result).toEqual({ ok: true });
    expect(controller.snapshot(7).link).toMatchObject({ tabId: 7, linkId: request.linkId, sessionId: IDS.session, collect: true, captionText: false, signalsSent: 0 });
    expect(h.badges.get(7)).toBe(true);
    expect(h.content).toContainEqual({ tabId: 7, message: { type: "observe.start", collect: true, captionText: false } });
  });

  it("com a gravação pausada o vínculo nasce com a coleta suspensa", async () => {
    const h = harness();
    const { controller } = await connected("paused", h);
    h.tabs.set(TAB.id, { url: TAB.url });
    const result = controller.link(TAB);
    await flush();
    h.port().receive({ v: 1, type: "link.ack", linkId: h.port().last("link.request")!.linkId, sessionId: IDS.session, collect: false, captionText: true });
    await result;
    expect(controller.snapshot(7).link?.collect).toBe(false);
  });

  it("link.reject no_session e version voltam como motivo e ficam no snapshot", async () => {
    for (const reason of ["no_session", "version"] as const) {
      const { controller, h } = await connected();
      const result = controller.link(TAB);
      await flush();
      h.port().receive({ v: 1, type: "link.reject", linkId: h.port().last("link.request")!.linkId, reason });
      expect(await result).toEqual({ ok: false, reason });
      expect(controller.snapshot(7)).toMatchObject({ link: null, lastFailure: reason });
    }
  });

  it("sem link.ack em 8 s, 'timeout'", async () => {
    const { controller, h } = await connected();
    const result = controller.link(TAB);
    await flush();
    h.clock.advance(8_000);
    expect(await result).toEqual({ ok: false, reason: "timeout" });
  });

  it("app_closed durante o pedido derruba o pedido", async () => {
    const { controller, h } = await connected();
    const result = controller.link(TAB);
    await flush();
    h.port().receive({ v: 1, type: "bridge.error", code: "app_closed" });
    expect(await result).toEqual({ ok: false, reason: "app_closed" });
  });

  it("a porta cair durante o pedido derruba o pedido", async () => {
    const { controller, h } = await connected();
    const result = controller.link(TAB);
    await flush();
    h.port().drop();
    expect(await result).toEqual({ ok: false, reason: "disconnected" });
  });

  it("vincular de novo a aba já vinculada não abre outro vínculo", async () => {
    const { controller, h, linkId } = await linked();
    expect(await controller.link(TAB)).toEqual({ ok: true });
    expect(h.port().types().filter((t) => t === "link.request")).toHaveLength(1);
    expect(controller.snapshot(7).link?.linkId).toBe(linkId);
  });

  it("vincular outra aba substitui o vínculo anterior (um vínculo por vez)", async () => {
    const { controller, h } = await linked();
    h.tabs.set(8, { url: "https://meet.google.com/xyz-wxyz-abc" });
    const result = controller.link({ id: 8, url: "https://meet.google.com/xyz-wxyz-abc", title: "Outra" });
    await flush();
    const request = h.port().last("link.request")!;
    h.port().receive({ v: 1, type: "link.ack", linkId: request.linkId, sessionId: IDS.session, collect: true, captionText: true });
    await result;
    expect(controller.snapshot(7).link).toBeNull();
    expect(controller.snapshot(8).link?.linkId).toBe(request.linkId);
    expect(h.badges.get(7)).toBe(false);
    expect(h.badges.get(8)).toBe(true);
    expect(h.content).toContainEqual({ tabId: 7, message: { type: "observe.stop" } });
  });
});

describe("o que o app manda depois do vínculo", () => {
  it("collect liga e desliga a coleta e avisa a aba", async () => {
    const { controller, h, linkId } = await linked();
    h.port().receive({ v: 1, type: "collect", linkId, enabled: false });
    expect(controller.snapshot(7).link?.collect).toBe(false);
    expect(h.content).toContainEqual({ tabId: 7, message: { type: "observe.collect", enabled: false } });
    h.port().receive({ v: 1, type: "collect", linkId, enabled: true });
    expect(controller.snapshot(7).link?.collect).toBe(true);
  });

  it("collect de outro vínculo é ignorado", async () => {
    const { controller, h } = await linked();
    h.port().receive({ v: 1, type: "collect", linkId: IDS.otherLink, enabled: false });
    expect(controller.snapshot(7).link?.collect).toBe(true);
  });

  it("link.revoked por fim de sessão ou por outro vínculo encerra e apaga o selo", async () => {
    for (const reason of ["session_ended", "relinked_elsewhere"] as const) {
      const { controller, h, linkId } = await linked();
      h.port().receive({ v: 1, type: "link.revoked", linkId, reason });
      expect(controller.snapshot(7).link, reason).toBeNull();
      expect(h.badges.get(7), reason).toBe(false);
      expect(h.content).toContainEqual({ tabId: 7, message: { type: "observe.stop" } });
    }
  });

  it("mostra 'vinculada em outra aba' quando o app tem um vínculo que não é desta aba", async () => {
    const { controller, h } = await connected();
    h.port().receive(status("recording", IDS.session, IDS.otherLink));
    expect(controller.snapshot(7).linkedElsewhere).toBe(true);
  });

  it("a aba vinculada não se vê como 'em outra aba'", async () => {
    const { controller, h, linkId } = await linked();
    h.port().receive(status("recording", IDS.session, linkId));
    expect(controller.snapshot(7).linkedElsewhere).toBe(false);
  });
});

describe("desvincular, fechar e navegar", () => {
  it("Desvincular envia link.close user, apaga o selo e para a aba", async () => {
    const { controller, h, linkId } = await linked();
    controller.unlink(7);
    expect(h.port().last("link.close")).toEqual({ v: 1, type: "link.close", linkId, reason: "user" });
    expect(controller.snapshot(7).link).toBeNull();
    expect(h.badges.get(7)).toBe(false);
    expect(h.content).toContainEqual({ tabId: 7, message: { type: "observe.stop" } });
  });

  it("depois de Desvincular a aba volta a 'Pronto', não a 'Vinculada em outra aba', mesmo antes do status seguinte do app", async () => {
    const { controller } = await linked();
    controller.unlink(7);
    expect(controller.snapshot(7).linkedElsewhere).toBe(false);
  });

  it("link.revoked do app: a aba volta a 'Pronto' sem esperar outro status", async () => {
    const { controller, h, linkId } = await linked();
    h.port().receive({ v: 1, type: "link.revoked", linkId, reason: "session_ended" });
    expect(controller.snapshot(7)).toMatchObject({ link: null, linkedElsewhere: false });
  });

  it("fechar a aba envia link.close tab_closed", async () => {
    const { controller, h, linkId } = await linked();
    controller.tabRemoved(7);
    expect(h.port().last("link.close")).toEqual({ v: 1, type: "link.close", linkId, reason: "tab_closed" });
    expect(controller.snapshot(7).link).toBeNull();
  });

  it("navegar para outra reunião ou sair do Meet envia link.close navigated", async () => {
    for (const url of ["https://meet.google.com/xyz-wxyz-abc", "https://example.com/", "https://meet.google.com/landing"]) {
      const { controller, h, linkId } = await linked();
      controller.tabNavigated(7, url);
      expect(h.port().last("link.close"), url).toEqual({ v: 1, type: "link.close", linkId, reason: "navigated" });
      expect(controller.snapshot(7).link, url).toBeNull();
    }
  });

  it("uma aba que o Firefox não deixa ler mais (saiu do Meet) conta como navegação", async () => {
    const { controller, h, linkId } = await linked();
    expect(controller.isLinked(7)).toBe(true);
    controller.tabNavigated(7, "");
    expect(h.port().last("link.close")).toEqual({ v: 1, type: "link.close", linkId, reason: "navigated" });
    expect(controller.isLinked(7)).toBe(false);
  });

  it("recarregar a mesma reunião mantém o vínculo, e o script da aba retoma sem novo clique", async () => {
    const { controller, h, linkId } = await linked();
    h.content.length = 0;
    controller.tabNavigated(7, `${MEET_URL}?authuser=1`); // a recarga passa pela mesma reunião
    expect(controller.snapshot(7).link?.linkId).toBe(linkId);
    expect(h.port().types()).not.toContain("link.close");
    controller.contentReady(7, { url: MEET_URL, namesObserver: false });
    expect(h.content).toContainEqual({ tabId: 7, message: { type: "observe.start", collect: true, captionText: true } });
  });

  it("o Firefox apaga o selo da aba quando ela carrega de novo: o script de conteúdo faz o controlador pô-lo de volta", async () => {
    const { controller, h } = await linked();
    h.badges.set(7, false); // o navegador zerou o selo na recarga
    controller.contentReady(7, { url: MEET_URL, namesObserver: false });
    expect(h.badges.get(7)).toBe(true);
  });

  it("o script de uma aba sem vínculo não recebe ordem nenhuma", async () => {
    const { controller, h } = await connected();
    controller.contentReady(9, { url: MEET_URL, namesObserver: false });
    expect(h.content).toEqual([]);
  });

  it("sem a ponte, fechar a aba ainda apaga o vínculo localmente", async () => {
    const { controller, h } = await linked();
    h.port().drop();
    controller.tabRemoved(7);
    expect(controller.snapshot(7).link).toBeNull();
    expect(h.badges.get(7)).toBe(false);
  });
});

describe("retomada depois de reiniciar o background ou reconectar", () => {
  async function restarted(app: Parameters<typeof status>[0], sessionId: string | null, appLinkId: string | null | "same") {
    const first = await linked();
    await flush();
    const h2 = harness({ storage: first.h.storage.value });
    h2.tabs.set(7, { url: MEET_URL });
    const { controller } = await boot(h2);
    await flush();
    h2.port().receive(status(app, sessionId, appLinkId === "same" ? first.linkId : appLinkId));
    return { controller, h: h2, linkId: first.linkId };
  }

  it("guarda o vínculo por aba e o devolve depois de reiniciar", async () => {
    const first = await linked();
    await flush();
    expect(first.h.storage.value?.links["7"]).toMatchObject({ linkId: first.linkId, meetingCode: "abc-defg-hij", sessionId: IDS.session });
  });

  it("mesma sessão e o app ainda tem o vínculo: retoma sem novo clique", async () => {
    const { controller, h, linkId } = await restarted("recording", IDS.session, "same");
    expect(controller.snapshot(7).link?.linkId).toBe(linkId);
    expect(h.port().types()).toEqual(["hello"]); // nada de link.request
    expect(h.badges.get(7)).toBe(true);
    controller.contentReady(7, { url: MEET_URL, namesObserver: false });
    expect(h.content).toContainEqual({ tabId: 7, message: { type: "observe.start", collect: true, captionText: true } });
  });

  it("mesma sessão pausada: retoma com a coleta suspensa", async () => {
    const { controller } = await restarted("paused", IDS.session, "same");
    expect(controller.snapshot(7).link?.collect).toBe(false);
  });

  it("mesma sessão e o app perdeu o vínculo: repete o link.request com o mesmo linkId", async () => {
    const { controller, h, linkId } = await restarted("recording", IDS.session, null);
    expect(h.port().last("link.request")).toMatchObject({ linkId, tabId: 7, meetingCode: "abc-defg-hij" });
    h.port().receive({ v: 1, type: "link.ack", linkId, sessionId: IDS.session, collect: true, captionText: true });
    expect(controller.snapshot(7).link).toMatchObject({ linkId, signalsSent: 0 });
    expect(h.content).toContainEqual({ tabId: 7, message: { type: "observe.start", collect: true, captionText: true } });
  });

  it("outra sessão: o vínculo acabou com a sessão e a pessoa vincula de novo", async () => {
    const { controller, h } = await restarted("recording", IDS.otherSession, null);
    expect(controller.snapshot(7).link).toBeNull();
    expect(h.port().types()).toEqual(["hello"]);
  });

  it("gravação encerrada (idle ou processing): o vínculo é apagado", async () => {
    for (const app of ["idle", "processing"] as const) {
      const { controller } = await restarted(app, app === "idle" ? null : IDS.session, null);
      expect(controller.snapshot(7).link, app).toBeNull();
    }
  });

  it("o app agora tem outro vínculo: o desta aba acabou", async () => {
    const { controller } = await restarted("recording", IDS.session, IDS.otherLink);
    expect(controller.snapshot(7).link).toBeNull();
    expect(controller.snapshot(7).linkedElsewhere).toBe(true);
  });

  it("o app recusa a retomada: o vínculo é apagado em silêncio", async () => {
    const { controller, h, linkId } = await restarted("recording", IDS.session, null);
    h.port().receive({ v: 1, type: "link.reject", linkId, reason: "no_session" });
    expect(controller.snapshot(7).link).toBeNull();
  });

  it("aba que fechou ou navegou enquanto o background dormia: apaga e avisa o app com link.close", async () => {
    const first = await linked();
    await flush();
    for (const [url, reason] of [[null, "tab_closed"], ["https://meet.google.com/xyz-wxyz-abc", "navigated"]] as const) {
      const h2 = harness({ storage: first.h.storage.value });
      if (url) h2.tabs.set(7, { url });
      const { controller } = await boot(h2);
      await flush();
      h2.port().receive(status("recording", IDS.session, first.linkId));
      expect(controller.snapshot(7).link, reason).toBeNull();
      expect(h2.port().last("link.close"), reason).toEqual({ v: 1, type: "link.close", linkId: first.linkId, reason });
    }
  });

  it("reconectar a porta do mesmo background retoma da mesma forma", async () => {
    const { controller, h, linkId } = await linked();
    h.port().drop();
    expect(controller.snapshot(7).link?.linkId).toBe(linkId);
    h.clock.advance(1_000);
    h.port().receive(status("recording", IDS.session, null));
    expect(h.port().last("link.request")).toMatchObject({ linkId });
  });
});

describe("sinais de nome (contrato para o ticket 13)", () => {
  it("só envia com vínculo, coleta ligada e ponte conectada; numera de forma crescente e conta", async () => {
    const { controller, h, linkId } = await linked();
    const at = h.clock.time;
    expect(controller.sendSignal(7, { kind: "speaking", name: " Ana ", state: "start", observedAt: at })).toBe(true);
    expect(controller.sendSignal(7, { kind: "caption", name: "Ana", text: "oi", observedAt: at })).toBe(true);
    const signals = h.port().posted.filter((m) => m.type === "signal");
    expect(signals.map((s) => s.seq)).toEqual([1, 2]);
    expect(signals[0]).toMatchObject({ linkId, sessionId: IDS.session, name: "Ana" });
    expect(controller.snapshot(7).link).toMatchObject({ signalsSent: 2, lastNameSignalAt: h.clock.time });

    h.port().receive({ v: 1, type: "collect", linkId, enabled: false });
    expect(controller.sendSignal(7, { kind: "speaking", name: "Ana", state: "end", observedAt: at })).toBe(false);
    expect(controller.sendSignal(9, { kind: "speaking", name: "Ana", state: "end", observedAt: at })).toBe(false);
  });

  it("participants conta, mas não conta como sinal de nome", async () => {
    const { controller, h } = await linked();
    h.clock.advance(5_000);
    controller.sendSignal(7, { kind: "participants", names: ["Ana", "\u0007", "Bernardo"], observedAt: h.clock.time });
    expect(h.port().last("signal")).toMatchObject({ names: ["Ana", "Bernardo"] });
    expect(controller.snapshot(7).link).toMatchObject({ signalsSent: 1, lastNameSignalAt: null });
  });

  it("nome inválido não vai ao app", async () => {
    const { controller, h } = await linked();
    expect(controller.sendSignal(7, { kind: "speaking", name: "   ", state: "start", observedAt: 1 })).toBe(false);
    expect(h.port().types()).not.toContain("signal");
  });

  it("depois de reiniciar o background a numeração continua acima da anterior", async () => {
    const first = await linked();
    for (let i = 0; i < 3; i++) first.controller.sendSignal(7, { kind: "speaking", name: "Ana", state: "start", observedAt: 1 });
    await flush();
    const h2 = harness({ storage: first.h.storage.value });
    h2.tabs.set(7, { url: MEET_URL });
    const { controller } = await boot(h2);
    await flush();
    h2.port().receive(status("recording", IDS.session, first.linkId));
    controller.sendSignal(7, { kind: "speaking", name: "Ana", state: "start", observedAt: 1 });
    expect(h2.port().last("signal")!.seq as number).toBeGreaterThan(3);
  });
});

describe("snapshot para o popup", () => {
  it("só espera sinal de nomes quando o observador da aba diz que está rodando", async () => {
    const { controller } = await linked();
    expect(controller.snapshot(7).namesObserver).toBe(false);
    controller.contentReady(7, { url: MEET_URL, namesObserver: true });
    expect(controller.snapshot(7).namesObserver).toBe(true);
  });

  it("traz o relógio do background, para o gatilho dos 60 s", async () => {
    const { controller, h } = await linked();
    h.clock.advance(61_000);
    expect(controller.snapshot(7).now).toBe(h.clock.time);
  });
});
