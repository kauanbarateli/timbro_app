// Os onze estados da tabela da especificação (8.5), com o que o background informa e o que o popup deve mostrar.
// Usado pelos testes do popup e pelo script que gera as imagens de evidência.
import type { LinkRecord, PopupSnapshot } from "../src/link/types";

export const MEET = "https://meet.google.com/abc-defg-hij";
export const NOW = 1_764_612_000_000;

export const linkRecord = (extra: Partial<LinkRecord> = {}): LinkRecord => ({
  tabId: 7,
  linkId: "6f1d2c3a-8b4e-4f5a-9c7d-0e1f2a3b4c5d",
  meetingCode: "abc-defg-hij",
  sessionId: "7f9c2e1a-3b4d-4c5e-9f60-1a2b3c4d5e6f",
  collect: true,
  captionText: true,
  linkedAt: NOW - 5_000,
  signalsSent: 12,
  lastNameSignalAt: NOW - 500,
  ...extra,
});

export const connected = (extra: Partial<PopupSnapshot> = {}): PopupSnapshot => ({
  bridge: "connected",
  bridgeDetail: null,
  app: "recording",
  link: null,
  linkedElsewhere: false,
  namesObserver: false,
  autoLink: true,
  lastFailure: null,
  now: NOW,
  ...extra,
});

export interface PopupCase {
  name: string;
  snapshot: PopupSnapshot;
  url: string | undefined;
  id: string;
  title: string;
  button: { label: string; action: string } | null;
  /** Nota sob o texto, quando o clique em Vincular falhou. */
  note?: string;
}

export const popupCases: PopupCase[] = [
  { name: "Fora do Meet", snapshot: connected(), url: "https://example.com/", id: "fora-do-meet", title: "Abra uma reunião do Meet.", button: null },
  { name: "Conectando", snapshot: connected({ bridge: "connecting", app: null }), url: MEET, id: "conectando", title: "Conectando à ponte…", button: null },
  {
    name: "Ponte indisponível",
    snapshot: connected({ bridge: "unavailable", app: null }),
    url: MEET,
    id: "ponte-indisponivel",
    title: "Instale a ponte em Timbro › Configurações › Integrações.",
    button: { label: "Reconectar", action: "reconnect" },
  },
  { name: "App fechado", snapshot: connected({ bridge: "app_closed", app: null }), url: MEET, id: "app-fechado", title: "Abra o Timbro.", button: null },
  { name: "Sem gravação", snapshot: connected({ app: "idle" }), url: MEET, id: "sem-gravacao", title: "Inicie a gravação no Timbro para vincular.", button: null },
  { name: "Pronto para vincular", snapshot: connected(), url: MEET, id: "pronto", title: "Pronto para vincular.", button: { label: "Vincular esta aba", action: "link" } },
  { name: "Vinculada", snapshot: connected({ link: linkRecord() }), url: MEET, id: "vinculada", title: "Vinculada à gravação", button: { label: "Desvincular", action: "unlink" } },
  {
    name: "Vinculada em outra aba",
    snapshot: connected({ linkedElsewhere: true }),
    url: MEET,
    id: "vinculada-em-outra-aba",
    title: "Vinculada em outra aba",
    button: { label: "Vincular esta aba", action: "link" },
  },
  {
    name: "Pausado",
    snapshot: connected({ app: "paused", link: linkRecord({ collect: false }) }),
    url: MEET,
    id: "pausado",
    title: "Gravação pausada. Sinais suspensos.",
    button: { label: "Desvincular", action: "unlink" },
  },
  {
    name: "Sem sinal de nomes",
    snapshot: connected({ namesObserver: true, now: NOW + 70_000, link: linkRecord({ lastNameSignalAt: NOW }) }),
    url: MEET,
    id: "sem-sinal-de-nomes",
    title: "Sem sinal de nomes. Ative as legendas do Meet para melhorar as sugestões.",
    button: { label: "Desvincular", action: "unlink" },
  },
  { name: "Desconectado", snapshot: connected({ bridge: "disconnected", app: null }), url: MEET, id: "desconectado", title: "Ponte desconectada.", button: { label: "Reconectar", action: "reconnect" } },
];

/** Estado extra só para a evidência: o clique em Vincular falhou e o popup explica por quê. */
export const popupFailureCase: PopupCase = {
  name: "Pronto, com falha ao vincular",
  snapshot: connected(),
  url: MEET,
  id: "pronto",
  title: "Pronto para vincular.",
  button: { label: "Vincular esta aba", action: "link" },
  note: "O Timbro não respondeu. Tente de novo.",
};
