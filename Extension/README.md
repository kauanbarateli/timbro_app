# Extensão do Timbro (Firefox)

MV3, id `timbro@kauanbarateli`, Firefox 140 ou mais novo. Vincula uma aba do Google Meet à gravação em curso pela ponte nativa `com.kauanbarateli.timbro` (contrato v1 em [`Protocol/`](../Protocol/)): sozinha quando o Timbro começa a gravar o áudio do Firefox (especificação, 8.5 e D8), ou pelo clique em **Vincular esta aba**. O script de conteúdo fica inerte até a aba estar vinculada; só então lê os sinais de nome (speaking, caption, participants, ticket 13).

## Como o código se divide

| Arquivo | O que faz |
|---|---|
| `src/protocol/messages.ts` | Contrato v1 do lado da extensão: monta as mensagens, normaliza nomes e valida o que chega do app. Testado contra o esquema e as fixtures de `Protocol/`. |
| `src/link/controller.ts` | Máquina de estados do vínculo e da ponte, inclusive quando vincular sozinha. Não importa nada do navegador: porta nativa, relógio, armazenamento, abas e preferência entram por `ControllerDeps`. |
| `src/link/auto.ts` | Função pura: das abas do Meet abertas para a aba que o vínculo automático deve pegar, ou nenhuma. |
| `src/background.ts` | Liga o controlador às APIs do Firefox (`connectNative`, `storage.session`, abas, selo do ícone). |
| `src/popup/view.ts` | Função pura: do que o background sabe para o estado do popup (os onze da especificação, 8.5). |
| `src/popup/render.ts`, `src/popup/app.ts`, `src/popup.ts` | DOM do popup, lógica dos cliques e o elo com o `browser`. `popup.html` e `popup.css` ficam na raiz. |
| `src/content.ts`, `src/content/shell.ts` | Casca do script de conteúdo. O ticket 13 pluga o observador de nomes em `shell.ts` (`deps.observer`). |
| `icons/` | Ícone da barra, claro e escuro (cópia de `Timbro - Documentação visual/assets/marca/`). |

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
