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
   Abra uma reunião do Meet nessa janela, clique no ícone da extensão e em **Vincular esta aba**. Confira: o popup vira "Vinculada à gravação", o painel do Timbro passa a dizer **"Meet vinculado · Firefox"**, e ao encerrar a gravação o vínculo some dos dois lados. Os sinais de nome ainda não são lidos da página (ticket 13), então o contador do popup fica em 0.
3. **Onde o executável mora.** `ls -la ~/Library/Application\ Support/Timbro/bin/` deve mostrar o `timbro-bridge`. Ele não pode estar em Desktop, Documentos ou Downloads: o macOS pediria permissão a cada início pelo Firefox.
4. **Desfazer.** `make uninstall-host` remove o executável e o manifesto, e não toca nas suas sessões.

## Decisões e pontos para você

- **Texto do painel com a extensão conectada e sem aba vinculada.** A especificação só dá dois textos. Hoje o app mostra "Sem extensão" nesse caso também, o que mente um pouco: a extensão está lá, só falta clicar em Vincular. Proponho um terceiro texto (por exemplo "Extensão conectada") se você quiser. Está em `App/Sources/Timbro/Bridge/LinkRow.swift`.
- **Pausa.** A `Session` ainda não pausa (ticket 07). O `collect` da pausa e da retomada existe em `Link.pause()` e `Link.resume()`, e o ticket 07 chama os dois. O e2e usa os ganchos de depuração `session pause` e `session resume`, que chamam esses mesmos métodos. A `Session` ganhou só uma propriedade (`link`) e uma chamada em `transition(to:)`.
- **Estados novos.** O `Link` mapeia `SessionState` com um `switch` completo: quando o ticket 07 acrescentar estados, o compilador obriga a decidir o que cada um significa para a ponte.
- **`status` ao vincular.** O app manda `status` no `hello` e a cada mudança de estado da sessão (P11), mas não ao vincular ou desvincular: quem pediu o vínculo já recebe o `link.ack`. Se algum dia outra aba precisar saber do vínculo na hora, é só acrescentar o `status` em `Link.link(_:from:)`.
- **Dois apps abertos.** Um segundo Timbro não consegue servir o socket (`alreadyRunning`): ele registra no log e segue gravando, sem extensão.
- **`install-host` apaga a pasta `ext-test`** de `~/Library/Application Support/Timbro` quando troca o manifesto de TESTE do ticket 12. Com isso, o e2e do ticket 12 (`pnpm run e2e` em `Extension/`) deixa de funcionar nesta máquina; o substituto é o e2e deste ticket.
- **Uid.** A recusa de conexão de outro uid é testada com o uid esperado trocado (`expectedUID`), porque abrir uma conexão como outro usuário pede `sudo`.
- **O que o e2e não cobre.** Meet de verdade com legendas e falantes (nem a extensão lê esses sinais ainda), o seu Firefox com o seu perfil, e o ícone sobre a barra do Firefox.
