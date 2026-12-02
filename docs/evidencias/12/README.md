# Evidências do ticket 12 · Extensão Firefox: vincular esta aba

O agente que fez o ticket não tem gravação de tela nem acessibilidade e não aceita diálogos do macOS pelo Kauan. Por isso **não há gravação de tela do vínculo e da recarga**. No lugar dela:

- um e2e que dirige um Firefox de verdade (perfil novo, extensão como complemento temporário) contra o host da Prova B e confere, mensagem a mensagem, o que o host recebeu e o que o popup mostrou;
- imagens do popup em cada estado, tiradas pelo próprio Firefox (sem janela, sem tela), com o `popup.html`, o `popup.css` e o `render` do pacote.

**O que ainda é seu:** aprovar as imagens (último item do ticket) e conferir o ícone na barra do Firefox, que nenhuma captura sem a sua tela alcança. O roteiro está abaixo.

## O que está aqui

| Arquivo | O que prova |
|---|---|
| [`e2e.md`](e2e.md) | Resultado do e2e: handshake, vínculo, recarga, queda do host, `collect` e `link.revoked` do app, desvincular, navegar, fechar, outra aba, sem gravação, app fechado e ponte ausente. Uma linha por verificação, com o detalhe. |
| `make-test.txt`, `make-lint.txt` | Saída de `make test` (16 testes do `TimbroKit` e 213 da extensão) e de `make lint` (`swift format`, `tsc`, build e `web-ext lint` com 0 erros e 0 avisos), ambos com exit 0. |
| `popup-estados.png` | Os onze estados da tabela da especificação (8.5), mais a nota de falha ao vincular, lado a lado. |
| `popup-NN-<estado>.png` | O mesmo, um painel por arquivo, em 2x. |
| `pronto.png`, `vinculada.png`, `pausado.png`, `vinculada-em-outra-aba.png`, `fora-do-meet.png`, `sem-gravacao.png`, `app-fechado.png`, `ponte-indisponivel.png` | Capturas do popup **real** durante o e2e (página da extensão no Firefox, falando com o background e o host de verdade). |

## Reproduzir

Pela pasta `Extension/` (detalhes no [README da extensão](../../../Extension/README.md)):

```bash
pnpm run test-host:install
```

```bash
pnpm run e2e
```

```bash
pnpm run evidence:popup
```

```bash
pnpm run test-host:uninstall
```

O e2e usa a rede (abre `meet.google.com/abc-defg-hij`, um código falso) e leva uns 3 minutos: uma das verificações espera 32 s para provar que o background não dorme com a porta aberta. Abre o próprio Firefox, numa porta de Marionette livre, e só encerra o que abriu. Não toca no Firefox que estiver aberto com o seu perfil.

## O que o e2e provou que os testes de unidade não provavam

- **A event page não dorme com a porta nativa aberta.** Com `extensions.background.idle.timeout` em 5 s, o background ficou vivo por 32 s, sem reconexão e com o `ping` saindo.
- **O host morrendo é absorvido.** O popup passa por "Desconectado", o Firefox abre outro host em 1 s e o vínculo é retomado com o **mesmo `linkId`**, sem clique.
- **O selo do ícone some quando a aba recarrega** (o Firefox zera o selo por aba na navegação). O script de conteúdo, ao acordar, faz o controlador pôr o selo de volta. O e2e pegou isso.
- **`link.revoked` e Desvincular deixavam o popup em "Vinculada em outra aba"** porque o controlador guardava o `linkId` do app depois de apagar o vínculo local. O e2e pegou, e ficou um teste de unidade para isso.
- **O Firefox esconde a URL de abas fora das permissões da extensão.** Uma aba vinculada que sai do Meet chega ao background sem URL; isso conta como `navigated`.

## Para o Kauan conferir de manhã

Você precisa de rede e de uma reunião do Meet à mão (pode ser uma call real; a extensão ainda não lê a página, só vincula).

Desde 02/12 a extensão [vincula sozinha](../11/README.md#vínculo-automático-d8-0212) quando o app grava o áudio do Firefox. O host de teste abaixo não informa a origem da gravação, então os passos com o clique seguem valendo.

1. Registre o host de teste no lugar da ponte (o app ainda não existe). Não mexe no manifesto da Prova B:

   ```bash
   pnpm --dir Extension run test-host:install
   ```

2. Gere a extensão:

   ```bash
   pnpm --dir Extension run build
   ```

3. No Firefox, abra `about:debugging#/runtime/this-firefox`, clique em **Carregar extensão temporária…** e escolha `Extension/dist/manifest.json`. (`make ext-run` faz o mesmo num perfil novo, sem o seu perfil.)
4. Fixe o ícone: menu de extensões (peça de quebra-cabeça) › Timbro › **Fixar na barra**. Confira o ícone com o tema claro e com o escuro: o glifo tem que aparecer escuro numa barra clara e branco numa escura.
5. Abra `https://meet.google.com/` numa reunião e clique no ícone:
   - O popup deve mostrar **Conectando à ponte…** por um instante e depois **Pronto para vincular.**
   - **Vincular esta aba** → **Vinculada à gravação**, com o contador, e o ícone ganha um ponto (o selo) nessa aba.
   - Recarregue a aba (⌘R): o popup continua **Vinculada**, sem novo clique, e o selo volta.
   - Se o Firefox pedir a permissão de `meet.google.com`, aceite. (Desde o Firefox 127 ela vem concedida. Se você a tiver revogado em `about:addons`, o popup pede de novo ao clicar em Vincular. Esse pedido está escrito e testado com um navegador falso, mas nunca rodou no Firefox: em todas as execuções do e2e a permissão já estava concedida. Se algo estranho aparecer aí, é o primeiro suspeito.)
6. Mude o "app" e veja o popup acompanhar. O host de teste responde pelo que você definir:

   ```bash
   HOST="$HOME/Library/Application Support/Timbro/ext-test/timbro-spike-host"
   ```

   ```bash
   "$HOST" modo idle
   ```

   Depois **Reconectar** (ou espere o estado mudar): **Inicie a gravação no Timbro para vincular.** Volte com:

   ```bash
   "$HOST" modo normal
   ```

   O mesmo vale para `modo app_closed` (**Abra o Timbro.**, e ele volta sozinho quando você põe `normal`). Para pausar, pegue o `linkId` em `~/TimbroProvas/B/<cenário>/sinais.jsonl` (o `link.request`) e rode `"$HOST" push '{"v":1,"type":"collect","linkId":"…","enabled":false}'`: **Gravação pausada. Sinais suspensos.**
7. Feche a aba vinculada, ou navegue para outra página: o `link.close` aparece no `sinais.jsonl` com `tab_closed` ou `navigated`.
8. Abra `popup-estados.png` e as imagens `popup-NN-*.png` e diga se o painel está aprovado, com o que mudar.
9. Para desfazer o registro do host de teste:

   ```bash
   pnpm --dir Extension run test-host:uninstall
   ```

## O que esta verificação não cobre

- O DOM de verdade do Meet: o script de conteúdo está inerte, e os sinais de nome são do ticket 13. O estado **Sem sinal de nomes** já está pronto no popup e no controlador (testado), mas só aparece quando o observador do ticket 13 se anunciar; hoje ele nunca dispara.
- O app de verdade: o host da Prova B responde o mínimo do contrato. A ponte e o Vínculo do app são do ticket 11; o critério "funciona contra o app" continua aberto.
- O ícone e o popup ancorado na barra do Firefox. As imagens são do painel, não da janela do navegador.
- O pedido de permissão de `meet.google.com` pelo popup (ver o passo 5): só testado com um navegador falso.
- O Chrome: fica para depois do piloto.
