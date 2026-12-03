# Evidências do ticket 26 · Organização de reuniões longas

A prova tem duas camadas:

1. testes no `TimbroKit`, com um Claude roteirizado (repetição, falha com diagnóstico, retomada, cada desvio tolerado, cada recusa que continua e o defeito da nota grudada na fala);
2. o Timbro de verdade (build Debug, `--fake-session`) percorrendo o fluxo numa cópia isolada, com o Claude falso e uma reunião longa inventada.

**Nenhuma chamada ao Claude de verdade e nenhuma reunião real.** A sessão real que falhou em 03/12 não foi aberta nem mexida.

## O fluxo no app, com o Claude falso

[`verificar-fluxo.sh`](verificar-fluxo.sh) monta uma cópia do Timbro com outro nome de executável, outro identificador e outro prefixo de depuração (os comandos não chegam ao Timbro de quem usa a máquina), com preferências, pasta de trabalho e socket próprios, sem microfone e sem som. Ela aparece no Dock como **Timbro TESTE**, e os cliques de quem usa o Mac a atravessam.

A reunião é inventada ([`DebugLongMeeting.swift`](../../../App/Sources/Timbro/DebugLongMeeting.swift): 300 falas, três partes). `TIMBRO_FAKE_CLAUDE=part-once` recusa a parte 2 uma vez, e `part-refused`, sempre, com uma fala a menos.

```bash
make build
```

```bash
docs/evidencias/26/verificar-fluxo.sh
```

A saída está em [`fluxo-com-falsos/resultado.txt`](fluxo-com-falsos/resultado.txt), os estados em `fluxo-com-falsos/estados/` (só o que o ticket usa), o log resumido em [`fluxo-com-falsos/log-organizacao.txt`](fluxo-com-falsos/log-organizacao.txt) e o começo de uma resposta recusada em [`fluxo-com-falsos/B1-resposta-recusada-inicio.txt`](fluxo-com-falsos/B1-resposta-recusada-inicio.txt).

| Cenário | O que se viu |
|---|---|
| A · uma parte recusada uma vez | visão geral, parte 1, parte 2 recusada, parte 2 de novo (esforço médio), parte 3; sai organizada, com as 300 falas; a resposta recusada fica na pasta e some com ela |
| B · três recusas | a organização falha depois de três tentativas só da parte 2; o `organizacao.json` diz parte 2 de 3, três tentativas, `missingUtterances` e a linha, sem texto; **Tentar de novo** chama só as partes 2 e 3 |
| C · falhou e o app foi fechado | ao reabrir, avisa sem chamar o Claude; **Tentar de novo** continua da parte 2 |
| D · `kill -9` no meio | ficam a visão geral e a parte pronta; ao reabrir, continua sozinho, sem refazê-las |
| E · log | cada recusa com categoria, chamada e tentativa; nenhuma linha com texto da reunião |

O roteiro rodou antes do último ajuste na fila ("Não deixa uma recusa recuperada explicar a falha de gravar o arquivo"), que só muda o diagnóstico quando a gravação do `.md` falha depois de uma recusa recuperada. Nenhum cenário acima passa por isso; o caso tem teste próprio, e o `make test` e o `make lint` rodaram já com ele.

## O que a conferência passou a aceitar

Coberto em `OrganizationToleranceTests`: numa parte, `## Transcrição` com complemento, ausente (começando em `###` ou numa fala) ou repetido; fala antes do primeiro `###` (entra no assunto em andamento); réguas, notas de lacuna e de fim e notas inteiras entre parênteses ou em itálico (ignoradas, sem grudar na fala); `- [12]`, `**[12]**` e `[12—14]`. Continuam recusados: número faltando, repetido ou fora de ordem, falas de pessoas diferentes juntas, fala resumida, resposta vazia, sem `<<<FIM>>>`, com outro título no meio ou com comentário no lugar do título.

O defeito da nota grudada na fala foi reproduzido pelo teste antes da correção (`notesAreNotGluedToSpeech`).

## Suítes

- [`make-test.txt`](make-test.txt): `make test` inteiro.
- [`make-lint.txt`](make-lint.txt): `make lint`.

## O que não foi verificado

- **O Claude de verdade.** Nenhuma chamada foi feita: não há como afirmar que o modelo passa a seguir as instruções novas das partes, nem repetir os desvios exatos da reunião de 03/12 (a resposta recusada daquele dia não foi guardada). A conferência tolera os desvios previstos no ticket, e a repetição cobre os outros.
- **A reunião real pendente.** O **Tentar de novo** nela é do Kauan, depois de integrar e recompilar.
- **O motor da API** (ticket 21) usa o mesmo organizador, mas não foi percorrido no app neste ticket; os testes do `TimbroKit` cobrem o organizador, comum aos dois.
