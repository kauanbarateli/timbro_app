# 23 · Motor Parakeet selecionável

**Status:** feito, menos o download real pelo botão **Baixar** e uma gravação real curta com o Parakeet (último critério), que são seus. O WER do `ParakeetTranscriber` real sobre as faixas sintéticas é igual ao do spike nas quatro. Roteiro em [docs/evidencias/23/README.md](../evidencias/23/README.md).

Contexto: [especificação](../ESPECIFICACAO.md) · [provas](../PROVAS.md) · [resultados da A2](../provas/RESULTADOS-A2.md) · [backlog](../BACKLOG.md) · [glossário](../../CONTEXT.md) · [regras para agentes](../../AGENTS.md)

**Por quê.** O SpeechTranscriber da Apple, motor de hoje, reprova com 3 vozes sintéticas: 17,2% e 20,1% de WER, porque omite falas inteiras das vozes secundárias. O Parakeet v3 ficou entre 2,4% e 7,7%, processa 1 hora em 8 s e pesa 469 MB. Ele já roda pelo FluidAudio, que o app inclui desde o ticket 09. Decisão do Kauan em 02/12: preparar a troca já, **sem mudar o padrão até as faixas reais da call** decidirem.

**O que entrega.** O Parakeet v3 como segundo motor local, escolhido em Configurações. O modelo é baixado só por ação explícita. A Apple continua o padrão. A mesma gravação pode ser transcrita pelos dois motores, o que serve para comparar na call.

**Bloqueado por.** 04, 09, 18 (feitos). **Trilha 2 · AFK · 1 dia.** **Toca:** Processing (Transcriber), Configurações › Instruções, modelo de vozes (download), manifesto.

- [x] `ParakeetTranscriber` atrás da interface `Transcriber`, com falas e tempos que o `DocumentBuilder` já aceita (segmentar pelos tempos dos tokens e pelas pausas). Teste opcional com o modelo em cache (`~/Library/Application Support/FluidAudio/Models/parakeet-tdt-0.6b-v3`, baixado pela A2) sobre as faixas sintéticas de `~/TimbroProvas/A2/sintetico/`, com WER perto do medido no spike.
- [x] Escolha do motor em Configurações (preferência própria, padrão Apple). O Parakeet só fica escolhível com o modelo baixado, pelo botão **Baixar (469 MB)** com progresso, no padrão do modelo de vozes do ticket 09. Sem rede depois do download.
- [x] O motor é congelado ao iniciar a gravação, como as instruções (seção 7), e gravado no manifesto. **Tentar novamente** e a recuperação usam o motor congelado. Se o modelo sumir, o app volta à Apple e avisa no painel.
- [x] Atribuições exigidas pela licença CC-BY-4.0 da NVIDIA visíveis no app (especificação, seção 12: tela **Licenças**, ou um bloco em Configurações).
- [x] Fluxo falso (`--fake-session`) e evidência em `docs/evidencias/23/`. Se o Timbro tiver a Gravação de Áudio do Sistema, uma gravação real curta com o Parakeet. *(O fluxo falso e a evidência estão feitos; a gravação real curta é sua, no roteiro do README da evidência.)*

**Evidência.** Testes verdes, o WER do Parakeet no app sobre as faixas sintéticas, capturas da escolha do motor e do download.
