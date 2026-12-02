# Roteiro da manhã · 02/12/2026

O que os construtores deixaram pronto durante a noite e o que só você consegue conferir. Siga na ordem: primeiro as checagens rápidas no Mac, depois as calls.

## Estado da `main`

| Ticket | Situação |
|---|---|
| 01 · Esqueleto do app | Integrado. Falta conferir com o mouse e a tela de verdade. |
| 02 · Prova de captura | Integrado com medições sem call. Faltam os cenários A1, A2, A5, A7 e A8. |
| 03 · Prova do Meet | Integrado com o B1. Faltam os cenários B2 a B9. |
| 04 · Prova dos motores | Integrado com voz sintética: WhisperKit e Parakeet passam, a diarização acertou as 3 vozes. Faltam o motor da Apple, as faixas reais e a call de 3 pessoas. |
| 05 · Microfone para Markdown | Integrado. Falta gravar 1 minuto de fala real. |
| 06 · Áudio da reunião | Integrado e testado com fontes falsas. Falta uma chamada real (WhatsApp ou um vídeo no Firefox). |
| 07 · Pausa e quedas | Integrado: pausa, repouso do Mac, disco cheio, troca de microfone. Falta desconectar um headset de verdade e aprovar o painel Pausado. |
| 08 · Recuperação e versões | Integrado. O `kill -9` com fontes falsas recupera a gravação ao reabrir. Falta o `kill -9` com captura real e aprovar os quatro painéis novos. |
| 09 · Separar participantes | Integrado com o FluidAudio. Com as 3 vozes sintéticas, o modelo real achou 3 grupos. Faltam o primeiro download real do modelo e a call de 3 pessoas. |
| 10 · Revisão de falantes | Integrado: janela própria, renomear, mover fala, ⌘S grava nova versão. Faltam as teclas e o VoiceOver de verdade, ouvir um trecho real e aprovar a janela. |
| 11 · Ponte no app | Integrado. Falta aprovar o painel e vincular num Meet de verdade. |
| 12 · Extensão do Firefox | Integrado e já funciona contra o app. Falta conferir na barra do seu Firefox. |
| 13 · Sinais de nome | Integrado. O e2e com a extensão real e um DOM sintético passou na `main` (64 de 64). Os seletores do Meet são palpites até a call. |
| 18 · Configurações | Integrado: Aparência, Arquivos (destino, prévia, **Manter áudio**), Instruções e Integrações com **Instalar ponte**, **Testar** e **Remover**. Feito sem as pranchas do Figma: falta aprovar as quatro abas. |
| 14, 15 e 17 | Em construção. Este roteiro ganha uma seção quando cada um for integrado. |

## 1. Permissões que você vai aceitar

Os agentes nunca aceitaram diálogos por você. Hoje eles aparecem na primeira vez:

- **Timbro.app:** Microfone, **Gravação de Áudio do Sistema** (o tap do ticket 06), acesso à pasta Documentos na primeira exportação e, talvez, Reconhecimento de Fala.
- **Terminal, para as provas:** Microfone, Gravação de Áudio do Sistema e Gravação de Tela (esta só para o método `sck`). Reconhecimento de Fala para o motor da Apple na prova A2.

Como o app é assinado com a sua identidade Apple Development, cada permissão é pedida uma vez e continua valendo nos próximos builds.

## 2. Checagens no Mac (cerca de 45 min)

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
5. **Modelo de vozes (ticket 09).** No painel de controles, clique **Baixar (21 MB)** uma vez, com a rede ligada. Esse é o primeiro download real do modelo. Confira se dá para digitar no campo **Nome da outra pessoa** com o Firefox em frente. Detalhes em [docs/evidencias/09/README.md](evidencias/09/README.md).
6. **Extensão (ticket 12).** Siga [docs/evidencias/12/README.md](evidencias/12/README.md): carregue a extensão pelo `about:debugging`, fixe o ícone, confira o tema claro e o escuro e os estados do popup.
7. **Configurações (ticket 18).** Abra com ⌘, ou pelo botão de ajustes do painel. Confira as quatro abas contra as pranchas 04 a 07. Em Integrações, **Testar** deve passar nos três itens, porque o host da ponte já está instalado.
8. **Gravação interrompida (ticket 08).** Durante uma gravação real, rode `kill -9` no Timbro e reabra com `make run`. Detalhes em [docs/evidencias/08/README.md](evidencias/08/README.md).
   - O painel **Gravação interrompida** deve aparecer sozinho.
   - **Processar o que foi gravado** deve salvar tudo até a queda.
9. **Revisão (ticket 10).** Depois de uma gravação com vozes separadas, clique **Revisar falantes** e siga o roteiro de [docs/evidencias/10/README.md](evidencias/10/README.md): setas, Espaço para ouvir, Return, ⌘S e Esc, e o VoiceOver com ⌘F5.
10. **Vínculo de verdade (ticket 11).** Com uma gravação em andamento, rode `make ext-run`, abra um Meet e clique em **Vincular esta aba**. O painel do Timbro deve dizer **Meet vinculado · Firefox**. Detalhes em [docs/evidencias/11/README.md](evidencias/11/README.md).
11. **Motor da Apple (ticket 04).** Siga a seção 3 de [spikes/engines/ROTEIRO.md](../spikes/engines/ROTEIRO.md): um comando, que pode pedir Reconhecimento de Fala, mede a Apple nas mesmas faixas sintéticas dos outros motores.

## 3. Calls do dia

Uma call de 15 minutos com 3 pessoas, **todas com fones**, cobre as provas e os tickets que dependem de voz real. Avise os participantes de que a call será gravada. Gravações, `.md` e sinais de call real ficam em `~/TimbroProvas/`, nunca no git.

1. **Provas de captura e do Meet (tickets 02 e 03).** Leiam o roteiro de [docs/PROVAS.md](PROVAS.md#roteiro-falado).
   - Captura: [spikes/capture/ROTEIRO.md](../spikes/capture/ROTEIRO.md) traz os comandos de A1 a A8.
   - Meet: [spikes/meet-signals/ROTEIRO.md](../spikes/meet-signals/ROTEIRO.md) traz B2 a B9.
2. **O app de verdade na mesma call (tickets 09 e 13).**
   - Grave pelo Timbro com a aba vinculada e as legendas do Meet ligadas.
   - Antes de encerrar, copie o `sinais.jsonl`, como diz [docs/evidencias/13/README.md](evidencias/13/README.md).
   - Depois, confira no `.md` se saíram **Participante 1, 2 e 3**, como em [docs/evidencias/09/README.md](evidencias/09/README.md).
   - Anote só as contagens.
3. **Prova dos motores (ticket 04).** As faixas da call alimentam a seção 4 de [spikes/engines/ROTEIRO.md](../spikes/engines/ROTEIRO.md).
4. **Depois da call.** Abra as sessões dos tickets 02 e 03 e diga que as gravações estão em `~/TimbroProvas/`. Elas rodam a análise, ajustam os seletores do Meet e completam os resultados.

## 4. Decisões pequenas, quando der

- **Painel com a extensão conectada e nenhuma aba vinculada (ticket 11).** Hoje mostra "Sem extensão", o que não é bem verdade. Proposta: um terceiro texto, **Extensão conectada**. Diga sim ou outro texto.
- **Painel Pausado (ticket 07).** Foi feito em código, sem comparar com o quadro 6-99 do Figma. Confira `docs/evidencias/07/telas/05e`, `05f` e `05g`.
- **Painéis de recuperação e de pasta indisponível (ticket 08).** Confira `docs/evidencias/08/telas/20` a `22`.
- **Janela Revisar falantes (ticket 10).** Confira `docs/evidencias/10/telas/`.
- **Abas de Configurações (ticket 18).** Confira `docs/evidencias/18/abas/`. Com a janela inativa, o interruptor ligado aparece cinza; a cor de destaque, verde, só aparece na janela de verdade.
- **Controles com nome e modelo (ticket 09).** O painel ganha o campo do nome e a linha do modelo, e fica com 242 pt de altura. Confira `docs/evidencias/09/telas/14` a `19`.
- **Escopo da captura sempre visível (ticket 06).** Hoje o aviso "Todo o áudio do Firefox: outras abas com som entram na gravação" aparece no menu do chip e na dica do mouse. Deixá-lo fixo no painel custa uns 28 pt de altura. Recomendo manter como está.
- **Tela de permissão (ticket 06).** Ganhou o link **Abrir Ajustes do Mac** e ficou com 198 pt de altura, contra 182 no quadro. Confira em `docs/evidencias/06/telas/09-permissao-audio-do-sistema.png`.

## 5. Decisões que podem esperar

- Formato do modo API (Q5) e contrato do Harness (Q6), antes dos tickets 21 e 22.
- Chaves da AMO para assinar a extensão, no ticket 15.
