# Roteiro da Prova B · cenários B2 a B9

O B1 (ponte) já foi feito sem call: ver `docs/provas/RESULTADOS-B.md`. Este roteiro cobre o que depende de uma chamada de verdade, nas suas calls do dia a dia.

**Tempo:** cerca de 1 hora no total, em três calls. B3, B4 e B6 somam 15 min de fala com 3 pessoas lendo o roteiro falado do [PROVAS.md](../../docs/PROVAS.md#roteiro-falado); o resto é troca de cenário, B2, B5, B7, B8 e B9.

## 0. Antes de tudo

**Privacidade.** Os dados ficam só em `~/TimbroProvas/`, fora do git. Avise quem estiver na call que ela é gravada no seu Mac para um teste. Não use reunião de trabalho com terceiros: use **Teste B** e **Teste C**, pessoas de confiança com o nome de exibição fixo. Nada de áudio, sinais ou amostras de DOM de reunião real vai para o repositório (AGENTS.md).

**Instalar (uma vez).** Na pasta `spikes/meet-signals` do repositório:

```bash
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
```

```bash
pnpm install && pnpm build
```

```bash
scripts/install-host.sh
```

O instalador compila o host Swift, **copia o binário para `~/Library/Application Support/Timbro/spike/`** e registra o manifesto do Firefox. Não mova o binário para Desktop, Documentos ou Downloads: o macOS prende um processo iniciado pelo Firefox nessas pastas, esperando uma permissão que ninguém vê, e a ponte fica em "Conectando…" para sempre.

Atalho para os comandos do host neste terminal:

```bash
HOST="$HOME/Library/Application Support/Timbro/spike/timbro-spike-host"
```

```bash
"$HOST" estado
```

Deve mostrar cenário, modo `normal`, uma sessão e a pasta `~/TimbroProvas/B`.

**Carregar a extensão no seu Firefox (já logado no Google).** O `web-ext run` abre um perfil vazio, sem login, então não serve para call.

1. Abra `about:debugging#/runtime/this-firefox`.
2. **Carregar extensão temporária…** e escolha `spikes/meet-signals/extension/dist/manifest.json`.
3. Fixe **Timbro · prova B** na barra de ferramentas pelo menu de extensões (ícone de peça de quebra-cabeça), para o popup ficar a um clique.
4. Extensão temporária some quando o Firefox fecha. Depois de `pnpm build`, use **Recarregar** em `about:debugging`.

Se o popup disser "Abra uma reunião do Meet." numa aba que é uma reunião, a extensão não tem acesso ao site: em `about:addons`, abra a extensão, aba **Permissões**, e ligue o acesso a `meet.google.com`.

**Em toda call.** Abra o Meet normalmente. Antes de começar cada cenário:

1. Clique no ícone da extensão e escolha o **Cenário** (B2, B3…): ele define a pasta de destino. O seletor do popup manda; o comando `"$HOST" cenario` só vale até a extensão falar de novo.
2. Se vai medir atraso (B3 em diante), inicie a gravação da Prova A, em outro terminal, **antes** de vincular. Use o método que a Prova A (ticket 02) deu como vencedor. Como exemplo, com o `timbro-spike` do ticket 02:

```bash
timbro-spike list
```

```bash
timbro-spike record --mic default --method tap-app --source org.mozilla.firefox --out ~/TimbroProvas/A/B3
```

   Tecla `q` encerra a gravação, `p` pausa. Uma pasta por cenário: `~/TimbroProvas/A/B3`, `…/B4` e assim por diante.
3. Entre na call e clique em **Vincular esta aba**. O popup deve mostrar "Vinculada à gravação · N sinais enviados".
4. Ao terminar o cenário, **Desvincular** e `q` na gravação.
5. Anote em `~/TimbroProvas/B/<cenário>/notas.md`: data e hora, layout (grade ou destaque), legendas ligadas ou não, idioma do Meet, nomes de exibição usados e qualquer coisa estranha.

**Nomes a mascarar.** Em B2, antes de salvar a amostra, escreva no campo **Nomes a mascarar** os nomes de exibição de todos, incluindo o seu, separados por vírgula. A extensão já troca os nomes que acha na página, mas o campo cobre o que ela não ler.

## Call 1 · B2, B3 e B4 · cerca de 20 min

### B2 · Censo do DOM (5 min, com 2 ou 3 pessoas na call)

Alguém fala enquanto você salva as amostras. Escolha o cenário **B2** e clique em **Salvar amostra do DOM** uma vez em cada combinação:

| # | Layout | Legendas | Como pôr |
|---|---|---|---|
| 1 | Grade | desligadas | Menu **⋮ › Alterar layout**: Mosaico ou Lado a lado (os nomes das opções mudam com o tempo) |
| 2 | Grade | ligadas | Botão **CC** (ativar legendas) na barra inferior |
| 3 | Destaque | desligadas | **⋮ › Alterar layout › Destaque**; desligue o CC |
| 4 | Destaque | ligadas | Ligue o CC |

Em cada uma, uma pessoa fala por pelo menos 5 s no momento do clique, e outra fica calada. Depois **Gravar traço (90 s)** uma vez, com legendas ligadas e as três pessoas se revezando: o traço registra o que muda no DOM quando alguém fala.

Saída: `~/TimbroProvas/B/B2/dom/<data>.html` e `.report.json` por amostra, e `~/TimbroProvas/B/B2/trace/<data>.json`. **Antes de copiar qualquer amostra para `spikes/meet-signals/fixtures/dom/`, abra o `.html` e procure por nomes, e-mails, links e trechos de legenda.**

### B3 · Turnos roteirizados (cerca de 6 min de fala)

Escolha **B3**, legendas **desligadas**, layout **grade**. Inicie a gravação da Prova A (`--out ~/TimbroProvas/A/B3`) e vincule.

Cada pessoa lê seu turno quando chegar a vez, na ordem do roteiro falado (13 turnos). **Faça 2 rodadas seguidas (26 turnos)**, com 1 s de silêncio entre os turnos: sem isso, a derivação da referência cola falas vizinhas. O turno 10 é o trecho de 3 s em que **Teste B e Teste C falam juntos**.

### B4 · Legendas (cerca de 6 min de fala)

Escolha **B4**, ligue as legendas (**CC**), mude a gravação da Prova A para `--out ~/TimbroProvas/A/B4` e repita **2 rodadas (26 turnos)**. A comparação entre B3 (sem legendas) e B4 (com legendas) dá a diferença de precisão e cobertura. Com B3 e B4, são 52 turnos, acima dos 30 do resultado mínimo.

## Call 2 · B5, B6 e B7 · cerca de 15 min

### B5 · Tela compartilhada (3 min)

Escolha **B5**, legendas desligadas, gravação em `~/TimbroProvas/A/B5`. Uma volta curta do roteiro (turnos 1 a 9). Do turno 2 ao 4, **Teste B compartilha a tela** (**Apresentar agora**, aba ou tela inteira). Anote em `notas.md` se o layout mudou e em qual turno. Salve uma amostra do DOM no meio do compartilhamento.

### B6 · Nomes iguais (4 min)

Escolha **B6**, gravação em `~/TimbroProvas/A/B6`. **Teste C passa a usar o mesmo nome de exibição que Teste B.** Se o Meet não deixar trocar o nome com a call aberta, Teste C sai e entra de novo com o nome trocado (por exemplo, como convidado); anote como foi feito. Uma volta do roteiro, 13 turnos, com B e C com o mesmo nome. Anote a hora em que o nome mudou. Salve uma amostra do DOM com os dois nomes iguais.

Para a pontuação, escreva à mão o `referencia.json` do B6 com a chave `pids` de cada pessoa (o identificador de bloco, `x.pid`, que está em `sinais.jsonl`), como em [Pontuação](#pontuação-depois-das-calls).

### B7 · Recarga (2 min)

Escolha **B7**, gravação em `~/TimbroProvas/A/B7`. Com o vínculo ativo e Teste B e Teste C alternando frases de ~10 s, **recarregue a aba do Meet** (`Cmd+R`) no meio da call. Anote o horário. Confira o popup: continua "Vinculada à gravação"? Os sinais voltam sozinhos? Quantos segundos sem sinal?

## Call 3 · B8 e B9 · 15 min, com a call aberta e 2 pessoas

### B8 · Aba em segundo plano (5 min)

Escolha **B8**, gravação em `~/TimbroProvas/A/B8`, vincule. B e C se revezam em frases de ~10 s (pausa de 3 s entre elas), sem parar durante todo o cenário.

1. **0 a 2 min:** aba do Meet em primeiro plano (linha de base).
2. **2 a 4 min:** abra **outra aba** do Firefox e fique nela por 2 min. Não volte à aba do Meet.
3. **4 a 6 min:** **minimize o Firefox** (`Cmd+M`) por 2 min.
4. Volte e leia o popup. Os eventos de visibilidade (`diag visibility`) e os sinais ficam em `sinais.jsonl`.

### B9 · Background ocioso (10 min)

Escolha **B9**, vincule e **não mexa em nada por 10 min**: sem clicar no popup, sem trocar de aba. Se a call é sua, deixe só você nela; ninguém precisa falar. Ao fim, abra o popup: continua vinculado? Depois:

```bash
grep -c '"event":"exit"' ~/TimbroProvas/B/B9/host.jsonl
```

```bash
grep '"event":"exit"' ~/TimbroProvas/B/B9/host.jsonl
```

Sem nenhum `exit` durante os 10 min, a porta ficou viva. Um `reason` `eof` no meio da execução é a porta fechando. Um `exit` ao fim, quando você desvincula ou fecha a aba, é normal.

Um `exit` no `host.jsonl` significa que a porta caiu, e um segundo `start` que o Firefox abriu o host de novo, ou seja, que o background foi suspenso e recriado. Se falhou, repita marcando **Ping a cada 25 s** no popup, no cenário **B9** de novo (a pasta guarda as duas execuções; anote qual é qual em `notas.md`).

## Pontuação (depois das calls)

Os comandos abaixo rodam na pasta `spikes/meet-signals`. O `derivar` usa o `niveis.csv` da faixa remota da Prova A para achar o início de cada fala e **monta um rascunho** da referência: ouça a gravação e confira os tempos antes de confiar nele.

```bash
node score/cli.ts derivar --niveis ~/TimbroProvas/A/B3/niveis.csv --linha-do-tempo ~/TimbroProvas/A/B3/linha-do-tempo.json --ordem "voce,teste-b,teste-c,voce,teste-b,teste-c,voce,teste-b,teste-c,teste-b+teste-c,voce,teste-c,teste-b" --rodadas 2 --meu-nome "SEU NOME DE EXIBIÇÃO" --cenario B3 --saida ~/TimbroProvas/B/B3/referencia.json
```

```bash
node score/cli.ts pontuar --sinais ~/TimbroProvas/B/B3/sinais.jsonl --referencia ~/TimbroProvas/B/B3/referencia.json
```

Para somar B3 e B4 (52 turnos), repita `--sinais` e `--referencia` em pares. Se o `derivar` disser que as contagens não fecham, ele lista as falas achadas: escreva os turnos à mão no mesmo formato do arquivo gerado (`turns`, em segundos desde `startedAtMs`).

**Relógio.** Se o `startedAt` do `linha-do-tempo.json` da Prova A vier sem frações de segundo, o alinhamento tem até 1 s de erro, do tamanho do atraso que a prova mede (limite de 2 s no p90). O `derivar` avisa quando isso acontece. Enquanto o ticket 02 não gravar milissegundos, use `--offset 0.5` no `pontuar` como correção média e registre o valor no resultado.

**O que me entregar** para o `docs/provas/RESULTADOS-B.md`:

- `~/TimbroProvas/B/<cenário>/` (`sinais.jsonl`, `host.jsonl`, `notas.md`, `dom/`, `trace/`);
- `~/TimbroProvas/A/<cenário>/` (`niveis.csv`, `linha-do-tempo.json`);
- as amostras de DOM já revisadas, prontas para entrar em `fixtures/dom/` sem nome nem link.

## Se algo der errado

| Sintoma | O que fazer |
|---|---|
| Popup fica em "Conectando à ponte…" | `ls ~/Library/Application\ Support/Mozilla/NativeMessagingHosts/` precisa mostrar `com.kauanbarateli.timbro.spike.json`. O binário precisa estar em `~/Library/Application Support/Timbro/spike/`. Rode `scripts/install-host.sh` de novo e **Reconectar**. |
| "Instale a ponte em Timbro › Configurações › Integrações." | Manifesto ausente. `scripts/install-host.sh`. |
| "Inicie a gravação no Timbro para vincular." | O host está em modo `idle`. `"$HOST" modo normal` e **Reconectar**. |
| "Abra o Timbro." | O host está em modo `app_closed`. `"$HOST" modo normal` e **Reconectar**. |
| `sinais.jsonl` não cresce | Confira o **Cenário** no popup. Cada cenário escreve na própria pasta. |
| Quer parar tudo | `scripts/uninstall-host.sh` remove o manifesto e o binário copiado. `~/TimbroProvas` fica. |
