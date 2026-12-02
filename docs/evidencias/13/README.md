# Evidências do ticket 13 · Sinais de nome na sessão

O agente que fez o ticket não tem gravação de tela nem acessibilidade, não aceita diálogos do macOS pelo Kauan e **não entra numa call de verdade**. Por isso a prova daqui é de três camadas, todas com dados sintéticos:

1. testes do adaptador do Meet com fixtures de DOM (vitest, jsdom);
2. testes na costura do app, do Vínculo até o `sinais.jsonl`, comparado com um arquivo esperado escrito à mão;
3. um e2e com o Timbro de verdade, o `timbro-bridge` instalado e a **extensão real num Firefox**, lendo um DOM sintético injetado na aba do Meet, e conferindo o `sinais.jsonl` que o app grava na pasta da sessão.

**O que ainda é seu:** a call curta de verdade (roteiro abaixo). Só ela diz se os seletores provisórios acertam o DOM do Meet.

## O que está aqui

| Arquivo | O que prova |
|---|---|
| [`e2e.md`](e2e.md) | O e2e inteiro, uma linha por verificação. Os passos novos são os de **Sinais do adaptador**: adaptador inerte antes do vínculo, linha de base da legenda, destaque, legenda que cresce, lista de pessoas, pausa e retomada, e o formato do arquivo. |
| [`sinais-e2e.jsonl`](sinais-e2e.jsonl) | O `sinais.jsonl` que o app gravou nesse e2e. **Sintético**: nomes inventados, texto inventado. Serve de exemplo do formato. |
| `e2e/*.png` | O popup real durante o e2e. `sinais-vinculada.png` é o popup com os sinais chegando. |
| `make-test.txt`, `make-lint.txt`, `make-build.txt` | Saída de `make test` (233 testes do `TimbroKit`, 246 da extensão e o teste dos scripts do host), `make lint` (`swift format`, `tsc` e `web-ext lint` com 0 erros, 0 avisos) e `make build`, todos com exit 0. |
| `e2e-run.log` | A saída crua da execução do e2e. |

Os testes em si:

- `Extension/test/meet-adapter.test.ts`: blocos, nomes, legendas (linha de base, trecho novo, 700 ms, 500 pontos de código, `captionText` desligado), participantes (5 s, painel, homônimos, 100 nomes), orador (destaque, grade, indicador, união das estratégias), parada, página desconhecida.
- `Extension/test/names-observer.test.ts`: inerte antes do `observe.start`, pausa (a página deixa de ser lida), interruptor do texto da legenda e `parseSignalDraft`.
- `Packages/TimbroKit/Tests/TimbroKitTests/Bridge/SignalFlowTests.swift`: sinais em pausa, de outra aba, de outro `sessionId`, com `seq` repetido ou menor, nome inválido, `timelineAt` descontando a pausa, sinal tardio depois de encerrar, sem vínculo, `captionText` desligado e o formato do arquivo. O resultado é comparado com `Packages/TimbroKit/Tests/TimbroKitTests/Golden/sinais-reuniao.jsonl`.

## O formato do `sinais.jsonl`

Fica na pasta da sessão (`~/Library/Application Support/Timbro/Sessoes/<id>/sinais.jsonl`). Uma linha de JSON por sinal **aceito**, na ordem de chegada, com as chaves em ordem alfabética. O arquivo é privado do usuário (`0600`), e o app nunca recria a pasta para ele.

| Campo | |
|---|---|
| `v` | Versão do formato (1). |
| `linkId` | Vínculo que enviou. `seq` recomeça a cada vínculo, então o `linkId` desempata quando a extensão troca de aba. |
| `seq` | Contador do contrato, crescente por vínculo. |
| `observedAt` | `Date.now()` na página, em ms desde 1970. |
| `receivedAt` | Quando o app recebeu, em ms desde 1970. |
| `timelineAt` | Segundos na linha do tempo da gravação, **sem contar as pausas** (8.4). É o que a atribuição usa. |
| `kind` | `speaking`, `caption` ou `participants`. |
| `name` | `speaking` e `caption`. Já normalizado (NFC, aparado, sem "(Você)"). |
| `state` | `speaking`: `start` ou `end`. |
| `text` | `caption`, e só quando o `captionText` do `link.ack` permitiu. Até 500 pontos de código. |
| `names` | `participants`. Pode repetir nomes: homônimos são pessoas distintas. |

Exemplo (sintético):

```json
{"kind":"speaking","linkId":"6f1d2c3a-8b4e-4f5a-9c7d-0e1f2a3b4c5d","name":"Ana Teste","observedAt":1796144603900,"receivedAt":1796144603950,"seq":1,"state":"start","timelineAt":1.9,"v":1}
{"kind":"caption","linkId":"6f1d2c3a-8b4e-4f5a-9c7d-0e1f2a3b4c5d","name":"Ana Teste","observedAt":1796144604000,"receivedAt":1796144604040,"seq":2,"text":"Bom dia a todos.","timelineAt":2,"v":1}
```

## Reproduzir

```bash
make test && make lint && make build
```

```bash
pnpm --dir Extension build
```

```bash
node App/Scripts/e2e/run-ponte.mjs
```

O e2e exige o host instalado (`make install-host`), usa a rede (abre `meet.google.com/abc-defg-hij`, um código falso, onde injeta o DOM sintético) e leva uns 5 minutos. Se houver um Timbro aberto, espera até 3 minutos e desiste: as notificações de depuração chegam a todos. Ele escreve aqui, em `docs/evidencias/13/`. O `e2e.md` do ticket 11 (`docs/evidencias/11/`) fica como estava.

## Roteiro: a call curta de verdade

Duas pessoas bastam (você e alguém, ou duas contas suas em dois navegadores), uns 3 minutos, com as **legendas do Meet ligadas** (botão CC) e o painel **Pessoas** aberto numa das vezes.

1. **Preparar.**
   ```bash
   make run
   ```
   No Timbro, clique no ícone e **Iniciar gravação**.
2. **Extensão.**
   ```bash
   make ext-run
   ```
   Entre na reunião nessa janela do Firefox, clique no ícone da extensão e em **Vincular esta aba**. O popup vira "Vinculada à gravação".
3. **A call.** Cada um fala uma frase, de cada vez, e depois falem juntos por um instante. Abra e feche o painel **Pessoas**. Se der, peça para alguém entrar ou sair. Pause e retome a gravação pelo painel uma vez, no meio.
4. **Antes de encerrar, copie o arquivo.** Com **Manter áudio** desligado, a pasta da sessão é apagada depois que o Markdown é salvo. Com a gravação ainda aberta:
   ```bash
   mkdir -p ~/TimbroProvas/sinais && cp ~/Library/Application\ Support/Timbro/Sessoes/*/sinais.jsonl ~/TimbroProvas/sinais/call-curta.jsonl
   ```
   (se houver mais de uma pasta, copie a mais recente.) Pode repetir o `cp` depois da pausa e no fim: o arquivo só cresce.
5. **Olhar.**
   ```bash
   jq -r .kind ~/TimbroProvas/sinais/call-curta.jsonl | sort | uniq -c
   jq -c '[.timelineAt, .kind, .name, .state, .text]' ~/TimbroProvas/sinais/call-curta.jsonl | head -40
   ```
   O que esperar: `participants` logo no começo, `speaking` com `start` e `end` de cada pessoa, `caption` com o texto das frases, e nada com `timelineAt` dentro da pausa.
6. **Se vier pouco.** `participants` e nada mais, ou o popup dizendo **Sem sinal de nomes** depois de 1 minuto, significa que um seletor não acerta o DOM de verdade. Todos os seletores estão em um arquivo só, `Extension/src/content/meet-selectors.ts`, marcados como provisórios até as amostras de DOM da Prova B (B2 a B9). Guarde a causa: qual dos três sinais faltou.

**Nada disso entra no git.** O arquivo da call tem nomes e frases reais: fica em `~/TimbroProvas/`. As fixtures do repositório são sintéticas.

## Decisões e pontos para você

- **Seletores provisórios.** Só a B1 rodou. Os seletores de `meet-selectors.ts` são palpites defensivos e as fixtures espelham esses palpites, então os testes verdes provam a lógica do adaptador, não o DOM do Meet. A call acima é a prova.
- **Dois jeitos de achar quem fala.** O adaptador usa o bloco em destaque (o maior, quando destoa 1,3 vez dos demais) e o indicador que troca de classe; junta os dois por pessoa. Ambos dependem do layout do Meet.
- **Retomar depois da pausa.** Ao pausar, a extensão para de ler a página. Ao retomar, ela recomeça pelo estado atual: a lista de pessoas e quem está em destaque saem de novo, e a legenda que estava na tela vira só linha de base. Um `speaking start` que ficou aberto na pausa não ganha `end`: quem lê o `sinais.jsonl` (tickets 09 e 14) deve fechar os turnos abertos no início da pausa.
- **"Sem sinal de nomes".** A regra (60 s sem `speaking` nem `caption`, contados do vínculo ou do último sinal; `participants` não conta) e o popup já vinham do ticket 12. O que este ticket acrescenta é o observador, que faz o popup saber que há quem emita sinais. Cobertura: `popup-view.test.ts`. Não dá para esperar 60 s no e2e: o Meet sem login redireciona a aba em uns 55 s.
