# Roteiro da manhã · 02/12/2026

O que os construtores deixaram pronto durante a noite e o que só você consegue conferir. Siga na ordem: primeiro as checagens no Mac, depois as calls e, no fim do dia, a instalação de vez. A ordem por dia, com o tempo de cada bloco, está no [cronograma](CRONOGRAMA.md).

## Estado da `main`

| Ticket | Situação |
|---|---|
| 01 · Esqueleto do app | Integrado. Falta conferir com o mouse e a tela de verdade. |
| 02 · Prova de captura | Integrado com medições sem call. Faltam os cenários A1, A2, A5, A7 e A8. |
| 03 · Prova do Meet | Integrado com o B1. Faltam os cenários B2 a B9. |
| 04 · Prova dos motores | Integrado com voz sintética: WhisperKit e Parakeet passam, a diarização acertou as 3 vozes. O motor da Apple, que o app usa hoje, foi medido às 07h e **reprova com 3 vozes** (17% e 20% de WER, omite falas inteiras); com 1 voz passa (7% a 10%). Faltam as faixas reais e a call de 3 pessoas. |
| 05 · Microfone para Markdown | Integrado. Falta gravar 1 minuto de fala real. |
| 06 · Áudio da reunião | Integrado. O tap gravou uma reunião real no Meet pelo Firefox às 09h10, e o ScreenCaptureKit grava um Firefox de teste. Falta uma chamada de WhatsApp. |
| 07 · Pausa e quedas | Integrado: pausa, repouso do Mac, disco cheio, troca de microfone. Falta desconectar um headset de verdade e aprovar o painel Pausado. |
| 08 · Recuperação e versões | Integrado. O `kill -9` com fontes falsas recupera a gravação ao reabrir. Falta o `kill -9` com captura real e aprovar os quatro painéis novos. |
| 09 · Separar participantes | Integrado. Você baixou o modelo às 09h10. Pelo tap de verdade, as 3 vozes sintéticas saíram em 3 grupos, com 91% da fala no grupo certo e nada no errado. Dois minutos da sua reunião saíram num grupo só, e você lembra de uma pessoa, talvez duas: inconclusivo. Falta a call de 3 pessoas com gabarito. |
| 10 · Revisão de falantes | Integrado: janela própria, renomear, mover fala, ⌘S grava nova versão. Faltam as teclas e o VoiceOver de verdade, ouvir um trecho real e aprovar a janela. |
| 11 · Ponte no app | Integrado. Falta aprovar o painel e vincular num Meet de verdade. |
| 12 · Extensão do Firefox | Integrado e já funciona contra o app. Falta conferir na barra do seu Firefox. |
| 13 · Sinais de nome | Integrado. O e2e com a extensão real e um DOM sintético passou na `main` (64 de 64). Os seletores do Meet são palpites até a call. |
| 18 · Configurações | Integrado: Aparência, Arquivos (destino, prévia, **Manter áudio**), Instruções e Integrações com **Instalar ponte**, **Testar** e **Remover**. A janela passou a seguir a aparência do macOS e ganhou a aba **Geral** com **Abrir ao iniciar sessão** (decisões de 02/12). Feito sem as pranchas do Figma: falta aprovar as cinco abas nos dois temas. |
| 14 · Sugestão de nomes | Integrado: o algoritmo da seção 9 sugere o nome de cada grupo a partir dos sinais do Meet, e o nome entra no primeiro `.md`. Com 24 reuniões sintéticas, acertou 52 de 52 sugestões, cobrindo 71% da fala remota. **Não é a Prova B:** falta o replay com a gravação real da call. O modo falso já mostra o nome sugerido no app e uma **Alternativa** na revisão. |
| 15 · Instalação | Integrado: `make install` e `make uninstall` (Timbro em `/Applications`), `make ext-package` e `make ext-sign` (XPI não listado). Testado só em pastas descartáveis. Falta o que é seu: chaves da AMO, assinar, instalar e reiniciar o Mac (seção 3). |
| 17 · Ícones e Aparência | Integrado: cinco formatos do ícone (Redondo, Pílula, Quadrado, Orbe, Timbro) com a amplitude real, poses fixas com Reduzir Movimento e a aba Aparência. Faltam o Instruments, a gravação de tela e aprovar contra as pranchas. |
| 19 · Acessibilidade e acabamento | A parte sem você está integrada: Tab, Espaço e Return em todo botão do painel, anel de foco, anúncios do VoiceOver, ícone de volta ao monitor religado. Também corrigiu um teste que mexia na posição do seu ícone. As propostas de acabamento P1 a P9, que você aprovou em 02/12, estão aplicadas. As sobras (spinner do Preparando em Core Animation, seleção do campo de nome e contorno com Aumentar Contraste nas Configurações) entraram em 02/12, e o fluxo de regressão do ticket rodou de novo até o fim. Faltam o VoiceOver de verdade, dois monitores físicos e olhar o acabamento no seu Mac. |
| 23 · Motor Parakeet | Integrado: Configurações › Instruções escolhe entre **Apple** (padrão) e **Parakeet v3**. O motor fica congelado na gravação, e sem o modelo a sessão sai pela Apple com aviso. Numa gravação real com o ScreenCaptureKit e a faixa sintética de 3 vozes, o Parakeet fez 4,7% a 6,5% de WER e a Apple 14,8%. O modelo já está na pasta do app, copiado do cache da prova. Falta conferir o botão **Baixar** e decidir o padrão depois da call. |
| 22 · Modo Harness | Conector MCP só de leitura: o Claude Desktop e o Claude Code listam, leem e buscam as reuniões salvas, e **Configurações › Integrações** instala e remove. Testado numa pasta pessoal descartável, com reuniões inventadas. Falta o que é seu: instalar no seu Claude Desktop e pedir um resumo (item 14 da seção 2). |

## 1. Permissões que você vai aceitar

Os agentes nunca aceitaram diálogos por você. Conferido às 07h, depois que você liberou as primeiras:

- **Timbro.app:** Microfone, Gravação de Tela e Gravação de Áudio do Sistema liberados. Às 09h10 o tap padrão gravou 1 min 31 s de uma reunião real no Meet pelo Firefox: som da reunião em quase todas as amostras e `.md` salvo (contagens em `docs/evidencias/06/README.md`, o arquivo em `~/TimbroProvas/tap/`). Falta o acesso à pasta Documentos, pedido na primeira exportação.
- **Abra o Timbro da `main` com `make run`.** Às 09h o Timbro aberto era um build antigo, de uma worktree de agente: o Spotlight e o Finder acham várias cópias do `Timbro.app` até o `make install`.
- **Claude (o app que roda os agentes), para as provas:** Microfone e Gravação de Tela já estão liberados. A Gravação de Áudio do Sistema vai ser pedida quando um agente testar o tap. Acessibilidade e Reconhecimento de Fala ainda não foram pedidas; o motor da Apple rodou sem pedir.
- **Gravação real com o ScreenCaptureKit:** o Timbro de verdade grava uma aba do Firefox e salva o `.md`. O silêncio que aparecia em metade das rodadas vinha de um filtro que pegava um só processo do Firefox (o seu e o de teste têm o mesmo identificador). Está corrigido e conferido na `main` com `docs/evidencias/06/verificar-captura-real.sh`: som em 9 de 10 e 9 de 9 amostras. Com o ScreenCaptureKit, o som de um segundo Firefox aberto também entra na faixa da reunião.
- Com fones com fio, o som tocado no Mac não chega ao microfone: o teste do microfone (item 2 da seção 2) precisa da sua voz.

Como o app é assinado com a sua identidade Apple Development, cada permissão é pedida uma vez e continua valendo nos próximos builds.

## 2. Checagens no Mac (cerca de 1h30)

Na pasta do projeto:

```bash
cd /Users/kauanbarateli/Desktop/Aplicativos/Timbro
```

```bash
make run
```

1. **Ícone e painel (ticket 01).** Siga a seção "Para o Kauan conferir de manhã" de [docs/evidencias/01/README.md](evidencias/01/README.md): ícone sobre o Firefox em tela cheia, clique real abrindo o painel sem tirar o foco do Firefox, e as duas capturas com ⇧⌘5.
2. **Primeira gravação (ticket 05).** Siga [docs/evidencias/05/README.md](evidencias/05/README.md): grave 1 minuto falando, encerre e confira o `.md` em Documentos/Reuniões, com as falas como **Você**.
3. **Áudio da reunião (ticket 06).** Siga a seção "Para o Kauan conferir de manhã" de [docs/evidencias/06/README.md](evidencias/06/README.md). O mais rápido é um vídeo com fala no Firefox: escolha **Firefox** no chip **Áudio da reunião**, grave 30 s e confira as falas do vídeo como **Participante 1**. Se o tap não funcionar, o mesmo roteiro mostra como trocar para o ScreenCaptureKit.
4. **Pausa, repouso e headset (ticket 07).** Siga a seção "Para o Kauan conferir de manhã" de [docs/evidencias/07/README.md](evidencias/07/README.md):
   - desconecte o headset no meio de uma gravação e confira o aviso **Microfone trocado**;
   - pause 15 s e confira que a duração do `.md` não conta a pausa;
   - ponha o Mac em repouso com uma gravação aberta.
5. **Modelo de vozes (ticket 09).** Baixado por você às 09h10. Falta conferir se dá para digitar no campo **Nome da outra pessoa** com o Firefox em frente. Detalhes em [docs/evidencias/09/README.md](evidencias/09/README.md).
6. **Extensão (ticket 12).** Siga [docs/evidencias/12/README.md](evidencias/12/README.md): carregue a extensão pelo `about:debugging`, fixe o ícone, confira o tema claro e o escuro e os estados do popup.
7. **Configurações (ticket 18).** Abra com ⌘, ou pelo botão de ajustes do painel. Confira as abas contra as pranchas 04 a 07. Em Integrações, **Testar** deve passar nos três itens, porque o host da ponte já está instalado.
   - **Tema:** com a janela aberta, troque Ajustes do Sistema › Aparência entre claro e escuro. A janela muda na hora; a faixa de abas e as prévias ficam escuras, e o painel e o ícone flutuante não mudam. Confira também a cor dos interruptores com a janela ativa e as abas ao lado dos botões do semáforo.
   - **Geral:** pelo `make run`, **Abrir ao iniciar sessão** aparece parado, com o aviso de que, fora de Aplicativos, o Timbro não abre ao iniciar sessão. O teste de verdade é na seção 4.
   - **Aparência (ticket 17):** clique em cada um dos cinco formatos, use **Simular gravação** e depois **Usar este formato**. O ícone flutuante troca no mesmo lugar, e a escolha fica depois de fechar e abrir o app. Ligue Reduzir Movimento em Ajustes do Sistema › Acessibilidade › Tela e confira que o ícone gravando vira uma pose parada.
   - Checklist completo em [docs/evidencias/17/README.md](evidencias/17/README.md#o-que-falta-para-o-kauan).
8. **Gravação interrompida (ticket 08).** Durante uma gravação real, rode `kill -9` no Timbro e reabra com `make run`. Detalhes em [docs/evidencias/08/README.md](evidencias/08/README.md).
   - O painel **Gravação interrompida** deve aparecer sozinho.
   - **Processar o que foi gravado** deve salvar tudo até a queda.
9. **Revisão (ticket 10).** Depois de uma gravação com vozes separadas, clique **Revisar falantes** e siga o roteiro de [docs/evidencias/10/README.md](evidencias/10/README.md): setas, Espaço para ouvir, Return, ⌘S e Esc, e o VoiceOver com ⌘F5.
10. **Vínculo de verdade (ticket 11).** Rode `make ext-run`, abra um Meet nessa janela e inicie uma gravação no Timbro com **Áudio da reunião** em **Firefox**. Sem nenhum clique na extensão, o painel do Timbro deve dizer **Meet vinculado · Firefox** (D8). Detalhes em [docs/evidencias/11/README.md](evidencias/11/README.md).
11. **Motor Parakeet (ticket 23).** O modelo já está em `~/Library/Application Support/Timbro/Modelos/`, copiado do cache da prova, sem download. Em Configurações › Instruções, escolha **Parakeet v3**, grave 1 minuto falando e confira o `.md`. A escolha vale a partir da próxima gravação. Para conferir o botão **Baixar (469 MB)**, siga "O que não foi verificado" em [docs/evidencias/23/README.md](evidencias/23/README.md). Se quiser o melhor texto já na call, deixe o Parakeet escolhido antes de gravar.
12. **CPU do ícone (ticket 17).** Com uma gravação aberta e o painel recolhido, meça no Instruments (Time Profiler e Animation Hitches) cada um dos cinco formatos. O `top` estimou 4 a 5 pontos de um núcleo para a animação. Grave a tela dos cinco formatos gravando e da pose com Reduzir Movimento.
13. **Teclado, VoiceOver e monitores (ticket 19).** Siga "O que é seu" em [docs/evidencias/19/README.md](evidencias/19/README.md#o-que-é-seu): treze itens com o VoiceOver (⌘F5), a Navegação por teclado completa, Reduzir Movimento, dois monitores, o Firefox em tela cheia e o acabamento P1 a P9 (menus pelo teclado, saída do painel, Aumentar Contraste). O mais importante para as calls: com o Meet na frente, clique no ícone, aperte Esc e confira que digitar no chat do Meet volta a funcionar.

14. **Conector do Claude (ticket 22).** Grave com o `make run` uma reunião de teste de 1 minuto, só com a sua fala. Em Configurações › Integrações, clique **Instalar no Claude Desktop** e confirme no diálogo do Claude; ao voltar ao Timbro, o bloco deve mostrar **Instalado**. No Claude Desktop, peça: "Liste minhas reuniões do Timbro e resuma a mais recente". Se o macOS pedir ao Claude acesso a Documentos, permita. Confira o resumo contra o `.md` e marque o primeiro critério em [docs/tickets/22-modo-harness.md](tickets/22-modo-harness.md). Passo a passo e como desfazer em [docs/evidencias/22/README.md](evidencias/22/README.md#o-que-é-seu).

15. **Organizar com o Claude (ticket 24).** Numa reunião sua, ou 2 minutos falando uma pauta com uma decisão e uma tarefa com prazo. Em Configurações › Arquivos, o **Estado** deve dizer **Claude Code encontrado e com login**. Encerre a gravação: o painel diz **Organizando com o Claude…** e depois **Organizada pelo Claude.**, e o mesmo `.md` vira a versão organizada. Confira se o resumo, as decisões e as tarefas batem com o que foi dito e se nenhuma fala mudou de sentido, e diga se aprova o formato ([o exemplo sintético](evidencias/24/README.md)). Se falhar, o painel diz o motivo e oferece **Tentar de novo**. Gasta o seu plano. O interruptor vem ligado: vale para toda reunião salva, inclusive a da call da seção 3.

## 3. Calls do dia

Uma call de 15 minutos com 3 pessoas, **todas com fones**, cobre as provas e os tickets que dependem de voz real. Avise os participantes de que a call será gravada. Gravações, `.md` e sinais de call real ficam em `~/TimbroProvas/`, nunca no git.

1. **Provas de captura e do Meet (tickets 02 e 03).** Leiam o roteiro de [docs/PROVAS.md](PROVAS.md#roteiro-falado).
   - Captura: [spikes/capture/ROTEIRO.md](../spikes/capture/ROTEIRO.md) traz os comandos de A1 a A8.
   - Meet: [spikes/meet-signals/ROTEIRO.md](../spikes/meet-signals/ROTEIRO.md) traz B2 a B9.
2. **O app de verdade na mesma call (tickets 09 e 13).**
   - Antes, ligue **Manter áudio** em Configurações › Arquivos: a faixa da reunião fica na pasta da sessão, e a separação de vozes pode ser refeita e comparada com quem falou quando. Depois copie a pasta para `~/TimbroProvas/` e desligue de novo.
   - Grave pelo Timbro com a aba vinculada e as legendas do Meet ligadas.
   - Antes de encerrar, copie o `sinais.jsonl`, como diz [docs/evidencias/13/README.md](evidencias/13/README.md).
   - Depois, confira no `.md` se saíram três grupos, como em [docs/evidencias/09/README.md](evidencias/09/README.md). Com os sinais do Meet, os grupos que passarem no limiar já saem com o nome sugerido (ticket 14); os outros ficam **Participante N**.
   - Anote só as contagens.
3. **Prova dos motores (ticket 04).** As faixas da call alimentam a seção 4 de [spikes/engines/ROTEIRO.md](../spikes/engines/ROTEIRO.md).
4. **Depois da call.** Abra as sessões dos tickets 02 e 03 e diga que as gravações estão em `~/TimbroProvas/`. Elas rodam a análise, ajustam os seletores do Meet e completam os resultados.
   - A sessão do ticket 14 roda o replay real com `TIMBRO_REPLAY_DIR=~/TimbroProvas/B`, no formato de [docs/evidencias/14/README.md](evidencias/14/README.md), e calibra os atrasos e limiares.

## 4. Instalar de vez (ticket 15), por último

Deixe para o fim do dia, depois das checagens: o `make install` troca a ponte de desenvolvimento pela do `/Applications`. O passo a passo, com a tabela de erros, está em [docs/evidencias/15/README.md](evidencias/15/README.md#roteiro-para-você). Em resumo:

1. Crie as chaves em <https://addons.mozilla.org/developers/addon/api/key/> e deixe-as só no terminal ou no Keychain, nunca em arquivo.
2. Assine a extensão com `make ext-sign` e instale o `.xpi` assinado pelo `about:addons` do seu Firefox de uso diário.
3. Feche o Timbro e rode `make install`. Abra o Timbro de `/Applications` e confira **Testar** em Configurações › Integrações.
4. Em Configurações › Geral, **Abrir ao iniciar sessão** deve estar ligado e sem aviso: o Timbro instalado se registra na primeira abertura, e o macOS pode avisar que um item de início foi adicionado. Confira que o Timbro aparece em Ajustes do Sistema › Geral, nos itens de início de sessão. Se a aba disser que o macOS está bloqueando, use **Abrir Ajustes do Mac** e permita.
5. Reinicie o Firefox e depois o Mac. O Timbro deve abrir sozinho, e o vínculo num Meet deve funcionar sem nenhum `make` nem **Instalar ponte**.
6. Desligue o interruptor e confira que o Timbro sai da lista do macOS. Ligue de novo. Depois remova o Timbro pela lista do macOS, feche e abra o app: ele deve mostrar desligado e não se registrar sozinho.
7. Salve a captura do `about:addons` em `docs/evidencias/15/about-addons.png`.

Antes de um `make uninstall`, desligue **Abrir ao iniciar sessão** e use **Remover** no conector do Claude: o script não mexe em nenhum dos dois. Se depois de reinstalar o interruptor aparecer desligado, é só ligar. Para voltar à ponte de desenvolvimento depois do `make install`, rode `make uninstall` antes do `make install-host`.

## 5. Decisões pequenas, quando der

- **Painel com a extensão conectada e nenhuma aba vinculada (ticket 11).** Hoje mostra "Sem extensão", o que não é bem verdade. Proposta: um terceiro texto, **Extensão conectada**. **Kauan, 02/12:** em vez de mais um texto, perguntou se a extensão pode se vincular sozinha quando a gravação começa. **Feito:** a D8 mudou, e iniciar a gravação com o Firefox como origem vincula a aba da reunião sozinho.
- **Painel Pausado (ticket 07).** Foi feito em código, sem comparar com o quadro 6-99 do Figma. Confira `docs/evidencias/07/telas/05e`, `05f` e `05g`.
- **Painéis de recuperação e de pasta indisponível (ticket 08).** Confira `docs/evidencias/08/telas/20` a `22`.
- **Janela Revisar falantes (ticket 10).** Confira `docs/evidencias/10/telas/`.
- **Abas de Configurações (ticket 18).** Confira `docs/evidencias/18/abas/claro/` e `escuro/`. Duas escolhas minhas para você confirmar: a faixa de abas continua escura no tema claro, como nas pranchas, e a aba nova **Geral** vem antes das quatro das pranchas. Com a janela inativa, o interruptor ligado aparece cinza; a cor de destaque, verde, só aparece na janela de verdade.
- **Controles com nome e modelo (ticket 09).** O painel ganha o campo do nome e a linha do modelo, e fica com 242 pt de altura. Confira `docs/evidencias/09/telas/14` a `19`.
- **Escopo da captura sempre visível (ticket 06).** Hoje o aviso "Todo o áudio do Firefox: outras abas com som entram na gravação" aparece no menu do chip e na dica do mouse. Deixá-lo fixo no painel custa uns 28 pt de altura. Recomendo manter como está.
- **Motor padrão, depois da call (tickets 04 e 23).** Você decidiu preparar o Parakeet já, sem trocar o padrão. Ele está no app como segundo motor. Com as faixas reais da call, a sessão do ticket 04 mede Apple, Parakeet e WhisperKit em pt-BR de verdade. Aí você escolhe o padrão: Apple, Parakeet, ou um ticket novo para o WhisperKit `large-v3` turbo (1,6 GB), se o Parakeet errar o português do Brasil.
- **Ícones e aba Aparência (ticket 17).** Compare `docs/evidencias/17/quadros/` e `abas/` com as pranchas 04, 05, 08, 09 e 10. O Orbe é o ponto mais subjetivo.
- **Acabamento (ticket 19).** Nove propostas, de P1 a P9: respiro antes do botão em Gravando, hierarquia do Pausado por repouso, saída do painel mais rápida e sem animação no Esc, cursor branco no campo de nome, entre outras. **Kauan, 02/12: entram as nove.** Entraram, com antes e depois em [docs/evidencias/19/README.md](evidencias/19/README.md#aplicado--p1-a-p9-aprovadas-em-02122026). As duas sobras também entraram em 02/12: o spinner do **Preparando** passou para Core Animation e saiu da thread principal (P6), e a seleção de texto do campo de nome ganhou mais contraste (P4).
- **Tema da janela de Configurações (tickets 17 e 18).** As pranchas 04 a 07 são claras e a janela é escura. Por isso os cartões da Aparência ganharam uma faixa clara atrás do ícone. A janela muda para o tema claro? **Kauan, 02/12: segue a aparência do macOS** (claro ou escuro). **Feito:** capturas em `docs/evidencias/18/abas/`.
- **Abrir ao iniciar sessão (ticket 15).** Hoje você abre o Timbro depois de reiniciar o Mac. Se quiser que ele abra sozinho, vira um ticket pequeno, com a opção em Configurações. **Kauan, 02/12: sim, ligado por padrão, com a opção.** **Feito:** Configurações › Geral; falta o seu teste com o Timbro instalado (seção 4).
- **Tela de permissão (ticket 06).** Ganhou o link **Abrir Ajustes do Mac** e ficou com 198 pt de altura, contra 182 no quadro. Confira em `docs/evidencias/06/telas/09-permissao-audio-do-sistema.png`.

## 6. Decisões que podem esperar

- Modo API com chave (ticket 21): em andamento desde 02/12, para quem instala pela página organizar sem o seu login. Chrome e Chromium (ticket 20) também, e precisam que você instale os dois navegadores para o teste de verdade. Em 02/12 ficaram decididos o conector MCP (Q6, ticket 22) e a organização automática pelo Claude Code logado (Q5 e D19, ticket 24).
