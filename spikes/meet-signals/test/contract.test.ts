import { describe, expect, it } from 'vitest';
import { clipCaptionText, diag, hello, linkClose, linkRequest, normalizeName, ping, signal } from '../extension/src/contract';
import { validaDaExtensao } from './schema';

const ctx = { linkId: '6f1d2c3a-8b4e-4f5a-9c7d-0e1f2a3b4c5d', sessionId: '7f9c2e1a-3b4d-4c5e-9f60-1a2b3c4d5e6f', seq: 17 };
const T = 1764612345678;

describe('mensagens da extensão seguem o contrato v1', () => {
  const casos: [string, object][] = [
    ['hello', hello('0.1.0')],
    ['link.request com título', linkRequest({ linkId: ctx.linkId, tabId: 42, meetingCode: 'abc-defg-hij', meetingTitle: 'Revisão de produto', observedAt: T })],
    ['link.request sem título', linkRequest({ linkId: ctx.linkId, tabId: 42, meetingCode: 'abc-defg-hij', meetingTitle: '  ', observedAt: T })],
    ['speaking start', signal(ctx, { kind: 'speaking', name: 'Bernardo', state: 'start', observedAt: T, x: { src: 'flip:div:1', pid: 'ab12cd34', vis: 'visible' } })],
    ['speaking end', signal(ctx, { kind: 'speaking', name: 'Bernardo', state: 'end', observedAt: T })],
    ['caption com texto', signal(ctx, { kind: 'caption', name: 'Bernardo', text: 'Envio a primeira versão amanhã.', observedAt: T, x: { full: false } })],
    ['caption só com nome', signal(ctx, { kind: 'caption', name: 'Bernardo', observedAt: T })],
    ['participants', signal(ctx, { kind: 'participants', names: ['Ana', 'Bernardo'], observedAt: T })],
    ['link.close tab_closed', linkClose(ctx.linkId, 'tab_closed')],
    ['link.close navigated', linkClose(ctx.linkId, 'navigated')],
    ['link.close user', linkClose(ctx.linkId, 'user')],
    ['ping', ping()],
  ];
  it.each(casos)('%s', (_nome, mensagem) => {
    const { ok, erros } = validaDaExtensao(mensagem);
    expect(ok, erros).toBe(true);
  });

  it('o diag da prova não é do contrato: o esquema o recusa, e o host de prova o trata à parte', () => {
    expect(validaDaExtensao(diag('bg.start')).ok).toBe(false);
  });

  it('o título da reunião é cortado em 200 caracteres', () => {
    const mensagem = linkRequest({ linkId: ctx.linkId, tabId: 1, meetingCode: 'abc-defg-hij', meetingTitle: 'a'.repeat(300), observedAt: T });
    expect([...(mensagem.meetingTitle ?? '')].length).toBe(200);
    expect(validaDaExtensao(mensagem).ok).toBe(true);
  });
});

describe('normalização de nomes e legendas no remetente', () => {
  it.each([
    ['  Ana  ', 'Ana'],
    ['Ana Maria', 'Ana Maria'],
    ['Ana\nMaria', 'Ana Maria'],
    ['An\u0007a', 'Ana'],
    ['Teste B (extra)', 'Teste B (extra)'],
  ])('%j vira %j', (entrada, esperado) => {
    expect(normalizeName(entrada)).toBe(esperado);
  });

  it('recusa vazio, só controle e mais de 100 pontos de código', () => {
    expect(normalizeName('')).toBeNull();
    expect(normalizeName('   ')).toBeNull();
    expect(normalizeName('\u0007\u0007')).toBeNull();
    expect(normalizeName(undefined)).toBeNull();
    expect(normalizeName('a'.repeat(101))).toBeNull();
    expect(normalizeName('a'.repeat(100))).not.toBeNull();
  });

  it('conta pontos de código, como o contrato: 100 emojis passam, 101 não', () => {
    expect(normalizeName('🙂'.repeat(100))).toBe('🙂'.repeat(100));
    expect(normalizeName('🙂'.repeat(101))).toBeNull();
  });

  it('corta a legenda em 500 pontos de código sem partir um emoji ao meio', () => {
    expect([...clipCaptionText('🙂'.repeat(501))].length).toBe(500);
    expect(clipCaptionText('🙂'.repeat(501))).toBe('🙂'.repeat(500));
    expect(clipCaptionText('  oi  ')).toBe('oi');
  });

  it('o nome normalizado passa no esquema', () => {
    const nome = normalizeName('  Ana Maria\u0007 ')!;
    expect(validaDaExtensao(signal(ctx, { kind: 'speaking', name: nome, state: 'start', observedAt: T })).ok).toBe(true);
  });
});
