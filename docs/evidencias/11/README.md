# Evidências do ticket 11 · Ponte nativa e vínculo no app

O agente que fez o ticket não tem gravação de tela nem acessibilidade e não aceita diálogos do macOS pelo Kauan. Por isso **não há gravação de tela do painel com o vínculo ao vivo**. No lugar dela:

- as mesmas telas do painel, desenhadas fora da tela pelo próprio app (`--render-states`), com um `Link` de verdade vinculado pelas mesmas mensagens que a extensão manda;
- um e2e que roda o app (build Debug, `--fake-session`), o `timbro-bridge` que o `make install-host` instalou e, de um lado, um cliente de Native Messaging e, do outro, a extensão real num Firefox de perfil novo. Ele lê o estado do app pelo `dump-state` (inclusive o texto que a linha do painel mostraria) e o do popup pelo Marionette.

**O que ainda é seu:** aprovar as imagens do painel (último item do critério de evidência) e fazer o roteiro da manhã, abaixo, no seu Firefox de verdade.

## O que está aqui

| Arquivo | O que prova |
|---|---|
| [`e2e.md`](e2e.md) | Resultado do e2e, uma linha por verificação, com o detalhe. Parte A: socket `0600`, `app_closed`, `frame_too_large`, `bad_frame`, vínculo, sinais, pausa, retomada, troca de aba, `link.revoked`, app que cai e volta. Parte B: a extensão real faz tudo isso pelo popup. |
| `painel/02-gravando.png` | O painel de gravação com a linha nova no estado de abertura do app: **"Sem extensão"**. |
| `painel/02b-gravando-vinculado.png` | O mesmo painel com **"Meet vinculado · Firefox"**. |
| `painel/02c-gravando-sem-extensao.png` | O painel com um `Link` recém-criado (sem extensão). |
| `e2e/*.png` | O popup **real** durante o e2e, falando com o app de verdade: `sem-gravacao`, `pronto`, `vinculada`, `pausado`, `app-fechado`. |
| [`vinculo-automatico/`](vinculo-automatico/) | O vínculo automático (D8): relatório do e2e e imagens do popup. Veja a seção abaixo. |
| `make-test.txt`, `make-lint.txt`, `make-build.txt` | Saída de `make test` (155 testes do `TimbroKit`, 217 da extensão e o teste dos scripts do host), `make lint` (`swift format`, `tsc`, `web-ext lint` com 0 erros e 0 avisos) e `make build`, todos com exit 0. |

## Reproduzir

```bash
make install-host
```

```bash
pnpm --dir Extension build
```

```bash
node App/Scripts/e2e/run-ponte.mjs
```

O e2e usa a rede (abre `meet.google.com/abc-defg-hij`, um código falso) e leva uns 4 minutos. Abre o próprio app e o próprio Firefox, com um socket só dele (`TIMBRO_BRIDGE_SOCKET`), e só encerra o que abriu. Se houver um Timbro aberto, espera até 3 minutos e desiste: as notificações de depuração chegam a todos os Timbros.

## Vínculo automático (D8, 02/12)

O Kauan perguntou se a extensão podia se vincular sozinha quando a gravação começa. Agora pode: iniciar a gravação com o Firefox como **origem** vale como consentimento. As regras estão na especificação, 8.5.

- **O que mudou no contrato.** O `status` ganhou o campo opcional `sourceBrowser` (P13 do [README do Protocol](../../../Protocol/README.md)). Sem ele a extensão não saberia se a gravação tira o áudio do Firefox, do WhatsApp ou só do microfone. No app: `Bridge/` e uma linha em `Session.transition(to:)`, que passa a origem ao `Link`. O `timbro-bridge` não mudou: ele repassa os quadros como estão, e não é preciso reinstalar o host.
- **Escolha da aba.** A única aba de reunião carregada; com várias, a única tocando som; senão, nenhuma, e o popup pede o clique.
- **Preferência.** A chave **Vincular automaticamente** fica no pé do popup da extensão, ligada por padrão. Não há controle em Configurações do app.
- **Desvincular à mão** vale até o fim da sessão, inclusive depois de o background reiniciar. Vincular de novo à mão reativa o automático.
- **Limite conhecido.** Se a extensão for recarregada ou o Firefox reiniciar no meio da gravação, o app ainda guarda o vínculo antigo, e a extensão nova não o toma sozinha: o popup mostra **Vinculada em outra aba** com **Vincular esta aba**.

O e2e (`node Extension/scripts/e2e/run-auto-link.mjs`, depois de `make build` e `make install-host`) usa o app com `--fake-session`, o host instalado e a extensão aberta pelo `make ext-run`, sem janela e num perfil temporário. `meet.google.com` é uma página de teste local atrás de um proxy do script: nenhuma reunião e nenhum pedido ao Google. O resultado está em [`vinculo-automatico/e2e.md`](vinculo-automatico/e2e.md). Na mesma data, `make test` (696 testes do `TimbroKit`, 304 da extensão e o dos scripts do host), `make lint` sem erros nem avisos e os 145 testes do `Protocol/` passaram.

O `App/Scripts/e2e/run-ponte.mjs` desliga a chave antes da parte da extensão, para continuar exercitando o clique. Os arquivos de resultado dele são de antes do vínculo automático.

## Roteiro da manhã

O `make install-host` já rodou nesta máquina (o e2e precisa dele), então o host está instalado e o manifesto de TESTE do ticket 12 foi trocado pelo de verdade. Rodar de novo é seguro.

1. **Imagens.** Abra `painel/02b-gravando-vinculado.png` e `painel/02c-gravando-sem-extensao.png`. A linha nova ("Meet vinculado · Firefox" / "Sem extensão") fica sob "Microfone ativo", no mesmo tamanho (11 pt). Aprove, ou diga o que muda. Veja também `e2e/*.png`, o popup real durante o e2e.
2. **Seu Firefox, um Meet de verdade.**
   ```bash
   make run
   ```
   No Timbro, clique no ícone e **Iniciar gravação** (o macOS pede microfone na primeira vez). Depois, com o Firefox aberto:
   ```bash
   make ext-run
   ```
   Abra uma reunião do Meet nessa janela, com **Áudio da reunião** em **Firefox** no Timbro. Confira, sem clicar em nada na extensão: o painel do Timbro passa a dizer **"Meet vinculado · Firefox"**, o popup diz "Vinculada à gravação", e ao encerrar a gravação o vínculo some dos dois lados. Depois, numa gravação nova, clique em **Desvincular** no popup: ele não volta a vincular sozinho até a gravação seguinte. Desligue a chave **Vincular automaticamente** e confira que o clique em **Vincular esta aba** volta a ser preciso.
3. **Onde o executável mora.** `ls -la ~/Library/Application\ Support/Timbro/bin/` deve mostrar o `timbro-bridge`. Ele não pode estar em Desktop, Documentos ou Downloads: o macOS pediria permissão a cada início pelo Firefox.
4. **Desfazer.** `make uninstall-host` remove o executável e o manifesto, e não toca nas suas sessões.

## Decisões e pontos para você

- **Texto do painel com a extensão conectada e sem aba vinculada.** A especificação só dá dois textos. Hoje o app mostra "Sem extensão" nesse caso também, o que mente um pouco: a extensão está lá, só falta o vínculo. Em 02/12, em vez de um terceiro texto, você pediu o vínculo automático (acima), que torna o caso raro. O texto segue como está, em `App/Sources/Timbro/Bridge/LinkRow.swift`.
- **Pausa.** A `Session` ainda não pausa (ticket 07). O `collect` da pausa e da retomada existe em `Link.pause()` e `Link.resume()`, e o ticket 07 chama os dois. O e2e usa os ganchos de depuração `session pause` e `session resume`, que chamam esses mesmos métodos. A `Session` ganhou só uma propriedade (`link`) e uma chamada em `transition(to:)`.
- **Estados novos.** O `Link` mapeia `SessionState` com um `switch` completo: quando o ticket 07 acrescentar estados, o compilador obriga a decidir o que cada um significa para a ponte.
- **`status` ao vincular.** O app manda `status` no `hello` e a cada mudança de estado da sessão (P11), mas não ao vincular ou desvincular: quem pediu o vínculo já recebe o `link.ack`. Se algum dia outra aba precisar saber do vínculo na hora, é só acrescentar o `status` em `Link.link(_:from:)`.
- **Dois apps abertos.** Um segundo Timbro não consegue servir o socket (`alreadyRunning`): ele registra no log e segue gravando, sem extensão.
- **`install-host` apaga a pasta `ext-test`** de `~/Library/Application Support/Timbro` quando troca o manifesto de TESTE do ticket 12. Com isso, o e2e do ticket 12 (`pnpm run e2e` em `Extension/`) deixa de funcionar nesta máquina; o substituto é o e2e deste ticket.
- **Uid.** A recusa de conexão de outro uid é testada com o uid esperado trocado (`expectedUID`), porque abrir uma conexão como outro usuário pede `sudo`.
- **O que o e2e não cobre.** Meet de verdade com legendas e falantes (nem a extensão lê esses sinais ainda), o seu Firefox com o seu perfil, e o ícone sobre a barra do Firefox.
