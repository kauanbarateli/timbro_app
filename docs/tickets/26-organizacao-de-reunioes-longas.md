# 26 · Organização de reuniões longas

**Status:** feito

Contexto: [especificação](../ESPECIFICACAO.md) (seção 11.1) · [ticket 24](24-organizar-com-o-claude.md) · [backlog](../BACKLOG.md) · [glossário](../../CONTEXT.md) · [regras para agentes](../../AGENTS.md)

**Por quê.** Em 03/12, uma reunião real (312 falas, cerca de 81 mil caracteres) não foi organizada. Ela vai em uma visão geral e 4 partes, e a conferência era tudo ou nada: na primeira tentativa a parte 3 foi recusada (`rejected.missingSections`), e no **Tentar de novo** a visão geral foi refeita do zero e a parte 1, que já tinha passado, foi recusada (`rejected.malformed`). Não houve tempo esgotado nem limite do plano: o Claude varia o formato de vez em quando. A resposta recusada não era guardada, então a linha exata se perdeu. Havia ainda um defeito silencioso: uma linha não numerada depois de uma fala ("(continua)", `---`, uma nota de lacuna repetida) era grudada no texto da fala.

**O que entrega.** Uma resposta fora do formato custa só uma repetição daquela chamada. A conferência tolera o que não perde nada e continua recusando o que perde fala. O que já passou fica guardado, e **Tentar de novo** continua da parte que falhou. Quando falha, o motivo fica localizável no Mac.

**Bloqueado por.** 24 e 21 (feitos). **Trilha 2 · AFK · 1 dia.** **Toca:** `TimbroKit/Organization` (organizador, conferência, instruções, registro), a fila da organização em `TimbroKit/Session`, o Claude falso do modo de depuração (`App/Sources/Timbro/Debug*.swift`) e a especificação (11.1 e 12). Não muda Configurações, painel nem revisão.

- [x] Uma chamada recusada (visão geral, reunião curta ou uma parte) é repetida até 2 vezes, com `effort` médio e uma nota genérica com a categoria da recusa. As outras falhas (limite do plano, sem login, tempo esgotado, API) encerram na hora, e o cancelamento é respeitado.
- [x] A conferência aceita, numa parte, `## Transcrição` com complemento ou ausente quando a resposta começa direto em `###` ou numa fala; a fala antes do primeiro `###` entra no assunto em andamento; `- [12]`, `**[12]**` e `[12—14]`.
- [x] Réguas, `## Transcrição` repetido, notas de lacuna ou de fim e notas inteiras entre parênteses ou em itálico são ignoradas, sem grudar na fala.
- [x] Continuam recusados: número faltando, repetido ou fora de ordem, falas de pessoas diferentes juntas, fala resumida, resposta vazia ou sem `<<<FIM>>>`.
- [x] A visão geral conferida e as partes prontas ficam no `organizacao.json`, presas ao hash do pedido. **Tentar de novo** e a retomada ao reabrir não chamam de novo o que já passou; entrada mudada invalida. Registros antigos continuam sendo lidos.
- [x] O `organizacao.json` diz qual chamada falhou, a recusa, as tentativas e a linha recusada, sem texto; a última resposta recusada fica em `resposta-recusada.txt`, na pasta da sessão; o log público leva só categoria, chamada e tentativa.
- [x] As instruções das partes pedem a resposta começando em `## Transcrição`, seguida de um `###` (o em andamento, se continua), sem notas nem lacunas.
- [x] Testes com um Claude roteirizado, um modo do Claude falso com uma reunião longa inventada em que uma parte falha, tentativas no `dump-state`, `make test` e `make lint`.

**Evidência.** Em `docs/evidencias/26/`: o fluxo numa cópia isolada do app com a reunião longa inventada (repetição, falha com diagnóstico, **Tentar de novo** e retomada sem refazer o que passou) e a saída das suítes. Nenhuma chamada ao Claude de verdade. Registrada em [evidencias/26](../evidencias/26/README.md): 930 testes Swift, 392 da extensão e os roteiros do host passam, o `make lint` passa, e os cinco cenários do fluxo passam.

**Falta do Kauan.** Depois de integrar e recompilar, usar **Tentar de novo** na reunião pendente. Nada foi verificado com o Claude de verdade.
