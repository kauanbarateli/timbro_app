# 42 · Limpeza local sem o Claude

**Status:** feito (a primeira reunião real com a limpeza ligada é do Kauan)

Contexto: [especificação](../ESPECIFICACAO.md) (seções 7, 11 e 11.1) · [estudo do VoxtMini](../estudos/voxtmini.md) (seções 2.6, 2.7 e 4) · [ticket 21](21-modo-api.md) · [ticket 24](24-organizar-com-o-claude.md) · [ticket 26](26-organizacao-de-reunioes-longas.md) · [ticket 29](29-orientacoes-para-o-claude.md) · [ticket 30](30-organizacao-mais-rapida.md) · [backlog](../BACKLOG.md) · [glossário](../../CONTEXT.md) · [regras para agentes](../../AGENTS.md)

**Por quê.** Com **Organizar com o Claude** desligado, que é o padrão de quem instala pela página (D20), o `.md` sai cru, com "hum", "né" e frases recomeçadas. O macOS 26 traz um modelo de linguagem no próprio Mac (Foundation Models, o do Apple Intelligence): sem custo, sem chave e sem rede. Um modelo pequeno, porém, pode inventar ou mudar o sentido, e por isso a feature é medida antes e protegida por checagens a cada trecho.

**O que entrega.** Em **Configurações › Organização**, **Limpar a transcrição no Mac**: depois de salvar, o modelo da Apple tira hesitações como "hum", "né" e "tipo", aplica autocorreções ("terça, não, quarta" vira "quarta") e pontua, fala por fala, e o `.md` passa a usar o texto limpo. Quem fala e os horários não mudam. Vale só com a organização pelo Claude desligada: com o Claude ligado, ele já limpa.

## Desenho

- **Medida antes de construir**, em [evidencias/42/medicoes.md](../evidencias/42/medicoes.md):
  - a disponibilidade do modelo neste Mac (`SystemLanguageModel.default.availability`);
  - um conjunto sintético em pt-BR, versionado, de falas curtas com hesitações, autocorreções, números, nomes e termos, de duas pessoas, cada uma com a saída limpa esperada, e outro de reserva, que não serve para ajustar o pedido;
  - as checagens do VoxtMini (sobrou "hum", perdeu autocorreção, inventou mais de um token, trocou de idioma, copiou o exemplo), mais nomes, termos e números preservados e razão de tamanho;
  - variantes de pedido (com e sem exemplo, instruções diferentes) e o limite sem modelo, só com regras, como referência;
  - a vazão com a reunião longa inventada e o maior trecho que cabe na janela de contexto.
- **Modelo atrás de um protocolo.** O de verdade é o `SystemLanguageModel` da Apple, só no Mac; os testes e o modo falso trocam por um falso. Nada de Claude, API ou nuvem.
- **Unidade.** A fala (`Utterance`); uma fala longa vai em pedaços cortados em fim de frase.
- **Guarda em tempo de execução.** As mesmas checagens rodam em cada pedaço, sem a saída esperada: sobrou hesitação, perdeu a troca de uma autocorreção, inventou mais de um token, mudou a ordem ou apagou conteúdo que não é muleta, perdeu negação, pergunta, nome, termo ou número, trocou de idioma, copiou o exemplo ou ficou vazio. Um pedaço que falha fica com o texto original.
- **Caminho.** O `.md` da transcrição é salvo primeiro, como hoje. A limpeza roda em seguida, no mesmo jeito da organização pelo Claude: o painel salvo diz **Limpando no Mac…**, e o `.md` é trocado pela versão limpa. A fila espera enquanto outra reunião grava ou é processada, para não disputar o motor neural com a transcrição (próxima versão, pelas regras de `exportacoes.json`; um arquivo editado por fora fica, e a limpa sai em "<Título> (limpo).md"). O andamento fica em `limpeza.json`, na pasta da sessão: depois de fechar o app ou de um `kill -9`, ela continua de onde parou.
- **Transcrever de novo** (ticket 43, integrado enquanto este andava): o texto novo vai ao Claude ou, sem ele, entra na limpeza no lugar do anterior; se a nova transcrição não sai, a limpeza do texto salvo continua.
- **Saída.** O `documento.json` guarda o texto como foi reconhecido (`text`) e o limpo (`cleanedText`) de cada fala. O `.md` usa o limpo. A revisão de falantes continua mostrando o reconhecido (ela é do ticket 43).
- **Falha.** Se o modelo não está disponível ou falha, fica o `.md` da transcrição, e o painel diz, sem pedir ação.
- **Congelamento.** `LocalInstructions.localCleanup` é congelada no manifesto ao iniciar a gravação, como as outras instruções, e vale na recuperação. Se a organização pelo Claude vale na hora de salvar, a limpeza local não roda.
- **Padrão.** A opção vem desligada, a menos que a medição mostre no máximo 1 falha em 20 casos e zero conteúdo inventado; aí pode vir ligada quando o modelo estiver disponível. Indisponível, aparece desligada e explicada.
- **Modo falso.** `TIMBRO_FAKE_LOCAL_CLEANUP=ok|slow|unavailable|bad|fail` na abertura, `session cleanup-<modo>` em tempo real, campos no `dump-state`, capturas no `--render-settings` e no `--render-states` e rótulos para o VoiceOver.

**Bloqueado por.** 36, que anda em paralelo: a medição deste ticket tem o próprio conjunto de limpeza e não depende do `make eval`. **Trilha 3 · AFK · 1,5 dia.** **Toca:** um módulo novo em `TimbroKit/Cleanup`, `Session.swift` (o que roda depois de salvar), `SessionDocument` (o texto limpo), `MarkdownRenderer`, `LocalInstructions`, `Preferences` e `SettingsModel`, Configurações › **Organização**, o painel de arquivo salvo, `DebugCleanup.swift` e o `dump-state`, e a especificação. O `make update` não recusa com a limpeza em andamento: o que já foi limpo fica anotado, e o app reaberto continua de onde parou. **Não toca** a seção Transcrição, o preparo do áudio nem a revisão; da ação de transcrever de novo, só a ligação com a limpeza.

## Critérios de aceite

- [x] A medição fica registrada: disponibilidade, conjunto sintético versionado (com o de reserva), checagens, variantes, vazão por hora de reunião, trecho que cabe na janela e a decisão do padrão pela regra.
- [x] Em Configurações › Organização, a opção **Limpar a transcrição no Mac** fica desligada e explicada quando o modelo não está disponível, e esmaecida e explicada quando o Claude organiza.
- [x] O padrão segue a regra da medição.
- [x] A limpeza roda só com a organização pelo Claude desligada, com a escolha congelada no início da gravação, também na recuperação depois de uma queda.
- [x] A guarda roda em cada trecho: o que falha fica com o texto original. Com o modelo indisponível ou falhando, o texto original fica e o painel avisa.
- [x] **Transcrever de novo** limpa o texto novo, com a escolha da gravação, e não perde a limpeza do anterior se não sai.
- [x] Quem fala e os horários ficam. O `documento.json` guarda o original e o limpo, e o `.md` usa o limpo.
- [x] O painel salvo mostra **Limpando no Mac…** e o resultado.
- [x] Modo falso, `dump-state`, capturas e rótulos de acessibilidade.
- [x] `docs/evidencias/42/verificar-fluxo.sh` passa numa cópia isolada do app, com `kill -9` no meio da limpeza.
- [x] `make test` e `make lint` passam.
- [ ] **A primeira reunião real com a limpeza ligada é do Kauan.**

## Resultado (05/12)

- O modelo do Apple Intelligence está disponível neste Mac (M5, macOS 27.2.1).
- A opção **vem desligada**: no conjunto de 56 falas sintéticas, nada inventado chegou ao arquivo, mas o pedido escolhido falhou em 10 (17,9%) e o melhor, em 7 (12,5%), acima de 1 em 20. A falha mais comum é a autocorreção não aplicada; a escolhida aplica 5 das 12.
- Uma hora de reunião leva uns 5 minutos para limpar, com o Mac disputado por outras sessões.

## Evidência

`docs/evidencias/42/`: a medição, o conjunto sintético, o roteiro do modo falso numa cópia isolada, as capturas e `make test` e `make lint`. Nenhum texto de reunião real.
