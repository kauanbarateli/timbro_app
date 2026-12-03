import { describe, expect, it } from "vitest";

import {
  clipCaptionText,
  hello,
  linkClose,
  linkRequest,
  normalizeName,
  parseFromApp,
  ping,
  signal,
  type SignalDraft,
} from "../src/protocol/messages";
import {
  fixtureJSON,
  fixtureText,
  messageFixtures,
  validateFromApp,
  validateFromExtension,
} from "./schema";

const context = {
  linkId: "6f1d2c3a-8b4e-4f5a-9c7d-0e1f2a3b4c5d",
  sessionId: "7f9c2e1a-3b4d-4c5e-9f60-1a2b3c4d5e6f",
  seq: 1,
};

describe("fixtures compartilhadas de Protocol/ · o harness", () => {
  const daExtensao = messageFixtures.filter((f) => f.direction === "extension_to_app");
  const doApp = messageFixtures.filter((f) => f.direction === "app_to_extension");

  it("cobre os dois sentidos", () => {
    expect(daExtensao.length).toBeGreaterThan(20);
    expect(doApp.length).toBeGreaterThan(10);
  });

  it.each(daExtensao.filter((f) => f.expect === "valid"))("esquema aceita $id", (fixture) => {
    const { ok, errors } = validateFromExtension(JSON.parse(fixtureText(fixture)));
    expect(ok, errors).toBe(true);
  });

  it.each(doApp.filter((f) => f.expect === "valid"))("esquema aceita $id", (fixture) => {
    const { ok, errors } = validateFromApp(JSON.parse(fixtureText(fixture)));
    expect(ok, errors).toBe(true);
  });
});

describe("mensagens da extensão seguem o contrato v1", () => {
  const time = 1764612345678;
  const cases: [string, object][] = [
    ["hello do Firefox", hello("0.1.0", "firefox")],
    ["hello do Chrome", hello("0.1.0", "chrome")],
    ["hello do Chromium", hello("0.1.0", "chromium")],
    ["link.request com título", linkRequest({ linkId: context.linkId, tabId: 42, meetingCode: "abc-defg-hij", meetingTitle: "Revisão de produto", observedAt: time })],
    ["link.request sem título", linkRequest({ linkId: context.linkId, tabId: 42, meetingCode: "abc-defg-hij", meetingTitle: "  ", observedAt: time })],
    ["link.close tab_closed", linkClose(context.linkId, "tab_closed")],
    ["link.close navigated", linkClose(context.linkId, "navigated")],
    ["link.close user", linkClose(context.linkId, "user")],
    ["ping", ping()],
    ["speaking", signal(context, { kind: "speaking", name: "Bernardo", state: "start", observedAt: time })],
    ["caption com texto", signal(context, { kind: "caption", name: "Bernardo", text: "Envio a primeira versão amanhã.", observedAt: time })],
    ["caption só com nome", signal(context, { kind: "caption", name: "Bernardo", observedAt: time })],
    ["participants", signal(context, { kind: "participants", names: ["Ana", "Bernardo"], observedAt: time })],
  ];

  it.each(cases)("%s passa no esquema", (_nome, message) => {
    const { ok, errors } = validateFromExtension(message);
    expect(ok, errors).toBe(true);
  });

  it("reproduz as fixtures válidas campo a campo", () => {
    const sameAs = (id: string, built: object) => expect(built, id).toEqual(fixtureJSON(id));
    const link = fixtureJSON("link-request") as { linkId: string; tabId: number; meetingCode: string; meetingTitle: string; observedAt: number };
    sameAs("hello-firefox", hello("0.1.0", "firefox"));
    sameAs("hello-chrome", hello("1.2.3", "chrome"));
    sameAs("link-request", linkRequest(link));
    sameAs("link-request-sem-titulo", linkRequest({ ...link, meetingTitle: undefined }));
    sameAs("link-close-user", linkClose(link.linkId, "user"));
    sameAs("link-close-navigated", linkClose(link.linkId, "navigated"));
    sameAs("link-close-tab-closed", linkClose(link.linkId, "tab_closed"));
    sameAs("ping", ping());
  });

  it("reproduz as fixtures de sinal", () => {
    for (const fixture of messageFixtures.filter((f) => f.direction === "extension_to_app" && f.expect === "valid" && f.id.startsWith("signal-"))) {
      const raw = fixtureJSON(fixture.id) as { linkId: string; sessionId: string; seq: number } & Record<string, unknown>;
      const { v: _v, type: _type, linkId, sessionId, seq, ...draft } = raw;
      expect(signal({ linkId, sessionId, seq }, draft as unknown as SignalDraft), fixture.id).toEqual(raw);
    }
  });

  it("o título da reunião é cortado em 200 caracteres", () => {
    const message = linkRequest({ linkId: context.linkId, tabId: 1, meetingCode: "abc-defg-hij", meetingTitle: "a".repeat(300), observedAt: time });
    expect([...(message.meetingTitle ?? "")]).toHaveLength(200);
    expect(validateFromExtension(message).ok).toBe(true);
  });

  it("o hello leva a versão que o manifesto declara", () => {
    expect(hello("1.2.3", "firefox").extensionVersion).toBe("1.2.3");
  });
});

describe("normalização de nomes e legendas no remetente", () => {
  it.each([
    ["  Ana  ", "Ana"],
    ["Ana\nMaria", "Ana Maria"],
    ["An\u0007a", "Ana"],
  ])("%j vira %j", (input, expected) => {
    expect(normalizeName(input)).toBe(expected);
  });

  it("recusa vazio, só controle e mais de 100 pontos de código; 100 emojis passam", () => {
    expect(normalizeName("")).toBeNull();
    expect(normalizeName("\u0007\u0007")).toBeNull();
    expect(normalizeName(undefined)).toBeNull();
    expect(normalizeName("a".repeat(101))).toBeNull();
    expect(normalizeName("🙂".repeat(100))).toBe("🙂".repeat(100));
    expect(normalizeName("🙂".repeat(101))).toBeNull();
  });

  it("normalizar o nome das fixtures inválidas de nome o leva ao que o esquema aceita", () => {
    const names = ["signal-nome-com-espaco-nas-pontas", "signal-nome-com-caractere-de-controle"].map(
      (id) => (fixtureJSON(id) as { name: string }).name,
    );
    for (const name of names) {
      const normalized = normalizeName(name);
      expect(normalized, JSON.stringify(name)).not.toBeNull();
      expect(validateFromExtension(signal(context, { kind: "speaking", name: normalized!, state: "start", observedAt: 1 })).ok).toBe(true);
    }
  });

  it("corta a legenda em 500 pontos de código sem partir um emoji", () => {
    expect(clipCaptionText("🙂".repeat(501))).toBe("🙂".repeat(500));
    expect(clipCaptionText("  oi  ")).toBe("oi");
  });
});

describe("mensagens do app: parseFromApp", () => {
  const fromApp = messageFixtures.filter((f) => f.direction === "app_to_extension");

  it.each(fromApp.filter((f) => f.expect === "valid"))("aceita $id e devolve o mesmo conteúdo", (fixture) => {
    const raw = JSON.parse(fixtureText(fixture)) as Record<string, unknown>;
    const parsed = parseFromApp(raw);
    expect(parsed, fixture.id).not.toBeNull();
    expect(parsed).toEqual(raw);
  });

  it.each(fromApp.filter((f) => f.expect === "invalid"))("recusa $id ($rule)", (fixture) => {
    expect(parseFromApp(JSON.parse(fixtureText(fixture)))).toBeNull();
  });

  it("os códigos de bridge.error da especificação 8.2 (P12) são aceitos, e outros não", () => {
    for (const code of ["app_closed", "frame_too_large", "bad_frame"]) {
      expect(parseFromApp({ v: 1, type: "bridge.error", code }), code).toEqual({ v: 1, type: "bridge.error", code });
    }
    expect(parseFromApp({ v: 1, type: "bridge.error", code: "socket_busy" })).toBeNull();
  });

  it("ignora o que não conhece, sem lançar", () => {
    for (const lixo of [null, 3, "oi", [], {}, { v: 1 }, { v: 2, type: "pong" }, { v: 1, type: "novo.tipo" }, { v: 1, type: "ping" }]) {
      expect(parseFromApp(lixo), JSON.stringify(lixo)).toBeNull();
    }
  });

  it("aceita campos a mais, para uma versão futura do app não derrubar a extensão", () => {
    expect(parseFromApp({ v: 1, type: "pong", extra: true })).toEqual({ v: 1, type: "pong" });
  });
});
