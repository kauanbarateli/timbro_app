// Modelo de referência do Vínculo (app): a especificação, seção 8.2 a 8.4, em código mínimo.
// Existe só para provar que os cenários em fixtures/scenarios são coerentes. Não é a implementação do app.

const SEM_CONTROLE = /[\u0000-\u001f\u007f-\u009f]/gu;
const pontosDeCodigo = (texto) => [...texto];
const taUuid = /^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$/;

// Regra 6: remove caracteres de controle, depois trim, de 1 a 100 pontos de código.
export function normalizarNome(bruto) {
  if (typeof bruto !== 'string') return null;
  const limpo = bruto.replace(SEM_CONTROLE, '').trim();
  const tamanho = pontosDeCodigo(limpo).length;
  return tamanho >= 1 && tamanho <= 100 ? limpo : null;
}

export class LinkModel {
  /** @param {{state:string, sessionId:string|null, sessionStartedAt:number|null, captionText:boolean, pauses:{start:number,end:number|null}[], link:{linkId:string,lastSeq:number}|null}} app */
  constructor(app) {
    this.app = app;
    this.recentes = []; // receivedAt dos sinais aceitos, para a regra 7
  }

  get ativa() {
    return this.app.state === 'recording' || this.app.state === 'paused';
  }

  nada(extra = {}) {
    return { replies: [], accepted: [], dropped: undefined, ...extra };
  }

  event(tipo, at) {
    const { app } = this;
    if (tipo === 'pause') {
      app.state = 'paused';
      app.pauses.push({ start: at, end: null });
      return this.nada({ replies: app.link ? [{ v: 1, type: 'collect', linkId: app.link.linkId, enabled: false }] : [] });
    }
    if (tipo === 'resume') {
      app.state = 'recording';
      const aberta = app.pauses.find((p) => p.end === null);
      if (aberta) aberta.end = at;
      return this.nada({ replies: app.link ? [{ v: 1, type: 'collect', linkId: app.link.linkId, enabled: true }] : [] });
    }
    if (tipo === 'end_session') {
      app.state = 'processing';
      const link = app.link;
      app.link = null;
      return this.nada({ replies: link ? [{ v: 1, type: 'link.revoked', linkId: link.linkId, reason: 'session_ended' }] : [] });
    }
    throw new Error(`evento desconhecido: ${tipo}`);
  }

  handle(mensagem, at) {
    // Regra 1: v diferente de 1 gera link.reject version e a mensagem é ignorada.
    if (mensagem && typeof mensagem === 'object' && 'v' in mensagem && mensagem.v !== 1) {
      const linkId = typeof mensagem.linkId === 'string' && taUuid.test(mensagem.linkId) ? mensagem.linkId : null;
      return this.nada({ replies: [{ v: 1, type: 'link.reject', linkId, reason: 'version' }], dropped: 'version' });
    }
    if (!mensagem || mensagem.v !== 1 || typeof mensagem.type !== 'string') return this.nada({ dropped: 'malformed' });

    switch (mensagem.type) {
      case 'hello':
        return this.nada({
          replies: [{ v: 1, type: 'status', app: this.app.state === 'idle' ? 'idle' : this.app.state, sessionId: this.ativa || this.app.state === 'processing' ? this.app.sessionId : null, linkId: this.app.link?.linkId ?? null }],
        });
      case 'ping':
        return this.nada({ replies: [{ v: 1, type: 'pong' }] });
      case 'link.request':
        return this.pedido(mensagem);
      case 'link.close':
        if (typeof mensagem.linkId === 'string' && this.app.link?.linkId === mensagem.linkId) this.app.link = null;
        return this.nada();
      case 'signal':
        return this.sinal(mensagem, at);
      default:
        return this.nada({ dropped: 'malformed' });
    }
  }

  pedido(m) {
    if (typeof m.linkId !== 'string' || !taUuid.test(m.linkId)) return this.nada({ dropped: 'malformed' });
    const { app } = this;
    if (!this.ativa) {
      return this.nada({ replies: [{ v: 1, type: 'link.reject', linkId: m.linkId, reason: 'no_session' }], dropped: 'no_session' });
    }
    const replies = [];
    if (app.link && app.link.linkId !== m.linkId) {
      replies.push({ v: 1, type: 'link.revoked', linkId: app.link.linkId, reason: 'relinked_elsewhere' });
      app.link = { linkId: m.linkId, lastSeq: 0 };
    } else if (!app.link) {
      app.link = { linkId: m.linkId, lastSeq: 0 };
    }
    this.recentes = [];
    replies.push({ v: 1, type: 'link.ack', linkId: m.linkId, sessionId: app.sessionId, collect: app.state === 'recording', captionText: app.captionText });
    return this.nada({ replies });
  }

  sinal(m, at) {
    const { app } = this;
    const campos = ['linkId', 'sessionId', 'seq', 'observedAt', 'kind'];
    if (campos.some((c) => !(c in m)) || !Number.isInteger(m.seq) || !Number.isInteger(m.observedAt)) return this.nada({ dropped: 'malformed' });
    if (m.kind === 'speaking' && (typeof m.name !== 'string' || !['start', 'end'].includes(m.state))) return this.nada({ dropped: 'malformed' });
    if (m.kind === 'caption' && typeof m.name !== 'string') return this.nada({ dropped: 'malformed' });
    if (m.kind === 'participants' && !Array.isArray(m.names)) return this.nada({ dropped: 'malformed' });
    if (!['speaking', 'caption', 'participants'].includes(m.kind)) return this.nada({ dropped: 'malformed' });

    // Regra 3
    if (!app.link || app.link.linkId !== m.linkId) return this.nada({ dropped: 'link_mismatch' });
    if (m.sessionId !== app.sessionId) return this.nada({ dropped: 'session_mismatch' });
    // Regra 4
    if (m.seq <= app.link.lastSeq) return this.nada({ dropped: 'seq_not_increasing' });
    // Regra 5
    if (app.state === 'paused') return this.nada({ dropped: 'paused' });
    if (app.pauses.some((p) => m.observedAt >= p.start && (p.end === null || m.observedAt < p.end))) return this.nada({ dropped: 'in_pause' });
    // Regra 6
    const aceito = { seq: m.seq, observedAt: m.observedAt, receivedAt: at, kind: m.kind };
    if (m.kind === 'participants') {
      aceito.names = m.names.map(normalizarNome).filter((n) => n !== null).slice(0, 100);
    } else {
      const nome = normalizarNome(m.name);
      if (nome === null) return this.nada({ dropped: 'invalid_name' });
      aceito.name = nome;
      if (m.kind === 'speaking') aceito.state = m.state;
      if (m.kind === 'caption' && app.captionText && typeof m.text === 'string' && m.text.length > 0) {
        aceito.text = pontosDeCodigo(m.text).slice(0, 500).join('');
      }
    }
    // Regra 7: janela deslizante de 1 s, por receivedAt, sobre os sinais aceitos até aqui.
    this.recentes = this.recentes.filter((t) => t > at - 1000);
    if (this.recentes.length >= 20) return this.nada({ dropped: 'rate_limited' });
    this.recentes.push(at);

    app.link.lastSeq = m.seq;
    aceito.timelineAt = (m.observedAt - app.sessionStartedAt - this.pausaAte(m.observedAt)) / 1000;
    return this.nada({ accepted: [aceito] });
  }

  // Duração total das pausas encerradas antes do instante informado (8.4: a linha do tempo não conta pausas).
  pausaAte(instante) {
    return this.app.pauses.reduce((soma, p) => {
      const fim = p.end === null ? instante : Math.min(p.end, instante);
      return soma + Math.max(0, fim - Math.min(p.start, instante));
    }, 0);
  }
}
