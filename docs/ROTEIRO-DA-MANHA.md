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
| 11 · Ponte no app | Integrado. O e2e com a extensão real passou na `main` (49 de 49). Falta aprovar o painel e vincular num Meet de verdade. |
| 12 · Extensão do Firefox | Integrado e já funciona contra o app. Falta conferir na barra do seu Firefox. |
| 07, 09 e 13 | Em construção. Este roteiro ganha uma seção quando cada um for integrado. |

## 1. Permissões que você vai aceitar

Os agentes nunca aceitaram diálogos por você. Hoje eles aparecem na primeira vez:

- **Timbro.app:** Microfone, **Gravação de Áudio do Sistema** (o tap do ticket 06), acesso à pasta Documentos na primeira exportação e, talvez, Reconhecimento de Fala.
- **Terminal, para as provas:** Microfone, Gravação de Áudio do Sistema e Gravação de Tela (esta só para o método `sck`). Reconhecimento de Fala para o motor da Apple na prova A2.

Como o app é assinado com a sua identidade Apple Development, cada permissão é pedida uma vez e continua valendo nos próximos builds.

## 2. Checagens rápidas no Mac (cerca de 25 min)

Na pasta do projeto:

```bash
cd /Users/kauanbarateli/Desktop/Aplicativos/Timbro
```

```bash
make run
```

1. **Ícone e painel (ticket 01).** Siga a seção "Para o Kauan conferir de manhã" de [docs/evidencias/01/README.md](evidencias/01/README.md): ícone sobre o Firefox em tela cheia, clique real abrindo o painel sem tirar o foco do Firefox, e as duas capturas com ⇧⌘5.
2. **Primeira gravação (ticket 05).** Siga [docs/evidencias/05/README.md](evidencias/05/README.md): grave 1 minuto falando, encerre e confira o `.md` em Documentos/Reuniões, com as falas como **Você**.
3. **Áudio da reunião (ticket 06).** Siga a seção "Para o Kauan conferir de manhã" de [docs/evidencias/06/README.md](evidencias/06/README.md). O mais rápido é um vídeo com fala no Firefox: escolha **Firefox** no chip **Áudio da reunião**, grave 30 s e confira as falas do vídeo como **Participante 1**. Depois, se der, uma chamada curta de WhatsApp com alguém. Se o tap não funcionar, o mesmo roteiro mostra como trocar para o ScreenCaptureKit.
4. **Extensão (ticket 12).** Siga [docs/evidencias/12/README.md](evidencias/12/README.md): carregue a extensão pelo `about:debugging`, fixe o ícone, confira o tema claro e o escuro e os estados do popup.
5. **Vínculo de verdade (ticket 11).** Com uma gravação em andamento, rode `make ext-run`, abra um Meet e clique em **Vincular esta aba**. O painel do Timbro deve dizer **Meet vinculado · Firefox**. Detalhes em [docs/evidencias/11/README.md](evidencias/11/README.md). O host da ponte já está instalado em `~/Library/Application Support/Timbro/bin/`.
6. **Motor da Apple (ticket 04).** Siga a seção 3 de [spikes/engines/ROTEIRO.md](../spikes/engines/ROTEIRO.md): um comando, que pode pedir Reconhecimento de Fala, mede a Apple nas mesmas faixas sintéticas dos outros motores.

## 3. Calls do dia

Uma call de 15 minutos com 3 pessoas lendo o roteiro de [docs/PROVAS.md](PROVAS.md#roteiro-falado) cobre as três provas ao mesmo tempo. Avise os participantes de que a call será gravada.

1. **Prova de captura (ticket 02).** [spikes/capture/ROTEIRO.md](../spikes/capture/ROTEIRO.md) começa pelas permissões e pelo teste sem call, depois traz os comandos de A1 a A8.
2. **Prova do Meet (ticket 03).** [spikes/meet-signals/ROTEIRO.md](../spikes/meet-signals/ROTEIRO.md) explica como carregar a extensão de prova no seu Firefox e rodar B2 a B9.
3. **Prova dos motores (ticket 04).** As faixas da call alimentam a seção 4 de [spikes/engines/ROTEIRO.md](../spikes/engines/ROTEIRO.md): a transcrição de referência do trecho lido e a diarização das 3 vozes reais decidem o motor.
4. **Depois da call.** Abra as sessões dos tickets 02 e 03 e diga que as gravações estão em `~/TimbroProvas/`. Elas rodam a análise, ajustam os seletores e completam os resultados.

## 4. Decisões pequenas, quando der

- **Painel com a extensão conectada e nenhuma aba vinculada (ticket 11).** Hoje mostra "Sem extensão", o que não é bem verdade. Proposta: um terceiro texto, **Extensão conectada**. Diga sim ou outro texto.
- **Escopo da captura sempre visível (ticket 06).** Hoje o aviso "Todo o áudio do Firefox: outras abas com som entram na gravação" aparece no menu do chip e na dica do mouse. Deixá-lo fixo no painel custa uns 28 pt de altura. Recomendo manter como está.
- **Tela de permissão (ticket 06).** Ganhou o link **Abrir Ajustes do Mac** e ficou com 198 pt de altura, contra 182 no quadro. Confira em `docs/evidencias/06/telas/09-permissao-audio-do-sistema.png`.

## 5. Decisões que podem esperar

- Formato do modo API (Q5) e contrato do Harness (Q6), antes dos tickets 21 e 22.
- Chaves da AMO para assinar a extensão, no ticket 15.
