# Cronograma da sua parte · a partir de 02/12/2026

O código do piloto no Firefox está na `main`. O que falta passa por você: voz real, calls, a extensão no seu Firefox, aprovações e a instalação. Este cronograma põe tudo em ordem, com o tempo de cada bloco e o que ele destrava. Os detalhes de cada item estão no [roteiro da manhã](ROTEIRO-DA-MANHA.md) e nos READMEs das evidências.

Os dias são uma sugestão: o que importa é a ordem. Depois de cada bloco, avise nesta sessão. Eu repasso para a sessão certa e atualizo o roteiro.

| Quando | Bloco | Seu tempo | Destrava |
|---|---|---|---|
| Hoje, antes da próxima reunião | 1 · Extensão no seu Firefox | 15 min | Nomes do Meet no `.md` |
| Hoje, na próxima reunião | 2 · Primeira reunião com a extensão | 2 min a mais | Seletores do Meet de verdade |
| Hoje, quando der | 3 · Checagens sozinho | 45 min | Tickets 01, 05, 07, 08, 19 e 23 fechados |
| Hoje, quando der | 4 · Aprovações e decisões pequenas | 40 min | Telas e acabamento finais |
| Dia 2 | 5 · Call com 1 pessoa e WhatsApp | 45 min | Prova A (captura) |
| Dia 2 | 6 · Call com 3 pessoas | 1 h | Prova B, separação com gabarito, nomes, motor padrão |
| Dia 3 | 7 · Decidir com os resultados | 15 min | Padrões calibrados |
| Dia 3, no fim do dia | 8 · Instalar de vez | 30 min | Timbro e extensão sem `make` |
| Dias 4 e 5 | 9 · Piloto real (ticket 16) | 1 dia de uso | Piloto aprovado ou lista de correções |
| Depois | 10 · Chrome e modos API e Harness | 1 dia + decisões | Tickets 20, 21 e 22 |

## Hoje

### Bloco 1 · Extensão no seu Firefox (15 min, antes da próxima reunião)

**Por que os nomes não vieram.** O Timbro só sabe os nomes pelos sinais que a extensão lê na aba do Meet: lista de pessoas, quem está em destaque e legenda. Sem a extensão vinculada, a sessão não tem sinais, e todo mundo sai como **Participante N**.

1. Abra o Timbro da `main` (não pelo Spotlight, que acha cópias antigas):
   ```bash
   cd /Users/kauanbarateli/Desktop/Aplicativos/Timbro && make run
   ```
2. A ponte já está instalada (`make install-host`, às 09h02). Confira em Configurações › Integrações › **Testar**: os três itens passam.
3. Gere a extensão:
   ```bash
   pnpm --dir Extension run build
   ```
4. No seu Firefox, abra `about:debugging#/runtime/this-firefox`, clique em **Carregar extensão temporária…** e escolha `Extension/dist/manifest.json`. Fixe o ícone: peça de quebra-cabeça › Timbro › **Fixar na barra**.
   - Complemento temporário **some quando o Firefox fecha**. Até o bloco 8, repita este passo depois de reiniciar o Firefox.
   - Se a extensão já estava carregada de antes do vínculo automático, rode os passos 1 e 3 de novo e clique em **Recarregar** nela, no `about:debugging`. O vínculo automático precisa do Timbro e da extensão novos.

**Pronto quando** o popup, numa aba do Meet, mostra **Pronto para vincular** ou **Inicie a gravação no Timbro para vincular**.

### Bloco 2 · Primeira reunião com a extensão (2 min a mais, na próxima reunião)

Avise os participantes de que a reunião está sendo gravada.

1. Entre na reunião pelo Firefox. No Timbro: chip **Áudio da reunião** › **Firefox**, depois **Iniciar gravação**.
2. Não precisa clicar na extensão: ela vincula a aba da reunião sozinha. Confira no painel do Timbro **Meet vinculado · Firefox** (no popup, **Vinculada à gravação**).
   - Com duas abas de reunião abertas e nenhuma tocando som, ela não escolhe: o popup pede **Vincular esta aba**. O mesmo se a chave **Vincular automaticamente**, no pé do popup, estiver desligada, ou depois de você clicar em **Desvincular** nesta gravação.
3. Ligue as legendas do Meet (botão **CC**) e abra o painel **Pessoas** uma vez.
4. Antes de encerrar, com a gravação ainda aberta, guarde os sinais (a pasta da sessão é apagada depois):
   ```bash
   mkdir -p ~/TimbroProvas/sinais && cp "$(ls -td ~/Library/Application\ Support/Timbro/Sessoes/*/ | head -1)sinais.jsonl" ~/TimbroProvas/sinais/reuniao-$(date +%H%M).jsonl
   ```
5. Encerre. No `.md`, os grupos que passarem no limiar já saem com o nome. Os outros ficam **Participante N**, com a sugestão em **Revisar falantes**.

**Se o popup disser "Sem sinal de nomes" depois de 1 minuto**, ou os nomes não vierem, é esperado nesta primeira vez. Os seletores do Meet foram escritos sem o DOM de verdade, e só a B1 rodou (README do ticket 13). Me avise com o arquivo de `~/TimbroProvas/sinais/`: a sessão do ticket 03 ajusta `Extension/src/content/meet-selectors.ts` com ele. Nada disso entra no git.

### Bloco 3 · Checagens sozinho (45 min)

Na ordem do roteiro da manhã, seção 2. Precisa só do Mac e da sua voz.

| Item | Ticket | Tempo | O que fazer |
|---|---|---|---|
| 1 | 01 | 5 min | Ícone sobre o Firefox em tela cheia. O clique abre o painel sem tirar o foco. |
| 2 | 05 | 3 min | Grave 1 minuto falando e confira o `.md` com as falas como **Você**. |
| 11 | 23 | 5 min | Escolha **Parakeet v3** em Configurações › Instruções, grave 1 minuto e compare com o da Apple. |
| 4 | 07 | 8 min | Desconecte o headset gravando, pause 15 s e ponha o Mac em repouso com uma gravação aberta. |
| 8 | 08 | 5 min | `kill -9` no Timbro gravando, reabra com `make run` e clique **Processar o que foi gravado**. |
| 13 | 19 | 10 min | Com o Meet na frente: clique no ícone, aperte Esc e confira que o chat do Meet volta a receber o teclado. Depois o VoiceOver (⌘F5) no painel. |
| 9 | 10 | 5 min | Depois de uma gravação com vozes separadas: **Revisar falantes**, setas, Espaço, Return, ⌘S. |
| 12 | 17 | 20 min, opcional | Instruments (Time Profiler) com cada formato do ícone gravando. |

### Bloco 4 · Aprovações e decisões pequenas (40 min, quando quiser)

Olhar capturas e responder. Pode ser no celular, pelo GitHub.

- Painéis novos: Pausado (`docs/evidencias/07/telas/05e` a `05g`), recuperação e pasta indisponível (`08/telas/20` a `22`) e permissão (`06/telas/09`).
- Janela **Revisar falantes** (`10/telas/`), as quatro abas de Configurações (`18/abas/`) e os ícones (`17/quadros/`, `17/abas/`, comparando com as pranchas 04, 05, 08, 09 e 10).
- ~~Acabamento P1 a P9~~ e ~~decisões da seção 5 do roteiro~~: respondidas em 02/12 (entram as nove propostas; Configurações seguem a aparência do macOS; abre ao iniciar sessão; o vínculo automático do Meet virou a nova D8).

## Dia 2 · as calls

### Bloco 5 · Call com 1 pessoa e WhatsApp (45 min)

Fecha a Prova A (captura). Comandos em [spikes/capture/ROTEIRO.md](../spikes/capture/ROTEIRO.md).

1. Preparo, uma vez: seção 1 do roteiro da captura (10 min).
2. Call combinada no Meet pelo Firefox, com 1 pessoa: blocos A1 a A6 (17 min de gravação, com fones e sem fones, vídeo em outra aba, minimizada, troca de dispositivo e pausas).
3. Chamada de WhatsApp, o A7 (5 min). Ela também fecha o último critério do ticket 06.
4. A8: grave qualquer reunião longa do dia a dia (sem tempo a mais seu).

**Depois:** me avise que as gravações estão em `~/TimbroProvas/A/`. A sessão do ticket 02 roda a análise e fecha os resultados da Prova A.

### Bloco 6 · Call com 3 pessoas (1 h, todas com fones)

Fecha a Prova B (nomes) e alimenta a separação de vozes com gabarito, a sugestão de nomes e a escolha do motor. Participantes com nomes de exibição fixos: você, **Teste B** e **Teste C**. Comandos em [spikes/meet-signals/ROTEIRO.md](../spikes/meet-signals/ROTEIRO.md). O texto que cada um lê está em [PROVAS.md](PROVAS.md#roteiro-falado).

1. **Antes (10 min).** Ligue **Manter áudio** em Configurações › Arquivos: a faixa da reunião fica guardada, e a separação pode ser refeita contra quem falou quando. Extensão carregada (bloco 1) e preparo da seção 0 do roteiro do Meet.
2. **Call 1 · B2, B3 e B4 (20 min).** Censo do DOM, turnos roteirizados e legendas. Grave a mesma call pelo Timbro, com a aba vinculada e a legenda ligada, e copie o `sinais.jsonl` antes de encerrar (bloco 2, passo 4).
3. **Call 2 · B5, B6 e B7 (15 min).** Tela compartilhada, nomes iguais e recarga da aba.
4. **Call 3 · B8 e B9 (15 min, 2 pessoas bastam).** Aba em segundo plano e extensão ociosa.
5. **Depois.** Copie a pasta da sessão do Timbro para `~/TimbroProvas/B/` e desligue **Manter áudio**.

**Depois:** me avise. Três frentes rodam sem você:
- a sessão do ticket 03 pontua a Prova B e ajusta os seletores do Meet;
- a do ticket 14 roda o replay real da sugestão de nomes (`TIMBRO_REPLAY_DIR=~/TimbroProvas/B`) e calibra atrasos e limiares;
- a medição dos motores (Apple, Parakeet e WhisperKit) nas faixas reais, com a transcrição de referência.

## Dia 3 · decidir e instalar

### Bloco 7 · Decidir com os resultados (15 min)

Chegam para você, cada um com a recomendação:
- **Motor padrão:** Apple, Parakeet, ou um ticket novo para o WhisperKit, se o Parakeet errar o português do Brasil.
- **Sugestão de nomes:** os limiares calibrados e se as sugestões continuam entrando direto no primeiro `.md` (Q2).
- **Separação de vozes:** a taxa de acerto com 3 pessoas reais e se precisa de ajuste.

### Bloco 8 · Instalar de vez (30 min, no fim do dia)

Passo a passo e tabela de erros no [README do ticket 15](evidencias/15/README.md#roteiro-para-você).

1. Crie as chaves em <https://addons.mozilla.org/developers/addon/api/key/> e deixe-as só no terminal ou no Keychain.
2. `make ext-sign` e instale o `.xpi` assinado pelo `about:addons` do seu Firefox. A extensão deixa de ser temporária.
3. Feche o Timbro e rode `make install`. Abra o Timbro de `/Applications` e confira **Testar** em Configurações › Integrações.
4. Reinicie o Firefox e depois o Mac. O vínculo num Meet deve funcionar sem `make` nenhum.
5. Salve a captura do `about:addons` em `docs/evidencias/15/about-addons.png`.

## Dias 4 e 5 · Piloto real (ticket 16)

Use o Timbro instalado no dia a dia, sem roteiro:
- Meet no Firefox com 3 ou mais pessoas;
- WhatsApp individual e em grupo.

A cada reunião, anote em uma linha o que deu errado. Os critérios de aceite estão na seção 16 da especificação. Eu junto as métricas de transcrição, separação e nomes em `docs/provas/RESULTADOS.md`. Cada critério passa ou vira ticket, e você decide se as sugestões de nome ficam ligadas.

## Depois do piloto

- **Ticket 20 · Chrome e Chromium (1 dia com você):** o mesmo roteiro do Firefox nos dois navegadores.
- **Tickets 21 e 22 · modos API e Harness:** esperam duas decisões suas, que podem ser tomadas a qualquer momento:
  - Q5: o formato do modo API, isto é, qual provedor e se sai áudio ou só texto;
  - ~~Q6: o contrato do Harness~~: decidido em 02/12, é um servidor MCP local que o Claude Desktop ou o Claude Code consomem com o seu login.
