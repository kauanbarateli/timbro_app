import { describe, expect, it, vi } from "vitest";

import { startShell, type NamesObserver } from "../src/content/shell";
import type { FromContent } from "../src/messages";

const URL_ = "https://meet.google.com/abc-defg-hij";

const observer = (): NamesObserver => ({ start: vi.fn(), stop: vi.fn(), setCollect: vi.fn() });

describe("script de conteúdo", () => {
  it("avisa o background que acordou, com a URL e dizendo que ainda não há observador de nomes", () => {
    const sent: FromContent[] = [];
    startShell({ url: URL_, send: (m) => sent.push(m) });
    expect(sent).toEqual([{ type: "content.ready", url: URL_, namesObserver: false }]);
  });

  it("sem observador, as ordens do background não leem nem enviam nada", () => {
    const sent: FromContent[] = [];
    const shell = startShell({ url: URL_, send: (m) => sent.push(m) });
    shell.handle({ type: "observe.start", collect: true, captionText: true });
    shell.handle({ type: "observe.collect", enabled: false });
    shell.handle({ type: "observe.stop" });
    expect(sent).toHaveLength(1);
  });

  it("com observador (ticket 13), repassa início, pausa e fim, e anuncia que ele existe", () => {
    const sent: FromContent[] = [];
    const obs = observer();
    const shell = startShell({ url: URL_, send: (m) => sent.push(m), observer: obs });
    expect(sent[0]).toMatchObject({ namesObserver: true });

    shell.handle({ type: "observe.start", collect: false, captionText: true });
    expect(obs.start).toHaveBeenCalledWith({ collect: false, captionText: true });
    shell.handle({ type: "observe.collect", enabled: true });
    expect(obs.setCollect).toHaveBeenCalledWith(true);
    shell.handle({ type: "observe.stop" });
    expect(obs.stop).toHaveBeenCalledOnce();
  });

  it("nenhum observador roda antes de observe.start", () => {
    const obs = observer();
    startShell({ url: URL_, send: () => undefined, observer: obs });
    expect(obs.start).not.toHaveBeenCalled();
  });
});
