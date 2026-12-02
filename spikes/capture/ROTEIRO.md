# Prova A · Roteiro para rodar de manhã e nas suas calls

Para o ticket [02](../../docs/tickets/02-prova-a-captura-em-duas-faixas.md). Os cenários estão descritos em [PROVAS.md](../../docs/PROVAS.md#prova-a--captura) e o que já foi medido está em [RESULTADOS-A.md](../../docs/provas/RESULTADOS-A.md).

Tempo: uns 10 min de preparo e permissões, 10 min de teste sem call, uma call combinada de 17 min com mais 1 pessoa, uma chamada de WhatsApp e uma call natural de 15 min.

**Avise quem estiver na call de que ela será gravada.** Os arquivos ficam em `~/TimbroProvas/A/`, fora do git. Não commite nada dali.

**Uma diferença do PROVAS.md.** Em vez de gravar A1, A2 e A3 três vezes (um método por vez), o `scripts/metodos` grava os três métodos ao mesmo tempo, no mesmo take. A mesma fala vale para `tap-app`, `tap-pid` e `sck`, e a comparação fica justa. O custo é um pouco mais de CPU, que o A8 também mede.

## 1. Preparo e permissões (uma vez)

Use sempre o mesmo Terminal, porque o macOS dá as permissões para o app do terminal.

```bash
cd /Users/kauanbarateli/Desktop/Aplicativos/Timbro/.claude/worktrees/t02-prova-captura-70283a/spikes/capture
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
swift build -c release
```

Veja o estado das permissões sem disparar nenhum aviso:

```bash
.build/release/timbro-spike status
```

O macOS vai perguntar, só na primeira vez, **Microfone**, **Áudio do sistema** e, no `sck`, **Gravação de Tela**. Só você pode aceitar. Aceite todas. Uma permissão concedida no meio de uma gravação deixa aquela gravação muda, então depois de aceitar rode de novo até aparecer ✓ nas duas linhas do `selftest`.

```bash
.build/release/timbro-spike selftest
```

```bash
.build/release/timbro-spike record --method sck --source org.mozilla.firefox --out ~/TimbroProvas/A/_pre/sck --minutes 0.1 --sobrescrever
```

Se o macOS pedir para fechar e abrir o Terminal de novo depois da Gravação de Tela, faça isso e volte ao bloco `cd` acima. Depois rode `status` outra vez: Microfone e Gravação de Tela devem estar "concedida".

O bipe de prova (3 pulsos de 1 kHz):

```bash
mkdir -p ~/TimbroProvas/A && .build/release/timbro-spike beep --out ~/TimbroProvas/bipe.wav
```

Para tocar o bipe, abra uma aba do Firefox só com ele. Ela toca na hora, então abra uma vez agora, deixe a aba aberta e, quando o roteiro mandar, clique nela e aperte `Cmd+R`. Se não tocar, clique no botão de play da aba.

```bash
open -a Firefox ~/TimbroProvas/bipe.wav
```

Por que o bipe sai do seu Firefox e não do celular da outra pessoa: o supressor de ruído do Meet pode apagar um tom puro, e aí não haveria o que medir. Tocando do seu Firefox, o bipe entra na faixa remota pelo tap e, com alto-falante, volta pelo microfone. O `analyze` só reconhece como bipe um tom de 850 a 1150 Hz com 0,12 a 0,45 s, então se a outra pessoa tocar um bipe de outra frequência, ele não conta.

**O roteiro falado.** Você lê os turnos **ímpares** e a outra pessoa os **pares**, de [PROVAS.md](../../docs/PROVAS.md#roteiro-falado). No turno 10, vocês dois falam juntos por uns 3 s, cada um repetindo a própria frase anterior. Se o texto acabar antes do tempo, comecem de novo.

## 2. Teste sem call (uns 10 min, sozinho)

Eu já medi isto nesta máquina, com o app que me rodou. Aqui você confirma no **seu Terminal**, que tem a própria identidade nas permissões.

Abra no Firefox um vídeo qualquer com som contínuo e deixe tocando em volume baixo. Depois:

```bash
.build/release/timbro-spike list | grep -iE "firefox|◆"
```

Deve aparecer uma linha com `◆ ▶` e o Firefox. Grave os três métodos ao mesmo tempo por 20 s:

```bash
scripts/metodos ~/TimbroProvas/A/T1 0.35 auto
```

Confira se a faixa remota tem som nos três (RMS da remota acima de −60 dBFS; "silêncio" ou −120 significa que a permissão faltou):

```bash
for m in tap-app tap-pid sck; do echo "── $m"; .build/release/timbro-spike analyze ~/TimbroProvas/A/T1/$m | sed -n '3,6p'; done
```

Segunda aba. Abra **outro** vídeo noutra aba, com os dois tocando, e rode:

```bash
.build/release/timbro-spike list | grep -iE "firefox|◆|tocando"
```

O esperado é continuar com **um** processo do Firefox tocando, o que indica que não há isolamento por aba. Se aparecerem dois, me avise: o `tap-pid` conseguiria isolar a aba do Meet.

## 3. Call combinada (Meet no Firefox, com mais 1 pessoa)

Entrem numa call do Meet no Firefox. Deixe no Firefox só a aba do Meet, a aba do bipe e, no A3, a aba do vídeo. Cada comando abaixo **ocupa o Terminal** até terminar sozinho. Espere ele imprimir "Gravando" antes de começar a falar.

| Bloco | Cenário | Como estar | Duração |
|---|---|---|---|
| 1 | A1 · com fones | Fones de cabo ligados | 3 min |
| 2 | A2 · sem fones | Fones desligados, som no alto-falante | 3 min |
| 3 | A3 · vídeo em outra aba | Fones ligados | 2 min |
| 4 | A4 · minimizada | Fones ligados | 1,5 min |
| 5 | A5 · troca de dispositivo | Fones ligados | 2 min |
| 6 | A6 · pausas | Fones ligados | 5 min |

Depois de cada bloco, confira em 5 s que a faixa remota gravou (troque `A1` pelo cenário):

```bash
.build/release/timbro-spike analyze ~/TimbroProvas/A/A1/tap-app | sed -n '3,6p'
```

### Bloco 1 · A1 · Meet com fones (3 min)

```bash
scripts/metodos ~/TimbroProvas/A/A1 3 auto
```

Leiam o roteiro todo. Ninguém toca vídeo nem bipe. Depois, ouça o microfone de uma das pastas e anote **se dá para ouvir a voz da outra pessoa nele**:

```bash
open ~/TimbroProvas/A/A1/tap-pid/microfone.caf
```

### Bloco 2 · A2 · Meet sem fones (3 min)

Tire o cabo dos fones. O som passa a sair pelo alto-falante do Mac e o microfone passa a ser o do MacBook. Volume médio, não no máximo.

```bash
scripts/metodos ~/TimbroProvas/A/A2 3 auto
```

- Uns 15 s depois do "Gravando": clique na aba do bipe e aperte `Cmd+R`. Volte para a aba do Meet.
- Leiam o roteiro todo.
- Quando o relógio passar de 2 min 40 s: toque o bipe de novo, do mesmo jeito.

Anote se a voz da outra pessoa aparece no microfone.

### Bloco 3 · A3 · Vídeo em outra aba (2 min)

Plugue os fones de novo. Abra uma segunda aba com um vídeo ou música de som contínuo, em volume médio.

```bash
scripts/metodos ~/TimbroProvas/A/A3 2 auto
```

- Do início até 1:00: **ninguém fala**. Só o vídeo toca. Isso mede o vídeo sozinho.
- De 1:00 a 2:00: leiam os turnos 1 a 7.
- Durante os 60 s de silêncio, abra uma segunda janela do Terminal e rode isto (mostra se o Meet e o vídeo usam processos diferentes do Firefox):

```bash
cd /Users/kauanbarateli/Desktop/Aplicativos/Timbro/.claude/worktrees/t02-prova-captura-70283a/spikes/capture && .build/release/timbro-spike list > ~/TimbroProvas/A/A3/list.txt; cat ~/TimbroProvas/A/A3/list.txt | grep -iE "firefox|◆"
```

### Bloco 4 · A4 · Chamada minimizada (1,5 min)

```bash
scripts/metodos ~/TimbroProvas/A/A4 1.5 auto
```

- Leiam o roteiro normalmente por uns 15 s.
- Minimize o Firefox (`Cmd+M`) e troque de Space (`Ctrl+→`). Fique assim 1 min e continuem falando.
- Volte antes do fim.

### Bloco 5 · A5 · Troca de dispositivo (2 min)

```bash
scripts/metodos ~/TimbroProvas/A/A5 2 auto
```

- Leia o roteiro com os fones ligados.
- Aos **40 s**: puxe o cabo dos fones. A saída vai para o alto-falante e o microfone vira o do MacBook.
- Aos **1:20**: plugue de novo.
- Anote o horário aproximado de cada troca. O gravador também registra.

### Bloco 6 · A6 · Pausas (5 min)

Para pausar e continuar, aperte `p` **na janela do Terminal**. Se preferir ficar na janela do Meet, abra outra aba do Terminal e rode `pkill -USR1 -f "timbro-spike record"` (cada vez que rodar, alterna a pausa).

```bash
scripts/metodos ~/TimbroProvas/A/A6 5 auto
```

| Quando | O que fazer |
|---|---|
| 1:00 | Pausar (`p`). Continuem conversando. |
| 1:20 | Continuar (`p`). |
| 2:30 | Pausar. |
| 2:50 | Continuar. |
| 4:00 | Pausar. |
| 4:15 | Continuar. |

Os 5 min são de relógio. As faixas devem sair com 5 min menos as três pausas, cerca de 4 min 25 s, e com a mesma duração.

## 4. Chamada de WhatsApp (A7)

Chamada individual no WhatsApp desktop, de pelo menos 3 min, com mais 1 pessoa. Antes de gravar, confirme que o WhatsApp aparece com áudio:

```bash
.build/release/timbro-spike list | grep -i whatsapp
```

```bash
scripts/metodos ~/TimbroProvas/A/A7 3 auto net.whatsapp.WhatsApp
```

Se `auto` disser que não achou processo, o WhatsApp ainda não está com a chamada conectada: espere o outro atender e rode de novo.

## 5. Call natural longa (A8)

Uma call de pelo menos 15 min, de preferência **sem fones**, para o bipe aparecer nas duas faixas. Se a call durar mais, troque o 15 por 30 ou 60.

```bash
scripts/metodos ~/TimbroProvas/A/A8 15 auto
```

- Uns 15 s depois do "Gravando": toque o bipe (aba do bipe, `Cmd+R`).
- Quando faltar cerca de 1 min: toque o bipe de novo.
- O resto da call é normal. Não precisa ler o roteiro.

## 6. Anotações

Preencha rapidamente e me mande junto com o aviso de que terminou.

| Cenário | Voz cruzada audível no microfone (sim ou não) | Observações (horários de troca, falhas, o que estava tocando) |
|---|---|---|
| A1 | | |
| A2 | | |
| A3 | | |
| A4 | | |
| A5 | | |
| A6 | | |
| A7 | | |
| A8 | | |

## 7. Se algo der errado

| Sintoma | O que fazer |
|---|---|
| "Aguardando ... aparecer na lista de processos de áudio" | O app ainda não tocou som. Faça o outro falar ou toque algo e rode de novo. |
| `remota.caf` muda | Provavelmente uma permissão foi concedida durante a gravação. Rode o cenário de novo. |
| Fechou o Terminal ou travou no meio | Os `.caf` continuam legíveis, mas sem linha do tempo. Avise qual cenário foi, para eu tratar. |
| O macOS não pergunta e a gravação sai muda | Ajustes › Privacidade e Segurança › Microfone, Gravação de Tela e Áudio do Sistema: ative o Terminal. |
| Quer usar permissões próprias, sem depender do Terminal (não validado) | `scripts/build.sh` e depois `SPIKE_APP=1 scripts/metodos ...` com os mesmos argumentos. |

Quando terminar, me avise. Eu rodo `analyze` em cada pasta (`~/TimbroProvas/A/<cenário>/<método>`), preencho o [RESULTADOS-A.md](../../docs/provas/RESULTADOS-A.md) e proponho a decisão D5.
