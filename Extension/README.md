# Extensão do Timbro (Firefox, Chrome e Chromium)

MV3, um código só e um manifesto por navegador ([`manifests/`](manifests/)):

| Navegador | Saída do build | ID | Fundo |
|---|---|---|---|
| Firefox 140 ou mais novo | `dist/` | `timbro@kauanbarateli` | `background.scripts` (event page) |
| Chrome e Chromium 110 ou mais novos | `dist-chrome/` | `iheikmjgdpnljaikoanlfnlngmmhdglk` | `background.service_worker` |

O ID do Chrome e do Chromium vem da `key` em [`manifests/chrome.json`](manifests/chrome.json), a parte pública de um par RSA gerado só para isso. É o que faz a extensão carregada sem empacotar ter o mesmo ID em qualquer Mac, e é esse ID que o manifesto da ponte autoriza. A parte privada não serve para carregar sem empacotar: fica fora do git, em `~/TimbroProvas/`.

Vincula uma aba do Google Meet à gravação em curso pela ponte nativa `com.kauanbarateli.timbro` (contrato v1 em [`Protocol/`](../Protocol/)): sozinha quando o Timbro começa a gravar o áudio do mesmo navegador (especificação, 8.5 e D8), ou pelo clique em **Vincular esta aba**. O script de conteúdo fica inerte até a aba estar vinculada; só então lê os sinais de nome (speaking, caption, participants, ticket 13).

## Como o código se divide

| Arquivo | O que faz |
|---|---|
| `src/protocol/messages.ts` | Contrato v1 do lado da extensão: monta as mensagens, normaliza nomes e valida o que chega do app. Testado contra o esquema e as fixtures de `Protocol/`. |
| `src/link/controller.ts` | Máquina de estados do vínculo e da ponte, inclusive quando vincular sozinha. Não importa nada do navegador: porta nativa, relógio, armazenamento, abas e preferência entram por `ControllerDeps`. |
| `src/link/auto.ts` | Função pura: das abas do Meet abertas para a aba que o vínculo automático deve pegar, ou nenhuma. |
| `src/background.ts` | Liga o controlador às APIs do navegador (`connectNative`, `storage.session`, abas, selo do ícone). |
| `src/platform.ts` | O que muda entre o Firefox e o Chrome: o objeto das APIs (`browser` ou `chrome`), a resposta de `runtime.onMessage`, o motivo da queda da porta nativa e o nome do navegador no `hello`. |
| `src/popup/view.ts` | Função pura: do que o background sabe para o estado do popup (os onze da especificação, 8.5). |
| `src/popup/render.ts`, `src/popup/app.ts`, `src/popup.ts` | DOM do popup, lógica dos cliques e o elo com o `browser`. `popup.html` e `popup.css` ficam na raiz. |
| `src/content.ts`, `src/content/shell.ts` | Casca do script de conteúdo. O ticket 13 pluga o observador de nomes em `shell.ts` (`deps.observer`). |
| `icons/` | Ícone da barra no Firefox, claro e escuro (cópia de `Timbro - Documentação visual/assets/marca/`). |
| `icons-chrome/` | O ícone do Chrome e do Chromium: o balão escuro com contorno claro, que aparece em qualquer barra (o Chrome não troca o ícone pelo tema nem aceita SVG). Os PNG saem do SVG por `scripts/render-chrome-icons.swift`. |

## Comandos

Pela raiz do repositório: `make test`, `make lint`, `make ext-run`. Pela pasta `Extension/`:

```bash
pnpm test
```

```bash
pnpm run lint
```

```bash
pnpm run build
```

`pnpm run build` gera as duas saídas; `--browser=firefox` ou `--browser=chrome` gera uma só. O `web-ext lint` confere só a do Firefox: a do Chrome é conferida pelos testes (`test/built-extension.test.ts`), que rodam o `background.js` empacotado das duas, num navegador de mentira, contra o esquema de `Protocol/`.

## Carregar no Chrome ou no Chromium

O Chrome não instala um pacote fora da loja: a extensão se carrega sem empacotar, no modo de desenvolvedor, e continua carregada depois de reiniciar o navegador enquanto a pasta existir no mesmo lugar.

1. Gere a pasta com `pnpm run build` (fica em `Extension/dist-chrome/`), ou descompacte, numa pasta que não vá mudar de lugar, o `Timbro-Chrome.zip` (do `make release`) ou o `build/extension/timbro-<versão>-chrome.zip` (do `make ext-package`).
2. Em `chrome://extensions`, ligue **Modo do desenvolvedor**, clique em **Carregar sem compactação** e escolha a pasta.
3. Confira que o ID é `iheikmjgdpnljaikoanlfnlngmmhdglk`.
4. Instale a ponte em Timbro › Configurações › Integrações › **Instalar ponte** (em desenvolvimento, `make install-host`).
5. Recarregue as abas do Meet que já estavam abertas: o Chrome só põe o script de conteúdo nas abas carregadas depois da extensão. Vale também depois de atualizar ou recarregar a extensão.

O Google Chrome de marca não aceita mais `--load-extension` (desde a versão 137); o Chromium aceita, mas carrega só até fechar. O roteiro nos navegadores de verdade é [`docs/evidencias/20/verificar-navegador.mjs`](../docs/evidencias/20/verificar-navegador.mjs), e a verificação sem navegador, com o app e a ponte de verdade, é a [`sem-navegador.mjs`](../docs/evidencias/20/sem-navegador.mjs).

O service worker adormece quando nada acontece. Com a ponte aberta ele fica acordado; sem ela, qualquer evento (uma aba do Meet, o popup, o navegador abrindo) o acorda, e ele retoma o vínculo guardado em `storage.session` sem repetir a numeração dos sinais.

## Testar sem o app: host de prova no lugar da ponte

Enquanto o app (ticket 11) e a instalação persistente (ticket 15) não existem, o host da Prova B faz o papel da ponte. O script copia o binário para `~/Library/Application Support/Timbro/ext-test/` (fora de Desktop, Documentos e Downloads: o macOS segura o host no `dyld` nessas pastas) e registra o manifesto `com.kauanbarateli.timbro` para a extensão real. Não toca no manifesto da Prova B (`com.kauanbarateli.timbro.spike`) e recusa sobrescrever um `com.kauanbarateli.timbro` que não seja o dele, como o da ponte de verdade.

```bash
pnpm run test-host:install
```

Para remover. Só apaga o que o instalador criou:

```bash
pnpm run test-host:uninstall
```

O host de prova guarda o que recebe em `~/TimbroProvas/B/<cenário>/` (ou em `$TIMBRO_SPIKE_DIR`). Para escolher o que o "app" responde, sem reiniciar o Firefox:

```bash
HOST="$HOME/Library/Application Support/Timbro/ext-test/timbro-spike-host"
```

```bash
"$HOST" modo normal      # gravando
"$HOST" modo idle        # sem gravação: o popup mostra "Inicie a gravação no Timbro para vincular."
"$HOST" modo app_closed  # bridge.error app_closed: o popup mostra "Abra o Timbro."
"$HOST" push '{"v":1,"type":"collect","linkId":"<linkId do link.request>","enabled":false}'  # pausa
```

## E2E automático

Abre o próprio Firefox com a extensão como complemento temporário (perfil novo, Marionette numa porta livre), usa o host de prova e a rede (a aba abre `meet.google.com/abc-defg-hij`, um código falso). Encerra só o que abriu. Salva o resultado e as imagens em [`docs/evidencias/12/`](../docs/evidencias/12/).

```bash
pnpm run e2e
```

## E2E do vínculo automático

Contra o Timbro de verdade (`make build` e `make install-host` antes), sem reunião nenhuma: o Firefox é o do `make ext-run`, sem janela e em perfil temporário, e `meet.google.com` é uma página local atrás de um proxy do próprio script, que recusa todo o resto. Salva o relatório e as imagens em [`docs/evidencias/11/vinculo-automatico/`](../docs/evidencias/11/vinculo-automatico/).

```bash
node Extension/scripts/e2e/run-auto-link.mjs
```

## Imagens do popup, um estado por vez

Sem gravação de tela nem permissão do macOS: o jsdom monta cada estado com o `popup.html` e o `render` de verdade, e um Firefox `-headless` com perfil temporário fotografa.

```bash
pnpm run evidence:popup
```
