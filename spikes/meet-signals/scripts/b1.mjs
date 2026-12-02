// B1 · Ponte, automático. Pré-requisitos: host registrado (scripts/install-host.sh) e o Firefox aberto por
//   MOZ_REMOTE_ALLOW_SYSTEM_ACCESS=1 pnpm exec web-ext run --source-dir extension/dist --firefox=/Applications/Firefox.app/Contents/MacOS/firefox \
//     --start-url https://meet.google.com/abc-defg-hij --arg=-marionette --no-input
// Dirige o popup da extensão carregada (aberto numa aba, com ?alvo=meet) e confere o que o host recebeu.
import { execFileSync } from 'node:child_process';
import { existsSync, readFileSync, renameSync } from 'node:fs';
import { homedir } from 'node:os';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { Marionette } from './marionette.mjs';

const raiz = join(dirname(fileURLToPath(import.meta.url)), '..');
const host = join(raiz, 'host', '.build', 'release', 'timbro-spike-host');
const dados = join(homedir(), 'TimbroProvas', 'B');
const manifesto = join(homedir(), 'Library', 'Application Support', 'Mozilla', 'NativeMessagingHosts', 'com.kauanbarateli.timbro.spike.json');
const ID_GECKO = 'timbro-spike@kauanbarateli';
const URL_DO_MEET = 'https://meet.google.com/abc-defg-hij';

const espera = (ms) => new Promise((r) => setTimeout(r, ms));
const controle = (...args) => execFileSync(host, args, { encoding: 'utf8' }).trim();
const linhas = (cenario) => {
  const arquivo = join(dados, cenario, 'sinais.jsonl');
  return existsSync(arquivo) ? readFileSync(arquivo, 'utf8').trim().split('\n').filter(Boolean).map((l) => JSON.parse(l)) : [];
};
const resultados = [];
const anotar = (nome, ok, detalhe) => {
  resultados.push({ nome, ok, detalhe });
  console.log(`${ok ? 'OK    ' : 'FALHOU'} ${nome}${detalhe ? ` · ${detalhe}` : ''}`);
};

const m = new Marionette();
await m.conectar();
await m.enviar('WebDriver:NewSession', { capabilities: {} });

// A aba inicial (start-url) é a do Meet. O popup abre noutra aba.
const [abaMeet] = await m.enviar('WebDriver:GetWindowHandles');
await m.enviar('WebDriver:SwitchToWindow', { handle: abaMeet });
await m.enviar('WebDriver:Navigate', { url: URL_DO_MEET });
for (let i = 0; i < 40; i++) {
  if ((await m.executar('return document.readyState')) === 'complete') break;
  await espera(500);
}
const urlDoMeet = await m.enviar('WebDriver:GetCurrentURL').then((r) => r.value ?? r);
console.log(`aba do Meet: ${urlDoMeet}`);
anotar('A aba carregou em meet.google.com', String(urlDoMeet).startsWith('https://meet.google.com/'), String(urlDoMeet));

// O modo vale desde o primeiro hello do popup, senão o da execução anterior responderia.
// O cenário não: quem manda é a extensão (o seletor do popup), que o repete ao host a cada conexão.
controle('modo', 'normal');

// O Marionette não deixa navegar para moz-extension://. O contexto de chrome abre a aba com o principal do sistema.
await m.enviar('Marionette:SetContext', { value: 'chrome' });
// O UUID da extensão é sorteado por perfil: pergunta ao Firefox qual é.
const urlDoPopup = await m.executar(
  `const url = WebExtensionPolicy.getByID(arguments[0]).getURL('popup.html?alvo=meet');
   const tab = gBrowser.addTab(url, { triggeringPrincipal: Services.scriptSecurityManager.getSystemPrincipal() });
   gBrowser.selectedTab = tab;
   return url;`,
  [ID_GECKO],
);
console.log(`popup: ${urlDoPopup}`);
await m.enviar('Marionette:SetContext', { value: 'content' });
await espera(1500);
// Acha a aba do popup pela URL: sobram abas em branco de execuções anteriores.
let abaDoPopup = null;
for (const h of await m.enviar('WebDriver:GetWindowHandles')) {
  await m.enviar('WebDriver:SwitchToWindow', { handle: h });
  const u = await m.enviar('WebDriver:GetCurrentURL').then((r) => r.value ?? r);
  if (String(u).startsWith('moz-extension://')) abaDoPopup = h;
}
anotar('O popup abriu como página da extensão', abaDoPopup !== null, String(urlDoPopup));
await m.enviar('WebDriver:SwitchToWindow', { handle: abaDoPopup });
for (let i = 0; i < 40; i++) {
  if ((await m.executar("return document.getElementById('estado') !== null")) === true) break;
  await espera(250);
}

const estado = () => m.executar("return document.getElementById('estado').textContent");
const detalhe = () => m.executar("return document.getElementById('detalhe').textContent");
const mensagem = () => m.executar("return document.getElementById('mensagem').textContent");
const clicar = (id) => m.executar(`document.getElementById('${id}').click()`);
async function aguardar(descricao, predicado, ms = 12000) {
  const limite = Date.now() + ms;
  let ultimo = '';
  while (Date.now() < limite) {
    ultimo = await estado();
    if (predicado(ultimo)) return ultimo;
    await espera(300);
  }
  throw new Error(`${descricao}: estado final "${ultimo}"`);
}

try {
  // Sem login, o Meet redireciona sozinho para workspace.google.com uns 55 s depois de abrir. Renavega agora.
  await m.enviar('WebDriver:SwitchToWindow', { handle: abaMeet });
  await m.enviar('WebDriver:Navigate', { url: URL_DO_MEET });
  await m.enviar('WebDriver:SwitchToWindow', { handle: abaDoPopup });

  // ── Fase 1: ponte normal.
  await m.executar("const s = document.getElementById('cenario'); s.value = 'B1'; s.dispatchEvent(new Event('change', { bubbles: true }))");
  await espera(300);
  // A porta do background sobrevive entre execuções: reconecta para o hello sair já no cenário e no modo desta.
  await clicar('reconectar');
  await espera(300);
  const pronto = await aguardar('estado inicial', (t) => t !== 'Verificando…' && !t.startsWith('Conectando'));
  anotar('Popup abre e fala com o host (hello → status)', pronto === 'Pronto para vincular.', `${pronto} · ${await detalhe()}`);

  await clicar('vincular');
  let vinculada = '';
  for (let i = 0; i < 40 && !vinculada.startsWith('Vinculada'); i++) {
    await espera(300);
    vinculada = await estado();
    if ((await mensagem()) !== '' && !vinculada.startsWith('Vinculada')) break; // o popup explicou por que não vinculou
  }
  anotar('Vincular esta aba → link.ack', vinculada.startsWith('Vinculada'), `${vinculada} · ${await mensagem()}`);

  await espera(500);
  const recebidas = linhas('B1').map((l) => l.message?.type);
  anotar('hello chegou ao host', recebidas.includes('hello'), `tipos: ${recebidas.join(', ')}`);
  const pedido = linhas('B1').find((l) => l.message?.type === 'link.request');
  anotar('link.request chegou ao host com receivedAt', Boolean(pedido?.receivedAt), pedido ? JSON.stringify({ ...pedido.message, linkId: '…' }) : 'ausente');
  anotar('link.request traz código, aba e observedAt', /^[a-z]{3}-[a-z]{4}-[a-z]{3}$/u.test(pedido?.message?.meetingCode ?? '') && Number.isInteger(pedido?.message?.tabId) && Number.isInteger(pedido?.message?.observedAt));

  await clicar('vincular'); // Desvincular
  await aguardar('desvincular', (t) => t === 'Pronto para vincular.');
  await espera(300);
  anotar('Desvincular envia link.close', linhas('B1').some((l) => l.message?.type === 'link.close' && l.message.reason === 'user'));

  // ── Fase 2: sem gravação (app ocioso).
  controle('modo', 'idle');
  await clicar('reconectar');
  const semGravacao = await aguardar('sem gravação', (t) => t.startsWith('Inicie a gravação'));
  anotar('App ocioso → "Sem gravação"', semGravacao === 'Inicie a gravação no Timbro para vincular.', semGravacao);

  // ── Fase 3: app fechado.
  controle('modo', 'app_closed');
  await clicar('reconectar');
  const fechado = await aguardar('app fechado', (t) => t === 'Abra o Timbro.');
  anotar('Host sem app → bridge.error app_closed → "Abra o Timbro."', fechado === 'Abra o Timbro.', `${fechado} · ${await detalhe()}`);
  await clicar('vincular').catch(() => undefined);
  anotar('Vincular fica desabilitado com o app fechado', (await m.executar("return document.getElementById('vincular').disabled")) === true);

  // ── Fase 4: ponte não instalada.
  controle('modo', 'normal');
  renameSync(manifesto, `${manifesto}.off`);
  try {
    await clicar('reconectar');
    const indisponivel = await aguardar('ponte indisponível', (t) => t.startsWith('Instale a ponte'));
    anotar('Manifesto ausente → "Ponte indisponível"', indisponivel.startsWith('Instale a ponte'), `${indisponivel} · ${await detalhe()}`);
  } finally {
    renameSync(`${manifesto}.off`, manifesto);
  }

  // ── Fase 5: volta ao normal.
  await clicar('reconectar');
  const volta = await aguardar('volta ao normal', (t) => t === 'Pronto para vincular.');
  anotar('Com o manifesto de volta e o app aberto, volta a "Pronto para vincular"', volta === 'Pronto para vincular.');
} catch (erro) {
  anotar('B1 interrompido', false, String(erro));
} finally {
  m.fechar();
}

const falhas = resultados.filter((r) => !r.ok);
console.log(`\n${resultados.length - falhas.length} de ${resultados.length} verificações passaram`);
process.exit(falhas.length === 0 ? 0 : 1);
