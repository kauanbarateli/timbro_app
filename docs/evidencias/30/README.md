# Evidências do ticket 30 · Organização mais rápida

A prova tem duas camadas:

1. testes no `TimbroKit`, com um Claude roteirizado: quantas chamadas andam juntas, o documento igual byte a byte ao de uma de cada vez, repetição e divisão em paralelo, falhas que encerram, 429, blocos, retomada e o modelo das partes;
2. o Timbro de verdade (build Debug, `--fake-session`) numa cópia isolada, com o Claude falso demorando o que as chamadas de 03/12 demoraram, dividido por dez.

**Nenhuma chamada ao Claude de verdade, nenhuma chamada à API e nenhuma reunião real.**

## Tempos, antes e depois

Medidos no app, na cópia isolada, com o Claude falso demorando um décimo do que as chamadas de 03/12 demoraram ([`fluxo-com-falsos/tempos.txt`](fluxo-com-falsos/tempos.txt), da linha de total do log):

| Reunião inventada | Chamadas | Antes, uma de cada vez | Depois, três ao mesmo tempo | Em escala real (×10) |
|---|---:|---:|---:|---|
| 1 h 30 min (377 falas): visão geral e 4 partes | 5 | 26,8 s | 11,2 s | de 4 min 28 s para 1 min 52 s |
| 2 h 35 min (640 falas): 3 blocos, junção e 6 partes | 10 | 46,5 s | 15,9 s | de 7 min 45 s para 2 min 39 s |
| mais de 3 h (1 600 falas): 8 blocos, junção e 15 partes | 24 | 116,9 s (soma das chamadas) | 41,2 s | de uns 19 min 30 s para 6 min 52 s |

O **antes** é o mesmo app com `organize.concurrency` 1, que pede o mesmo, na mesma ordem, de antes do ticket (o teste "com uma chamada de cada vez, a ordem e os pedidos são os de antes"). O **depois** é o padrão, sem preferência gravada. A reunião de mais de três horas só rodou no depois; o antes dela é a soma das suas chamadas.

Os dois ganhos ficam abaixo do que o ticket estimava. Na de 1 h 30 min, 1 min 51 s em vez de 1 min 30 s: a parte 3 só começa quando a visão geral termina, aos 47 s, e leva 64 s. Na de 2 h 35 min, a inventada tem 6 partes e a de verdade teve 8; pela mesma conta, com 8 partes de 60 s, dá cerca de 3 min 30 s em vez de 2 min 30 s. **A medida com o Claude de verdade é do Kauan.**

## O fluxo no app, com o Claude falso

[`verificar-fluxo.sh`](verificar-fluxo.sh) monta uma cópia do Timbro com outro nome de executável, outro identificador e outro prefixo de depuração (os comandos não chegam ao Timbro de quem usa a máquina), com preferências, pasta de trabalho e socket próprios, sem microfone e sem som. Ela aparece no Dock como **Timbro TESTE**. As reuniões são inventadas ([`DebugLongMeeting.swift`](../../../App/Sources/Timbro/DebugLongMeeting.swift)).

```bash
make build
```

```bash
docs/evidencias/30/verificar-fluxo.sh
```

A saída está em [`fluxo-com-falsos/resultado.txt`](fluxo-com-falsos/resultado.txt), os tempos em [`fluxo-com-falsos/tempos.txt`](fluxo-com-falsos/tempos.txt), os estados em `fluxo-com-falsos/estados/` e o log público de cada execução em [`fluxo-com-falsos/log-organizacao.txt`](fluxo-com-falsos/log-organizacao.txt).

| Cenário | O que se viu |
|---|---|
| A · 1 h 30 min (377 falas) | visão geral e quatro partes nos dois; documentos iguais, fora o identificador, a data e o título com a hora |
| B · 2 h 35 min (640 falas) | três blocos, a junção e as partes; documentos iguais |
| C · mais de três horas (`very-long`) | os blocos saem três de cada vez, e a junção só depois do último |
| D · `organize.partModel` | o modelo vai nas quatro partes; a visão geral fica no de sempre |
| E · `kill -9` com chamadas em andamento | ficam a visão geral e as partes 1 e 2; ao reabrir, só as partes 3 e 4 são pedidas |
| F · limite do plano no meio | as outras são canceladas, o progresso fica, e **Tentar de novo** pede só o que faltava |
| G · parte recusada em paralelo | só ela é repetida, com esforço médio; a reunião sai inteira |
| H · log público | uma linha por chamada e uma com o total, sem texto da reunião |

## O que mudou no pedido ao Claude

Com mais de uma chamada ao mesmo tempo, a parte anterior ainda não voltou quando a seguinte sai: **nenhuma parte leva "O assunto em andamento é: …"** no cabeçalho. As instruções são as mesmas. Partes vizinhas com o mesmo título viram um assunto só, e a parte que começa com uma fala antes do primeiro `###` continua o assunto anterior, como antes (a primeira parte continua recusada nesse caso). Com o Claude de verdade, o título de um assunto que atravessa duas partes pode sair diferente, e aí vira dois assuntos: só a medida do Kauan mostra se isso acontece. Com `organize.concurrency` 1, o pedido volta a ser o de antes, com a dica.

O que foi guardado de um jeito vale no outro: a visão geral, as partes e as divisões do `organizacao.json` são achadas com ou sem a dica, também as gravadas antes deste ticket.

## O 429

Só o limite de pedidos da API (`.api(.rateLimit)`, depois das tentativas próprias do `AnthropicAPI`) faz a reunião voltar a uma chamada de cada vez, e só quando a chamada que o levou andava junto com outras. Com o **Claude Code**, qualquer 429 chega como limite do plano, que encerra, como antes.

## Testes

- `Organization/OrganizationConcurrencyTests.swift`: as levas com limite 1, 2, 3 e 8; ordem e pedidos iguais aos de antes com limite 1; documento igual byte a byte com 1 e 3 (partes, parte dividida, blocos, blocos com divisão); parte recusada em paralelo; falhas que encerram (plano, login, Claude Code, API) cancelando as outras; cancelamento; 429 que passa e que persiste; blocos juntos e a junção depois; junção feita pelo app; retomada entre um jeito e o outro, também de uma divisão; modelo das partes; os `defaults`; o log público lido pelo `OSLogStore`.
- `SessionOrganizationConcurrencyTests.swift`: pela `Session`, o limite do plano no meio e **Tentar de novo**; o app morto com chamadas em andamento; a resposta recusada da chamada que parou.
- `ClaudeCLITests` e `AnthropicAPITests`: o modelo do pedido no `--model` e no `model`, também no cabeçalho do reserva.

## Suítes

- [`make-test.txt`](make-test.txt): `make test` inteiro, 975 testes em 119 suítes no `TimbroKit` (eram 950 em 117) e 392 na extensão (2 pulados, como antes).
- [`make-lint.txt`](make-lint.txt): `make lint`.
- [`regressao-ticket-26.txt`](regressao-ticket-26.txt): o roteiro do [ticket 26](../26/README.md) de novo sobre este build, com `organize.concurrency` 1, que ele passou a fixar porque confere a ordem das chamadas. As 48 verificações passaram. A evidência original do 26 ficou como estava.

## O que não foi verificado

- **O Claude de verdade** (tempos e qualidade em paralelo, o título de um assunto entre partes, o Sonnet nas partes). É do Kauan. A reunião de `docs/evidencias/24/verificar-real.sh` é curta, uma chamada só, e o roteiro apaga o conjunto de preferências: ele ganhou três variáveis opcionais para medir (veja o cabeçalho), que **não foram exercitadas**. Para as duas medidas:

  ```bash
  TIMBRO_FAKE_SPEECHES=415 ORGANIZE_CONCURRENCY=1 docs/evidencias/24/verificar-real.sh --gastar-o-plano
  ```

  ```bash
  TIMBRO_FAKE_SPEECHES=415 ORGANIZE_CONCURRENCY=3 docs/evidencias/24/verificar-real.sh --gastar-o-plano
  ```

- **A API de verdade** e o 429 de verdade.
- **O plano** com três chamadas juntas: o mesmo texto em menos tempo, que pode bater mais cedo num limite por janela curta. Quando uma falha encerra, o que as outras duas em andamento já tinham gerado se perde, e **Tentar de novo** as pede inteiras.
