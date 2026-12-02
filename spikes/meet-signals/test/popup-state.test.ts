import { describe, expect, it } from 'vitest';
import type { PopupSnapshot } from '../extension/src/messages';
import { derivePopupView, meetingCodeOf } from '../extension/src/popup-state';

const MEET = 'https://meet.google.com/abc-defg-hij';
const base: PopupSnapshot = { bridge: 'connected', bridgeDetail: null, appStatus: 'recording', link: null, linkedElsewhere: false, scenario: 'B1', heartbeat: false, lastReject: null, now: 1_000_000 };
const vinculo = (extra = {}) => ({ linkId: 'l', sessionId: 's', tabId: 1, meetingCode: 'abc-defg-hij', collect: true, captionText: true, signalsSent: 4, lastNameSignalAt: 990_000, linkedAt: 900_000, ...extra });

describe('estados do popup (especificação, 8.5)', () => {
  it.each([
    ['fora do Meet', { ...base }, 'https://example.com/', 'fora-do-meet', 'Abra uma reunião do Meet.'],
    ['fora do Meet, sem URL legível', { ...base }, undefined, 'fora-do-meet', 'Abra uma reunião do Meet.'],
    ['ponte indisponível', { ...base, bridge: 'unavailable' as const }, MEET, 'ponte-indisponivel', 'Instale a ponte em Timbro › Configurações › Integrações.'],
    ['app fechado', { ...base, bridge: 'app_closed' as const }, MEET, 'app-fechado', 'Abra o Timbro.'],
    ['sem gravação', { ...base, appStatus: 'idle' as const }, MEET, 'sem-gravacao', 'Inicie a gravação no Timbro para vincular.'],
    ['pronto para vincular', { ...base }, MEET, 'pronto', 'Pronto para vincular.'],
    ['vinculada em outra aba', { ...base, linkedElsewhere: true }, MEET, 'vinculada-em-outra-aba', 'Vinculada em outra aba.'],
    ['ponte ainda conectando', { ...base, bridge: 'connecting' as const }, MEET, 'conectando', 'Conectando à ponte…'],
    ['desconectado', { ...base, bridge: 'disconnected' as const }, MEET, 'desconectado', 'Ponte desconectada. Toque em Reconectar.'],
  ])('%s', (_nome, estado, url, id, texto) => {
    expect(derivePopupView(estado, url)).toMatchObject({ id, text: texto });
  });

  it('aba vinculada mostra o contador e permite desvincular', () => {
    expect(derivePopupView({ ...base, link: vinculo() }, MEET)).toEqual({ id: 'vinculada', text: 'Vinculada à gravação · 4 sinais enviados', canLink: false, canUnlink: true });
  });

  it('pausa suspende os sinais', () => {
    expect(derivePopupView({ ...base, link: vinculo({ collect: false }) }, MEET)).toMatchObject({ id: 'pausado', text: 'Gravação pausada. Sinais suspensos.' });
  });

  it('sem speaking nem caption há 60 s mostra "Sem sinal de nomes"', () => {
    const quase = derivePopupView({ ...base, now: 1_049_000, link: vinculo({ lastNameSignalAt: 990_000 }) }, MEET);
    expect(quase.id).toBe('vinculada');
    const passou = derivePopupView({ ...base, now: 1_051_000, link: vinculo({ lastNameSignalAt: 990_000 }) }, MEET);
    expect(passou).toMatchObject({ id: 'sem-sinal-de-nomes', text: 'Sem sinal de nomes. Ative as legendas do Meet para melhorar as sugestões.' });
  });

  it('antes de qualquer sinal, os 60 s contam do vínculo', () => {
    expect(derivePopupView({ ...base, now: 970_000, link: vinculo({ lastNameSignalAt: null, linkedAt: 900_000 }) }, MEET).id).toBe('sem-sinal-de-nomes');
    expect(derivePopupView({ ...base, now: 950_000, link: vinculo({ lastNameSignalAt: null, linkedAt: 900_000 }) }, MEET).id).toBe('vinculada');
  });

  it('reconhece o código da reunião só em meet.google.com/<código>', () => {
    expect(meetingCodeOf('https://meet.google.com/abc-defg-hij?authuser=1')).toBe('abc-defg-hij');
    expect(meetingCodeOf('https://meet.google.com/')).toBeNull();
    expect(meetingCodeOf('https://meet.google.com/landing')).toBeNull();
    expect(meetingCodeOf('http://meet.google.com/abc-defg-hij')).toBeNull();
    expect(meetingCodeOf('https://evil.example/https://meet.google.com/abc-defg-hij')).toBeNull();
  });
});
