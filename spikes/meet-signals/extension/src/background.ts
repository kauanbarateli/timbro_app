// Background (página de eventos no Firefox MV3): dono da porta nativa e do vínculo.
//
// Para a prova, registra em `diag` tudo que ajuda a responder B7 (recarga), B8 (segundo plano) e B9
// (background ocioso): partida do background, abertura e queda da porta, visibilidade da aba.

import { HOST_NAME, diag, hello, linkClose, linkRequest, ping, signal, type CloseReason } from './contract';
import type { BridgeState, FromContent, FromPopup, LinkInfo, PopupSnapshot, ToContent } from './messages';
import { derivePopupView, meetingCodeOf } from './popup-state';

const EXTENSION_VERSION = browser.runtime.getManifest().version;
const PERSISTIR_A_CADA = 25;
/** Depois de uma suspensão o último seq gravado pode estar atrás do real. Pular evita que o app descarte sinais (regra 4). */
const SALTO_DE_SEQ_NA_RESTAURACAO = 100;

interface StoredLink extends LinkInfo {
  seq: number;
}

let port: browser.runtime.Port | null = null;
let bridge: BridgeState = 'idle';
let bridgeDetail: string | null = null;
let appStatus: PopupSnapshot['appStatus'] = null;
let lastReject: PopupSnapshot['lastReject'] = null;
let scenario = 'sem-cenario';
let heartbeat = false;
let heartbeatTimer: ReturnType<typeof setInterval> | undefined;
const links = new Map<number, StoredLink>();
const diagPendentes: Record<string, unknown>[] = [];
const aguardandoVinculo = new Map<string, (resultado: { ok: boolean; reason?: string }) => void>();
let aguardandoPorta: ((estado: BridgeState) => void) | null = null;
let aguardandoAmostra: ((caminho: string | null) => void) | null = null;

// ── persistência (storage.session sobrevive à suspensão do background) ─────────

async function persistir() {
  await browser.storage.session.set({ links: Object.fromEntries(links) });
}

const pronto = (async () => {
  const guardado = (await browser.storage.session.get('links')) as { links?: Record<string, StoredLink> };
  const local = (await browser.storage.local.get(['scenario', 'heartbeat'])) as { scenario?: string; heartbeat?: boolean };
  scenario = local.scenario ?? scenario;
  heartbeat = local.heartbeat ?? false;
  const restauradas = Object.values(guardado.links ?? {});
  for (const link of restauradas) {
    link.seq += SALTO_DE_SEQ_NA_RESTAURACAO;
    links.set(link.tabId, link);
  }
  registrar('bg.start', { restoredLinks: restauradas.length, version: EXTENSION_VERSION, heartbeat });
  atualizarBatimento();
  // Com vínculo restaurado, a porta volta sozinha: o vínculo vive no app, não na porta.
  if (links.size > 0) void conectar();
})();

// ── porta nativa ──────────────────────────────────────────────────────────────

function registrar(event: string, dados: Record<string, unknown> = {}) {
  const mensagem = diag(event, { ...dados, scenario });
  if (port && bridge === 'connected') port.postMessage(mensagem);
  else {
    diagPendentes.push(mensagem);
    if (diagPendentes.length > 200) diagPendentes.shift();
  }
}

function enviar(mensagem: object) {
  port?.postMessage(mensagem);
}

function conectar(): Promise<BridgeState> {
  if (port) return Promise.resolve(bridge);
  bridge = 'connecting';
  bridgeDetail = null;
  const resultado = new Promise<BridgeState>((resolver) => {
    aguardandoPorta = resolver;
    setTimeout(() => {
      if (aguardandoPorta === resolver) {
        aguardandoPorta = null;
        resolver(bridge);
      }
    }, 2000);
  });

  const nova = browser.runtime.connectNative(HOST_NAME);
  port = nova;
  nova.onMessage.addListener((bruta) => aoReceberDoHost(bruta as Record<string, unknown>));
  nova.onDisconnect.addListener((p) => {
    const erro = p.error?.message ?? browser.runtime.lastError?.message ?? null;
    if (port === nova) port = null;
    appStatus = null;
    // Sem manifesto registrado, o Firefox derruba a porta na hora com "No such native application".
    bridge = bridge === 'app_closed' ? 'app_closed' : erro && /no such native application|not found|permission/iu.test(erro) ? 'unavailable' : 'disconnected';
    bridgeDetail = erro;
    aguardandoPorta?.(bridge);
    aguardandoPorta = null;
    for (const resolver of aguardandoVinculo.values()) resolver({ ok: false, reason: bridge });
    aguardandoVinculo.clear();
    atualizarBatimento();
    void atualizarSelos();
    // Nada de reconexão automática aqui: o B9 precisa ver a queda. O popup oferece Reconectar.
  });
  enviar(hello(EXTENSION_VERSION));
  enviar(diag('port.open', { scenario }));
  enviar(diag('scenario', { scenario }));
  atualizarBatimento();
  return resultado;
}

function desconectar() {
  const antiga = port;
  port = null;
  antiga?.disconnect();
  bridge = 'idle';
  appStatus = null;
}

function aoReceberDoHost(msg: Record<string, unknown>) {
  const tipo = msg.type;
  if (tipo === 'bridge.error') {
    bridge = 'app_closed';
    bridgeDetail = String(msg.code ?? '');
    aguardandoPorta?.(bridge);
    aguardandoPorta = null;
    for (const resolver of aguardandoVinculo.values()) resolver({ ok: false, reason: 'app_closed' });
    aguardandoVinculo.clear();
    return;
  }
  if (bridge !== 'app_closed') bridge = 'connected';
  if (tipo === 'status') {
    appStatus = msg.app as PopupSnapshot['appStatus'];
    if (diagPendentes.length > 0 && bridge === 'connected') {
      for (const pendente of diagPendentes.splice(0)) enviar(pendente);
    }
    aguardandoPorta?.(bridge);
    aguardandoPorta = null;
  } else if (tipo === 'link.ack') {
    const link = [...links.values()].find((l) => l.linkId === msg.linkId);
    if (link) {
      link.sessionId = String(msg.sessionId);
      link.collect = msg.collect === true;
      link.captionText = msg.captionText === true;
      void persistir();
      void paraAba(link.tabId, { type: 'observe.start', captionText: link.captionText, collect: link.collect });
    }
    aguardandoVinculo.get(String(msg.linkId))?.({ ok: true });
    aguardandoVinculo.delete(String(msg.linkId));
    lastReject = null;
    void atualizarSelos();
  } else if (tipo === 'link.reject') {
    lastReject = msg.reason === 'version' ? 'version' : 'no_session';
    const linkId = typeof msg.linkId === 'string' ? msg.linkId : null;
    for (const [tabId, link] of links) if (link.linkId === linkId) links.delete(tabId);
    if (linkId) {
      aguardandoVinculo.get(linkId)?.({ ok: false, reason: String(msg.reason) });
      aguardandoVinculo.delete(linkId);
    }
    void persistir();
  } else if (tipo === 'collect') {
    const link = [...links.values()].find((l) => l.linkId === msg.linkId);
    if (link) {
      link.collect = msg.enabled === true;
      void persistir();
      void paraAba(link.tabId, { type: 'observe.collect', enabled: link.collect });
    }
  } else if (tipo === 'link.revoked') {
    for (const [tabId, link] of links) {
      if (link.linkId !== msg.linkId) continue;
      links.delete(tabId);
      void paraAba(tabId, { type: 'observe.stop' });
    }
    void persistir();
    void atualizarSelos();
  } else if (tipo === 'diag.ack') {
    aguardandoAmostra?.(typeof msg.path === 'string' ? msg.path : null);
    aguardandoAmostra = null;
  }
}

function atualizarBatimento() {
  clearInterval(heartbeatTimer);
  heartbeatTimer = undefined;
  if (heartbeat && port) heartbeatTimer = setInterval(() => enviar(ping()), 25_000);
}

// ── abas ──────────────────────────────────────────────────────────────────────

const paraAba = (tabId: number, mensagem: ToContent) => browser.tabs.sendMessage(tabId, mensagem).catch(() => undefined);

async function atualizarSelos() {
  const abas = await browser.tabs.query({ url: 'https://meet.google.com/*' });
  for (const aba of abas) {
    if (aba.id === undefined) continue;
    const vinculada = links.has(aba.id) && bridge === 'connected';
    await browser.action.setBadgeText({ tabId: aba.id, text: vinculada ? '●' : '' });
    await browser.action.setBadgeBackgroundColor({ tabId: aba.id, color: '#2b8a3e' });
  }
}

function fecharVinculo(tabId: number, motivo: CloseReason) {
  const link = links.get(tabId);
  if (!link) return;
  enviar(linkClose(link.linkId, motivo));
  links.delete(tabId);
  void persistir();
  void paraAba(tabId, { type: 'observe.stop' });
  void atualizarSelos();
}

browser.tabs.onRemoved.addListener((tabId) => fecharVinculo(tabId, 'tab_closed'));
browser.tabs.onUpdated.addListener(
  (tabId, mudanca) => {
    const link = links.get(tabId);
    if (!link || !mudanca.url) return;
    if (meetingCodeOf(mudanca.url) !== link.meetingCode) fecharVinculo(tabId, 'navigated');
  },
  { properties: ['url'] },
);

// ── vincular e sinais ─────────────────────────────────────────────────────────

async function vincular(tabId: number, url: string | undefined): Promise<{ ok: boolean; reason?: string }> {
  const codigo = meetingCodeOf(url);
  if (!codigo) return { ok: false, reason: 'fora_do_meet' };
  const estado = await conectar();
  if (estado === 'unavailable' || estado === 'app_closed' || !port) return { ok: false, reason: estado };

  const info = (await paraAba(tabId, { type: 'info.request' })) as { title?: string } | undefined;
  const linkId = crypto.randomUUID();
  const espera = new Promise<{ ok: boolean; reason?: string }>((resolver) => {
    aguardandoVinculo.set(linkId, resolver);
    setTimeout(() => {
      if (aguardandoVinculo.delete(linkId)) resolver({ ok: false, reason: 'timeout' });
    }, 3000);
  });
  links.set(tabId, {
    linkId,
    sessionId: '',
    tabId,
    meetingCode: codigo,
    collect: true,
    captionText: true,
    signalsSent: 0,
    lastNameSignalAt: null,
    linkedAt: Date.now(),
    seq: 0,
  });
  enviar(linkRequest({ linkId, tabId, meetingCode: codigo, meetingTitle: info?.title ?? '', observedAt: Date.now() }));
  const resultado = await espera;
  if (!resultado.ok) {
    links.delete(tabId);
    if (resultado.reason === 'timeout') lastReject = 'timeout';
  }
  await persistir();
  return resultado;
}

function aoReceberSinal(tabId: number, draft: Extract<FromContent, { type: 'content.signal' }>['draft']) {
  const link = links.get(tabId);
  if (!link || !link.collect || !port || bridge !== 'connected' || !link.sessionId) return;
  link.seq += 1;
  link.signalsSent += 1;
  if (draft.kind === 'speaking' || draft.kind === 'caption') link.lastNameSignalAt = Date.now();
  // O app decide se o texto da legenda sai (captionText do link.ack). Sem permissão, só o nome vai.
  let aEnviar = draft;
  if (draft.kind === 'caption' && !link.captionText) {
    const { text: _descartado, ...semTexto } = draft;
    aEnviar = semTexto;
  }
  enviar(signal({ linkId: link.linkId, sessionId: link.sessionId, seq: link.seq }, aEnviar));
  if (link.seq % PERSISTIR_A_CADA === 0) void persistir();
}

// ── mensagens do conteúdo e do popup ──────────────────────────────────────────

function instantaneo(tabId: number, url: string | undefined): { snapshot: PopupSnapshot; view: ReturnType<typeof derivePopupView> } {
  const link = links.get(tabId) ?? null;
  const snapshot: PopupSnapshot = {
    bridge,
    bridgeDetail,
    appStatus,
    link,
    linkedElsewhere: link === null && links.size > 0,
    scenario,
    heartbeat,
    lastReject,
    now: Date.now(),
  };
  return { snapshot, view: derivePopupView(snapshot, url) };
}

browser.runtime.onMessage.addListener((bruta: unknown, remetente) => {
  const mensagem = bruta as FromContent | FromPopup;
  return (async () => {
    await pronto;
    switch (mensagem.type) {
      case 'content.hello': {
        const tabId = remetente.tab?.id;
        registrar('content.start', { vis: mensagem.vis, tabId });
        const link = tabId === undefined ? undefined : links.get(tabId);
        if (tabId !== undefined && link) {
          // Recarga: o vínculo continua valendo no app. Retoma sem novo clique.
          if (!port) await conectar();
          return { resume: true };
        }
        return { resume: false };
      }
      case 'content.signal':
        if (remetente.tab?.id !== undefined) aoReceberSinal(remetente.tab.id, mensagem.draft);
        return undefined;
      case 'content.diag': {
        if (mensagem.event === 'trace.done') {
          enviar({ v: 1, type: 'dom.trace', ...mensagem.data });
        } else {
          registrar(mensagem.event, { ...mensagem.data, tabId: remetente.tab?.id });
        }
        return undefined;
      }
      case 'popup.state': {
        await conectar();
        return instantaneo(mensagem.tabId, mensagem.url);
      }
      case 'popup.link':
        return vincular(mensagem.tabId, mensagem.url);
      case 'popup.unlink':
        fecharVinculo(mensagem.tabId, 'user');
        return { ok: true };
      case 'popup.snapshot': {
        const amostra = (await paraAba(mensagem.tabId, { type: 'snapshot.request', extraNames: mensagem.extraNames })) as { html: string; report: unknown } | undefined;
        if (!amostra) return { ok: false, reason: 'sem_script_de_conteudo' };
        await conectar();
        if (bridge !== 'connected') return { ok: false, reason: 'ponte_indisponivel', html: amostra.html };
        const salvo = new Promise<string | null>((resolver) => {
          aguardandoAmostra = resolver;
          setTimeout(() => resolver(null), 4000);
        });
        enviar({ v: 1, type: 'dom.sample', ...amostra });
        const caminho = await salvo;
        return caminho ? { ok: true, path: caminho } : { ok: false, reason: 'sem_confirmacao', html: amostra.html };
      }
      case 'popup.trace':
        await conectar();
        await paraAba(mensagem.tabId, { type: 'trace.start', durationMs: clipDuracao(mensagem.durationMs), extraNames: mensagem.extraNames });
        return { ok: true };
      case 'popup.reconnect':
        desconectar();
        return { bridge: await conectar() };
      case 'popup.setScenario':
        scenario = mensagem.scenario;
        await browser.storage.local.set({ scenario });
        if (port) enviar(diag('scenario', { scenario }));
        return { ok: true };
      case 'popup.setHeartbeat':
        heartbeat = mensagem.enabled;
        await browser.storage.local.set({ heartbeat });
        atualizarBatimento();
        return { ok: true };
      default:
        return undefined;
    }
  })();
});

const clipDuracao = (ms: number) => Math.min(Math.max(ms, 5_000), 300_000);
