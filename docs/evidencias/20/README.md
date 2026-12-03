# Ticket 20 · Chrome e Chromium

Execução em 02/12/2026, num Mac **sem Chrome nem Chromium**. Tudo o que não depende do navegador foi verificado; o roteiro nos navegadores de verdade é do Kauan e **ainda não rodou**.

## ID da extensão

`iheikmjgdpnljaikoanlfnlngmmhdglk`, fixado pela `key` de `Extension/manifests/chrome.json` (só a parte pública do par RSA). A privada foi gerada para isso e está fora do git, em `~/TimbroProvas/chave-extensao-chrome.pem`, com permissão `600`. Ela não é chave da AMO nem segredo, e não é preciso para carregar sem compactação.

## O roteiro nos navegadores (é do Kauan)

1. Instale o Google Chrome e o Chromium em **Aplicativos**.
2. Na raiz do repositório:

   ```bash
   make build
   ```

   ```bash
   node docs/evidencias/20/verificar-navegador.mjs chrome
   ```

   ```bash
   node docs/evidencias/20/verificar-navegador.mjs chromium
   ```

O roteiro abre o navegador com um **perfil descartável** (os seus perfis, manifestos e o seu Timbro não são tocados), com a ponte registrada dentro dele, uma cópia isolada do Timbro com `--fake-session` e uma página local no lugar do Meet. Ele pede só:

- em `chrome://extensions`, **Modo do desenvolvedor** › **Carregar sem compactação**, a pasta `TimbroProvas/extensao-<navegador>-ticket-20`;
- conferir o ID e o popup;
- recarregar a aba (⌘R) e, mais tarde, a extensão (↻).

O resto ele faz e confere pelo app: vínculo automático, recarga, queda da ponte, 70 s em pausa, o app fechando e voltando, a extensão recarregada e o navegador fechado e reaberto (a persistência no modo de desenvolvedor). Cada execução escreve `navegadores/<navegador>-<versão>.md`, com a versão. `--so-preparar` monta tudo sem abrir navegador: aqui passaram as 3 verificações (a ponte do perfil descartável fala com o Timbro de teste, o proxy recusa o que não é o `meet.google.com`, o pacote está pronto).

**`--load-extension`.** O Google Chrome de marca deixou de aceitar a opção na versão 137; o Chromium ainda aceita, mas a extensão some ao fechar. O critério pede a extensão persistente no modo de desenvolvedor, então os dois seguem o carregamento à mão.

## O que foi verificado aqui

| O quê | Resultado | Onde |
|---|---|---|
| `make test` | 903 testes Swift em 111 suítes; 392 da extensão em 11 arquivos, mais 2 pulados de propósito (mensagens de erro que só o Chrome dá, no pacote do Firefox); `test-host` certo | [make-test.txt](make-test.txt) |
| `make lint`, `make build` | verdes | [make-lint.txt](make-lint.txt), [make-build.txt](make-build.txt) |
| `make test-release` | 94 verificações, com o zip do Chrome, o `extensaoChrome` e as recusas | [test-release.txt](test-release.txt) |
| Pacote do Chrome empacotado, contra o contrato | `Extension/test/built-extension.test.ts` roda o `background.js`, o popup e o script de conteúdo empacotados como Firefox, Chrome e Chromium, inclusive o service worker que adormece e acorda | no `make test` |
| Pacote do Chrome + `timbro-bridge` + Timbro de verdade | 28 de 28: vínculo automático, sinais, pausa, recarga, queda da ponte, service worker adormecido, fim da gravação, nos dois navegadores | [sem-navegador.md](sem-navegador.md) |
| Configurações › Integrações | sem ponte, instalada nos três com **Testar** certo, e manifesto de outra origem no Chrome; com **Aumentar Contraste** simulado, o cartão e os botões ganham o contorno das sobras do 19 | [abas/](abas/) |
| Scripts de instalação | Chrome e Chromium num `HOME` descartável: registro, remoção, recusa sem copiar nada | no `make test-host` |

A `main` foi integrada duas vezes na branch: com as sobras do ticket 19 (sem conflito) e com o ticket 21 (conflito em `AGENTS.md`, `README.md` e na assinatura das capturas em `SettingsDebug.swift`; ficaram os dois lados). Depois da segunda, rodaram de novo, e passaram: `make test` (inteiro, de uma vez, em paralelo), `make lint`, `make build`, `make test-release`, a verificação sem navegador, o `--so-preparar` e o `--render-settings` (as capturas desta pasta só diferem nos caminhos temporários).

Para repetir a verificação sem navegador (precisa de `make build`; a cópia de teste mostra o ícone por alguns segundos, sem som):

```bash
node docs/evidencias/20/sem-navegador.mjs
```

## Decisões

- **Em que navegador a ponte se instala.** No Firefox, sempre. No Chrome e no Chromium, só quando estão no Mac (o app em `/Applications` ou `~/Applications`, ou o `Local State` do navegador) ou já têm a ponte do Timbro: não se cria pasta de navegador que a pessoa não usa. Quem instala um depois clica em **Instalar ponte** de novo. A janela mostra o estado de cada um. A regra é a mesma no app (`BridgeInstaller`) e nos scripts (`App/Scripts/bridge-hosts.sh`).
- **Manifesto de outra origem.** No app, é mantido e os outros navegadores são registrados, com aviso. Nos scripts, a recusa vem antes de copiar qualquer coisa.
- **Zip do Chrome no release.** O `make release` gera de novo o zip antes de publicar, confere que o manifesto dele é o de agora (versão e `key`) e procura dado pessoal nele como no resto. O `versao.json` ganha:

  ```json
  "extensaoChrome": { "arquivo": "Timbro-Chrome.zip", "bytes": 0, "sha256": "…", "navegador": "Chrome" }
  ```

- **Defeito corrigido no app.** Com dois navegadores com a extensão, o `hello` de um assumia o vínculo que o outro tinha deixado ao cair a ponte. Agora só o mesmo navegador o assume (`Bridge/Link.swift`).

## O que muda também no Firefox

- O último passo da espera para reconectar caiu de 30 s para 25 s (abaixo dos 30 s de ociosidade do service worker).
- `background.js`, popup e script de conteúdo passam por `src/platform.ts`. A extensão continua na 0.1.0, porque ainda não há XPI assinado: o próximo `make ext-sign` já leva as mudanças.

## Não verificado

- Nada num Chrome ou Chromium de verdade: carregar sem empacotar, persistência, o service worker de verdade, o popup desenhado no Chrome e a busca do manifesto da ponte dentro do `--user-data-dir`.
- O DOM do Meet no Chrome: os seletores vêm do Firefox (Prova B).
- `make install` e `make release` de verdade, e `make ext-sign` (são do Kauan). **Instalar ponte** nos manifestos reais do Chrome desta máquina.

## Para a integração

- A página (`site/index.html`, `site/versao.js`) ainda não oferece o Chrome. O texto precisa do passo **Carregar sem compactação**, de manter a pasta no lugar e de recarregar as abas do Meet. Nada de `site/` foi mudado neste ticket.
- Com dois navegadores conectados ao mesmo tempo, a linha **Extensão** de Integrações mostra um só deles. A linha **Vínculo** mostra o certo.
