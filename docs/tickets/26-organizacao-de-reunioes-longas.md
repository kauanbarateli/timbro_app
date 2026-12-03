# 26 · Organização de reuniões longas

**Status:** feito

Contexto: [especificação](../ESPECIFICACAO.md) (seção 11.1) · [ticket 24](24-organizar-com-o-claude.md) · [backlog](../BACKLOG.md) · [glossário](../../CONTEXT.md) · [regras para agentes](../../AGENTS.md)

**Por quê.** Em 03/12, uma reunião real (312 falas, cerca de 81 mil caracteres) não foi organizada. Ela vai em uma visão geral e 4 partes, e a conferência era tudo ou nada: na primeira tentativa a parte 3 foi recusada (`rejected.missingSections`), e no **Tentar de novo** a visão geral foi refeita do zero e a parte 1, que já tinha passado, foi recusada (`rejected.malformed`). Não houve tempo esgotado nem limite do plano: o Claude varia o formato de vez em quando. A resposta recusada não era guardada, então a linha exata se perdeu. Havia ainda um defeito silencioso: uma linha não numerada depois de uma fala ("(continua)", `---`, uma nota de lacuna repetida) era grudada no texto da fala.

**O que entrega.** Uma resposta fora do formato custa só uma repetição daquela chamada. A conferência tolera o que não perde nada e continua recusando o que perde fala. O que já passou fica guardado, e **Tentar de novo** continua da parte que falhou. Quando falha, o motivo fica localizável no Mac.

**Bloqueado por.** 24 e 21 (feitos). **Trilha 2 · AFK · 1 dia.** **Toca:** `TimbroKit/Organization` (organizador, conferência, instruções, registro), a fila e a `Session` em `TimbroKit/Session`, o painel de arquivo salvo (`App/Sources/Timbro/Controls`, `AppDelegate`, `RecordingController`), o Claude falso do modo de depuração (`App/Sources/Timbro/Debug*.swift`) e a especificação (5, 11.1, 12 e 13). Não muda Configurações nem revisão. Até os requisitos novos, o painel não mudava.

- [x] Uma chamada recusada (visão geral, reunião curta ou uma parte) é repetida até 2 vezes, com `effort` médio e uma nota genérica com a categoria da recusa. O cancelamento é respeitado. (Quais outras falhas repetem mudou com os requisitos novos, abaixo.)
- [x] A conferência aceita, numa parte, `## Transcrição` com complemento ou ausente quando a resposta começa direto em `###` ou numa fala; a fala antes do primeiro `###` entra no assunto em andamento; `- [12]`, `**[12]**` e `[12—14]`.
- [x] Réguas, `## Transcrição` repetido, notas de lacuna ou de fim e notas inteiras entre parênteses ou em itálico são ignoradas, sem grudar na fala.
- [x] Continuam recusados: número faltando, repetido ou fora de ordem, falas de pessoas diferentes juntas, fala resumida, resposta vazia ou sem `<<<FIM>>>`.
- [x] A visão geral conferida e as partes prontas ficam no `organizacao.json`, presas ao hash do pedido. **Tentar de novo** e a retomada ao reabrir não chamam de novo o que já passou; entrada mudada invalida. Registros antigos continuam sendo lidos.
- [x] O `organizacao.json` diz qual chamada falhou, a recusa, as tentativas e a linha recusada, sem texto; a última resposta recusada fica em `resposta-recusada.txt`, na pasta da sessão; o log público leva só categoria, chamada e tentativa.
- [x] As instruções das partes pedem a resposta começando em `## Transcrição`, seguida de um `###` (o em andamento, se continua), sem notas nem lacunas.
- [x] Testes com um Claude roteirizado, um modo do Claude falso com uma reunião longa inventada em que uma parte falha, tentativas no `dump-state`, `make test` e `make lint`.

## Requisitos novos (03/12, pedidos pelo Kauan)

> "Independente do tamanho da transcrição é importante ela vim toda organizada. Deve ser possível também enquanto a transcrição está sendo organizada, eu conseguir criar outra."

**Organizada até o fim, qualquer que seja o tamanho.** Desistir é o último recurso.

- [x] Uma chamada que não passa depois das repetições é dividida em metades, e cada metade é organizada do mesmo jeito, até o mínimo de 1 500 caracteres (e nunca abaixo de uma fala); por tempo esgotado, só duas vezes. A reunião curta recusada passa a ir em visão geral e partes. As divisões ficam guardadas: a retomada não repete o pedido que já se dividiu.
- [x] Acima de 96 000 caracteres de transcrição, o resumo, as decisões e as tarefas são feitos em blocos de até 48 000 e juntados numa chamada final. Um bloco recusado se divide; a junção recusada de vez é feita pelo próprio app.
- [x] Só encerram na hora as falhas que repetir não resolve: sem Claude Code, sem login, limite do plano, sem conexão, na API chave, acesso, crédito, gasto, limite de pedidos, URL, modelo ou pedido inválidos, e o cancelamento.
- [x] Teste com uma reunião inventada de mais de 3 h em que uma parte é recusada várias vezes e só passa dividida.

**Gravar outra reunião enquanto a anterior é organizada.**

- [x] Dá para começar outra gravação a qualquer momento depois de salva a anterior: pelo painel de arquivo salvo (**Nova gravação**) e pela barra de menus. A organização segue na fila, uma reunião de cada vez.
- [x] O resultado da anterior não toma o teclado nem troca o painel de gravação. Aparece no painel de arquivo salvo da gravação nova, e o aviso com **Tentar de novo** quando esse painel é fechado ou o painel abre.
- [x] A falha de organização de uma sessão anterior continua com **Tentar de novo**, também quando a gravação nova começa com a falha na tela.
- [x] Teste da `Session` e roteiro no modo falso, com capturas.

**O limite de 96 000 caracteres.** A reunião de 03/12 tinha cerca de 81 mil, e a visão geral dela passou numa chamada nas duas tentativas. Uma hora de conversa rende por volta de 50 mil caracteres no pedido (estimativa: 150 palavras por minuto mais o cabeçalho de cada fala), então uma chamada cobre até perto de 2 h, e uma reunião de 3 h vai em quatro blocos. Os blocos de 48 000 são a metade do limite, o dobro de uma parte da transcrição. O mínimo de 1 500 mantém cada metade acima do tamanho em que a conferência ainda percebe uma fala resumida (600 caracteres).

**Quais falhas repetem.** Muda o que o primeiro brief dizia (só recusa repetia). Recusa e recusa do modelo: até duas repetições, depois divide. Tempo esgotado: uma repetição, depois divide, no máximo duas vezes: cada espera são 10 minutos com a fila parada, e sem o limite uma reunião longa passaria mais de duas horas esgotando o tempo antes de avisar. Pedido grande demais para a API: divide direto. Erro do Claude Code, servidor ocupado ou com erro e resposta ilegível da API: até duas repetições, sem dividir.

**Depois da integração.** O **X** do painel de arquivo salvo com a organização falha, e **Sair sem revisar** nesse caso, apagavam a pasta e o **Tentar de novo** sumia. Agora guardam a falha: o painel fecha, e o aviso **Reunião não organizada**, com **Tentar de novo** e **Entendi**, aparece na próxima vez que ele abrir.

**Fora do recorte.** Durante **Preparando transcrição** (a transcrição local da gravação que acabou) e com a janela de revisão aberta ainda não dá para gravar outra: o pedido é sobre a organização pelo Claude.

**Evidência.** Em `docs/evidencias/26/`: o fluxo numa cópia isolada do app, com reuniões inventadas, e a saída das suítes. Nenhuma chamada ao Claude de verdade. Registrada em [evidencias/26](../evidencias/26/README.md): 949 testes Swift, 392 da extensão (2 pulados) e os roteiros do host passam, o `make lint` passa, e os onze cenários do fluxo (A a K) passam.

**Falta do Kauan.** Depois de integrar e recompilar, usar **Tentar de novo** na reunião pendente. Nada foi verificado com o Claude de verdade.
