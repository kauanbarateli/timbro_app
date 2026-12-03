# Evidências do ticket 26 · Organização de reuniões longas

A prova tem duas camadas:

1. testes no `TimbroKit`, com um Claude roteirizado: repetição, divisão em metades, visão geral por blocos, falha com diagnóstico, retomada, cada desvio tolerado, cada recusa que continua, o defeito da nota grudada na fala e a `Session` gravando enquanto a anterior é organizada;
2. o Timbro de verdade (build Debug, `--fake-session`) percorrendo o fluxo numa cópia isolada, com o Claude falso e reuniões inventadas.

**Nenhuma chamada ao Claude de verdade e nenhuma reunião real.** A sessão real que falhou em 03/12 não foi aberta nem mexida.

## O fluxo no app, com o Claude falso

[`verificar-fluxo.sh`](verificar-fluxo.sh) monta uma cópia do Timbro com outro nome de executável, outro identificador e outro prefixo de depuração (os comandos não chegam ao Timbro de quem usa a máquina), com preferências, pasta de trabalho e socket próprios, sem microfone e sem som. Ela aparece no Dock como **Timbro TESTE**, e os cliques de quem usa o Mac a atravessam.

As reuniões longas são inventadas ([`DebugLongMeeting.swift`](../../../App/Sources/Timbro/DebugLongMeeting.swift): 300 falas, três partes; em `very-long`, 1 600 falas, mais de três horas).

```bash
make build
```

```bash
docs/evidencias/26/verificar-fluxo.sh
```

A saída está em [`fluxo-com-falsos/resultado.txt`](fluxo-com-falsos/resultado.txt), os estados em `fluxo-com-falsos/estados/` (só o que o ticket usa), as capturas do painel em `fluxo-com-falsos/*.png`, o log resumido em [`fluxo-com-falsos/log-organizacao.txt`](fluxo-com-falsos/log-organizacao.txt) e o começo de uma resposta recusada em [`fluxo-com-falsos/B1-resposta-recusada-inicio.txt`](fluxo-com-falsos/B1-resposta-recusada-inicio.txt).

| Cenário | O que se viu |
|---|---|
| A · uma parte recusada uma vez | a parte 2 é repetida sozinha, com esforço médio, e a reunião sai organizada, com as 300 falas; a resposta recusada fica na pasta e some com ela |
| B · a parte 2 nunca passa | três tentativas da parte, três da primeira metade, e assim até o menor trecho; só então falha, com o `organizacao.json` dizendo parte, trecho, tentativas, recusa e linha, sem texto; **Tentar de novo** continua do trecho, sem refazer a visão geral nem a parte 1 |
| C · falhou e o app foi fechado | ao reabrir, avisa sem chamar o Claude; **Tentar de novo** continua do trecho |
| D · `kill -9` no meio | ficam a visão geral e a parte pronta; ao reabrir, continua sozinho, sem refazê-las |
| E · a parte 2 só passa dividida | recusada inteira e pela metade, aceita em trechos de até 30 falas; sai organizada, com as 300 falas |
| F · mais de três horas | resumo, decisões e tarefas em blocos, juntados numa chamada, antes das partes; sai organizada, com as 1 600 falas |
| G · **Nova gravação** com a anterior no Claude | o painel salvo vai aos controles, a gravação começa e a anterior sai organizada no meio dela, sem trocar o painel nem tomar o teclado; o painel salvo da nova conta isso |
| H · **Iniciar gravação** do menu e a anterior falha no meio | o painel de gravação não muda; o painel salvo da nova diz que uma anterior não foi organizada, e ao fechá-lo vem o aviso com **Tentar de novo**, que organiza |
| I · falha na tela e outra gravação | a pasta da anterior fica, e o aviso aparece depois; **Entendi** apaga a pasta e a transcrição fica |
| J · **Nova gravação** com a falha na tela | vai aos controles sem o aviso na frente; reaberto o painel, o aviso está lá |
| K · log | cada recusa com categoria, chamada e tentativa, a divisão e o trecho em que parou; nenhuma linha com texto da reunião |

O roteiro rodou antes do último ajuste, o limite de duas divisões por tempo esgotado. Nenhum cenário acima passa por tempo esgotado; o caso tem teste próprio (`timeoutsDoNotSplitForever`), e o `make test` e o `make lint` rodaram já com ele.

## Antes deste ticket, gravar durante a organização

O que o app fazia, conferido numa cópia isolada antes da mudança, está em [`antes/resultado.txt`](antes/resultado.txt) e [`antes/A1-salvo-organizando.png`](antes/A1-salvo-organizando.png): o painel salvo não oferecia gravar de novo (só a barra de menus), e começar outra gravação com a falha na tela perdia o **Tentar de novo** e apagava a pasta da anterior.

## O que a conferência passou a aceitar

Coberto em `OrganizationToleranceTests`: numa parte, `## Transcrição` com complemento, ausente (começando em `###` ou numa fala) ou repetido; fala antes do primeiro `###` (entra no assunto em andamento); réguas, notas de lacuna e de fim e notas inteiras entre parênteses ou em itálico (ignoradas, sem grudar na fala); `- [12]`, `**[12]**` e `[12—14]`. Continuam recusados: número faltando, repetido ou fora de ordem, falas de pessoas diferentes juntas, fala resumida, resposta vazia, sem `<<<FIM>>>`, com outro título no meio ou com comentário no lugar do título.

O defeito da nota grudada na fala foi reproduzido pelo teste antes da correção (`notesAreNotGluedToSpeech`).

## Suítes

- [`make-test.txt`](make-test.txt): `make test` inteiro.
- [`make-lint.txt`](make-lint.txt): `make lint`.

## O que não foi verificado

- **O Claude de verdade.** Nenhuma chamada foi feita: não há como afirmar que o modelo passa a seguir as instruções das partes, dos blocos e da junção, nem repetir os desvios exatos da reunião de 03/12 (a resposta recusada daquele dia não foi guardada). A conferência tolera os desvios previstos no ticket; a repetição e a divisão cobrem os outros.
- **O tamanho de uma reunião de três horas de verdade.** A de teste é inventada; o limite de 96 000 caracteres vem de uma estimativa (veja o ticket).
- **A reunião real pendente.** O **Tentar de novo** nela é do Kauan, depois de integrar e recompilar.
- **O motor da API** (ticket 21) usa o mesmo organizador, mas não foi percorrido no app neste ticket; os testes do `TimbroKit` cobrem o organizador, comum aos dois.
- **Clique e teclado de verdade no link Nova gravação.** O roteiro o aciona como o VoiceOver (`a11y press`).
