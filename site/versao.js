// Lê downloads/versao.json e mostra versão, tamanho e SHA-256. Sem o arquivo (404) ou com erro,
// a página fica como está: os links dos downloads continuam, só faltam versão e hash.
const mb = (bytes) => {
  if (!(bytes > 0)) return '';
  const v = bytes / 1048576;
  return `${v.toLocaleString('pt-BR', { maximumFractionDigits: v < 10 ? 1 : 0 })} MB`;
};
const data = (d) => (d && typeof d === 'object' ? d : null);
const fill = (root, sel, text) => root.querySelectorAll(sel).forEach((el) => { el.textContent = text; });

function meta(card, versao, item) {
  const box = card.querySelector('.dl-meta');
  if (!box || !item) return;
  const tamanho = mb(item.bytes);
  fill(card, '[data-v="versao"]', versao || '');
  fill(card, '[data-v="tamanho"]', tamanho);
  fill(card, '[data-v="sha"]', item.sha256 || '');
  box.querySelectorAll('[data-row]').forEach((row) => {
    const key = row.getAttribute('data-row');
    const value = key === 'versao' ? versao : key === 'tamanho' ? tamanho : item.sha256;
    row.hidden = !value;
  });
  box.hidden = !(versao || tamanho || item.sha256);
}

async function carregar() {
  let json;
  try {
    const res = await fetch('downloads/versao.json', { cache: 'no-cache' });
    if (!res.ok) return;
    json = data(await res.json());
  } catch {
    return;
  }
  if (!json) return;
  const app = data(json.app);
  const ext = data(json.extensao);
  const appCard = document.querySelector('[data-dl="app"]');
  const extCard = document.querySelector('[data-dl="extensao"]');
  if (appCard && app) meta(appCard, json.versao, app);
  if (appCard && app) {
    appCard.querySelectorAll('a[data-file="app"]').forEach((a) => { if (app.arquivo) a.setAttribute('href', `downloads/${app.arquivo}`); });
  }
  const linha = document.querySelector('[data-v="linha"]');
  if (linha && json.versao) {
    const t = app ? mb(app.bytes) : '';
    linha.textContent = `Versão ${json.versao}${t ? ` · ${t}` : ''} · macOS ${json.macos || '26'} ou mais novo`;
  }
  if (extCard) {
    if (ext && ext.arquivo) {
      meta(extCard, json.versao, ext);
      extCard.querySelectorAll('a[data-file="extensao"]').forEach((a) => a.setAttribute('href', `downloads/${ext.arquivo}`));
    } else {
      // XPI assinado ainda não publicado: o botão vira um estado "em breve", sem link
      const btn = extCard.querySelector('[data-file="extensao"]');
      if (btn) {
        const span = document.createElement('span');
        span.className = 'btn btn--secondary';
        span.setAttribute('aria-disabled', 'true');
        span.textContent = 'Extensão em breve';
        btn.replaceWith(span);
      }
      const box = extCard.querySelector('.dl-meta');
      if (box) box.hidden = true;
      const nota = extCard.querySelector('.dl-state');
      if (nota) nota.textContent = 'O arquivo assinado da extensão ainda não foi publicado.';
    }
  }
}
carregar();
