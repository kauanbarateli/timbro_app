// Popup: Vincular esta aba, Salvar amostra do DOM e os controles da prova.

import type { FromPopup, PopupSnapshot } from './messages';
import type { PopupView } from './popup-state';

const $ = <T extends HTMLElement>(id: string) => document.getElementById(id) as T;

let aba: { id: number; url: string | undefined } | null = null;

const mandar = <T>(mensagem: FromPopup): Promise<T> => browser.runtime.sendMessage(mensagem) as Promise<T>;
const dizer = (texto: string) => {
  $('mensagem').textContent = texto;
};
const nomesExtras = () =>
  $<HTMLInputElement>('nomes')
    .value.split(',')
    .map((n) => n.trim())
    .filter(Boolean);

async function atualizar() {
  if (!aba) return;
  const { snapshot, view } = await mandar<{ snapshot: PopupSnapshot; view: PopupView }>({ type: 'popup.state', tabId: aba.id, url: aba.url });
  $('estado').textContent = view.text;
  $('detalhe').textContent = [
    `ponte: ${snapshot.bridge}${snapshot.bridgeDetail ? ` (${snapshot.bridgeDetail})` : ''}`,
    snapshot.appStatus ? `app: ${snapshot.appStatus}` : null,
  ]
    .filter(Boolean)
    .join(' · ');
  const botao = $<HTMLButtonElement>('vincular');
  botao.textContent = view.canUnlink ? 'Desvincular' : 'Vincular esta aba';
  botao.disabled = !(view.canLink || view.canUnlink);
  $<HTMLSelectElement>('cenario').value = snapshot.scenario;
  $<HTMLInputElement>('ping').checked = snapshot.heartbeat;
  const meet = view.id !== 'fora-do-meet';
  $<HTMLButtonElement>('amostra').disabled = !meet;
  $<HTMLButtonElement>('traco').disabled = !meet;
}

$('vincular').addEventListener('click', async () => {
  if (!aba) return;
  const desvincular = $('vincular').textContent === 'Desvincular';
  dizer('');
  if (desvincular) {
    await mandar({ type: 'popup.unlink', tabId: aba.id });
  } else {
    const resultado = await mandar<{ ok: boolean; reason?: string }>({ type: 'popup.link', tabId: aba.id, url: aba.url });
    dizer(resultado.ok ? 'Vínculo criado.' : `Não vinculou: ${resultado.reason}`);
  }
  await atualizar();
});

$('reconectar').addEventListener('click', async () => {
  const { bridge } = await mandar<{ bridge: string }>({ type: 'popup.reconnect' });
  dizer(`Ponte: ${bridge}`);
  await atualizar();
});

$('amostra').addEventListener('click', async () => {
  if (!aba) return;
  dizer('Gerando amostra…');
  await browser.storage.local.set({ nomes: $<HTMLInputElement>('nomes').value });
  const r = await mandar<{ ok: boolean; path?: string; reason?: string; html?: string }>({ type: 'popup.snapshot', tabId: aba.id, extraNames: nomesExtras() });
  if (r.ok) return dizer(`Salva em ${r.path}`);
  if (r.html) {
    // Sem o host, a amostra vai para a pasta de Downloads.
    const link = document.createElement('a');
    link.href = URL.createObjectURL(new Blob([r.html], { type: 'text/html' }));
    link.download = `amostra-dom-${Date.now()}.html`;
    link.click();
    return dizer(`Host indisponível (${r.reason}). Baixada em Downloads.`);
  }
  dizer(`Falhou: ${r.reason}`);
});

$('traco').addEventListener('click', async () => {
  if (!aba) return;
  await mandar({ type: 'popup.trace', tabId: aba.id, durationMs: 90_000, extraNames: nomesExtras() });
  dizer('Gravando 90 s de mutações. Pode fechar o popup e falar normalmente. O arquivo vai para a pasta do cenário.');
});

$('cenario').addEventListener('change', async (e) => {
  await mandar({ type: 'popup.setScenario', scenario: (e.target as HTMLSelectElement).value });
  dizer(`Cenário: ${(e.target as HTMLSelectElement).value}`);
});

$('ping').addEventListener('change', async (e) => {
  await mandar({ type: 'popup.setHeartbeat', enabled: (e.target as HTMLInputElement).checked });
});

void (async () => {
  // `popup.html?alvo=meet` abre o popup numa aba comum (depuração e testes automáticos) e mira a aba do Meet.
  const alvoMeet = new URLSearchParams(location.search).get('alvo') === 'meet';
  const [ativa] = await browser.tabs.query(alvoMeet ? { url: 'https://meet.google.com/*' } : { active: true, currentWindow: true });
  aba = ativa?.id === undefined ? null : { id: ativa.id, url: ativa.url };
  const { nomes } = (await browser.storage.local.get('nomes')) as { nomes?: string };
  $<HTMLInputElement>('nomes').value = nomes ?? '';
  if (!aba) return ($('estado').textContent = 'Abra uma reunião do Meet.');
  await atualizar();
  setInterval(() => void atualizar(), 2000);
})();
