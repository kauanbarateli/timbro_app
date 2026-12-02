# Prova A · Resultados da captura em duas faixas

**Status: parcial.** Os testes sem chamada estão feitos (seção 1). Os cenários A1 a A8 dependem das calls reais e seguem o [roteiro](../../spikes/capture/ROTEIRO.md). As linhas pendentes estão marcadas e a decisão D5 abaixo é **provisória** até elas.

Gravações em `~/TimbroProvas/A/`, fora do git. O executável é `spikes/capture` (`timbro-spike`).

## Prova A · 01/12/2026 a 02/12/2026 · MacBook Air M5, 16 GB, macOS 27.2.1, Xcode 27.2, Swift 6.4.2, Firefox 161.0, WhatsApp 26.46.74

### 1. Testes sem chamada

Fonte de som sintética: `afplay` e duas abas do Firefox tocando tons puros (440 Hz e 880 Hz, em loop). O microfone era o de entrada do cabo dos fones, com saída nos fones.

As gravações T1 a T5 foram feitas em 01/12/2026 com o Kauan na frente do Mac, que aceitou os avisos de Microfone e de Áudio do sistema. Depois disso nenhum aviso novo foi disparado. `timbro-spike status` confirma Microfone e Gravação de Tela como concedidos para o app que rodou os testes; o tap não tem consulta, e funcionou nesta sessão.

| Teste | Método | Passou | Medida | Observação |
|---|---|---|---|---|
| T1 · `afplay` tocando 440 Hz | tap-pid | sim | Tom na faixa remota, RMS −27,5 dBFS (esperado perto de −26). Faixas de 7,12 s e 7,12 s, 0 lacunas. | `selftest` repete este teste em 7 s. |
| T2 · Firefox, duas abas (440 Hz e 880 Hz) | tap-pid | sim, **as duas abas entram** | 440 Hz e 880 Hz com a mesma amplitude (0,0530, −25,5 dBFS). Faixas de 9,14 s e 9,14 s. | O tom de controle de 1 kHz não aparece (−137 dBFS). |
| T2 | tap-app (`org.mozilla.firefox`) | sim, **as duas abas entram** | Idêntico ao tap-pid. | Mesmo processo, ver 2. |
| T2 | sck (`org.mozilla.firefox`) | sim, **as duas abas entram** | Idêntico: 440 Hz e 880 Hz a −25,5 dBFS. Faixas de 9,20 s e 9,20 s. | Sem erro de permissão no app que rodou o teste. |
| T3 · pausa | tap-pid | sim | Linha do tempo 16,11 s = relógio 21,12 s − pausa 5,01 s. Diferença de duração entre as faixas 0,0 ms. | Pausa por `SIGUSR1`. Teclas `p` e `q` testadas à parte em um pseudoterminal (3 gravações juntas, `scripts/metodos`). |
| T4 · processo encerrado à força (`kill -9`) | tap-pid | sim, com ressalva | `microfone.caf` e `remota.caf` legíveis (6,84 s e 6,91 s) pelo `afinfo`, pelo `analyze` e por um leitor externo. | Sem `linha-do-tempo.json` e `niveis.csv`: eles só são escritos no fim. |
| T5 · três métodos ao mesmo tempo | tap-app, tap-pid, sck | sim | Três processos gravando o mesmo microfone e fontes diferentes, sem lacuna. Cada um com 0 lacunas e 1 ressincronização do microfone. | Base do `scripts/metodos`. |
| T6 · `analyze` com faixas sintéticas de voz (`say`, vozes Luciana e Eddy, bipes de 1 kHz) | analyze, sem captura | sim, depois de um ajuste | Defasagem +83,8 ms no início e +94,0 ms no fim (construídas com 83,4 e 93,7), deriva +10,2 ms em 27 s (construída com 10,3), vazamento −20,0 dB (construído com −20). | A voz sintética tem vogais tonais que o detector tratava como bipe, e o agrupamento emendava a fala toda num padrão só. Corrigido: o `analyze` só aceita tom de 850 a 1150 Hz com 0,12 a 0,45 s, e um padrão não passa de 3 s. Testes novos cobrem as duas regras. |
| A1 a A8 | | **pendente** | Ver [roteiro](../../spikes/capture/ROTEIRO.md). | |

Custo medido nos testes curtos (7 a 16 s): pico de 13 MB de memória e cerca de 0,2 s de CPU por gravação, 3,7 MB por minuto para as duas faixas (CAF de 16 bits, 16 kHz, mono). A medição de 15 min fica para o A8.

### 2. O que entra na faixa remota no Firefox

- **Não há isolamento por aba.** Com duas abas tocando ao mesmo tempo, o `list` mostra **um único processo de áudio do Firefox**, o processo pai (`firefox`). O som de todas as abas passa por ele.
- Por isso `tap-pid` no processo do Firefox e `tap-app` no `org.mozilla.firefox` são equivalentes, e o `sck` por app também captura as duas abas.
- Isso fecha a pergunta do A3 antes da call: o vídeo de outra aba **entra** na faixa remota nos três métodos. O A3 real só confirma com Meet e vídeo juntos.
- Confirma **D13** e **Q1**: o piloto grava o Firefox inteiro e o seletor avisa que outras abas com som entram.
- Os processos auxiliares do Firefox (`plugin-container`, `gpu-helper`) não aparecem na lista de áudio. A associação de processos ao app usa o bundle ID, o prefixo do bundle ID mais ponto e o caminho do executável dentro do `.app`. Ela vale para helpers com bundle ID diferente, como os do WhatsApp (a confirmar no A7).

### 3. Vazamento sem fones

**Pendente (A2).** O `analyze` já calcula o vazamento (nível do microfone contra o da remota em blocos de 100 ms) e a defasagem do bipe entre as faixas. Nos testes sem chamada o som saiu pelos fones, então não há medida acústica.

### 4. Deriva em 15 min

**Pendente (A8).** O gravador posiciona cada buffer pelo horário de host e mede, por faixa, o desvio do relógio do dispositivo contra o de host (`deriva.csv` e a seção "relógio" do `analyze`). A medida que decide é a defasagem do bipe no início e no fim.

Antecipações dos testes curtos, que **não** substituem o A8:

- A faixa remota do tap acompanha o relógio de host sem jitter relevante (p95 de 0 a 3 ms).
- O horário de host dos buffers do **microfone** tem jitter de uns 15 ms (p95 entre 14 e 16 ms). Posicionar buffer a buffer corrige o jitter e gera cerca de uma ressincronização por segundo. Por isso o posicionador corrige só pela média de uma janela de 10 buffers e só acima de 20 ms, e corrige na hora só acima de 100 ms.
- A inclinação da deriva medida em gravações de 7 a 16 s varia de −174 a +94 ms/min. É ruído de amostra curta. Só vale a partir de gravações de alguns minutos.

### 5. Observações que afetam os tickets seguintes

1. **O indicador "tocando" (▶) é fluxo de saída aberto, não som audível.** Uma vez, o `list` mostrou o Firefox tocando enquanto os tons gravados vinham mudos por alguns minutos, até abrir as abas de novo. A causa não foi determinada. O seletor do painel não deve prometer "tem som" só por esse indicador.
2. **O tap pode gravar mudo sem dar erro.** A primeira gravação, feita enquanto o aviso de permissão estava aberto, terminou sem erro e com a faixa remota muda. O app precisa checar o nível da faixa remota depois de iniciar e avisar "sem áudio do app". Não dá para depender de erro nem do vigia de 3 s sem buffers.
3. **As permissões ficam com o app responsável**, que aqui é o app que lançou o executável (Claude, ou o Terminal). No app real, que é um `.app` com `NSAudioCaptureUsageDescription`, ficam com o próprio Timbro.
4. **O CAF com tamanho de dados −1** (que significa "até o fim do arquivo") é legível depois de uma queda. A recuperação do ticket 08 não precisa consertar o áudio, mas precisa gravar a linha do tempo de forma incremental, porque hoje ela só é escrita no fim.
5. **Início de cada faixa:** o tap começa uns 55 a 76 ms depois da origem, o `sck` uns 131 a 173 ms e o microfone uns 115 a 309 ms. Isso é absorvido pelo posicionamento por horário de host. Buffers do tap: cerca de 10,7 ms. Buffers do `sck`: cerca de 20 ms.

### 6. Decisão proposta (provisória)

**D5 · método de captura:** `tap-app` como padrão, ou seja, um tap de processo agregando todos os processos do app pelo bundle ID, atrás de `AudioSource`. `sck` fica como segunda implementação atrás da mesma interface.

Motivos até aqui:

- Os três métodos capturam o Firefox com o mesmo nível (−25,5 dBFS). Nenhum se destaca pela qualidade.
- O tap pede só a permissão de **Áudio do sistema**. O `sck` pede **Gravação de Tela**, mais ampla, porque dá acesso à tela.
- `tap-app` é melhor que `tap-pid`: o PID muda a cada abertura do app e um app como o WhatsApp pode tocar por mais de um processo. O tap por app reconstrói quando o conjunto de processos muda.

O que mudaria a decisão, a conferir nas calls:

| Se a call mostrar | Então |
|---|---|
| `tap-app` não captura o WhatsApp (A7) | `sck` por app no WhatsApp, `tap-app` no Firefox. |
| Tap perde o áudio na troca de saída (A5) e não volta sozinho | Reforçar a reconstrução do tap ou preferir `sck` nesse caso. |
| Defasagem acima de 100 ms em 15 min (A8) | Priorizar a correção de deriva no gravador, no ticket 07. |
| Voz cruzada audível no A2 | Recomendar fones no painel e ativar a deduplicação de eco da seção 7 da especificação. |

**Escopo no Firefox [Q1/D13]:** confirmado como "Firefox inteiro, com aviso". A alternativa "só a aba do Meet" não existe com tap nem com `sck`.

### 7. Impacto nos tickets 06 e 07 (provisório)

- **06 · áudio da reunião em faixa separada.** Implementar `AudioSource` com o tap por app. Reaproveitar do spike a associação de processos por bundle ID, prefixo e caminho, a reconstrução quando o conjunto muda, o vigia de buffers e a checagem de nível. O seletor mostra "Firefox inteiro" com aviso. Tratar a permissão de Áudio do sistema e o caso de buffers mudos (observação 2).
- **07 · pausa, quedas e troca de dispositivo.** Reaproveitar o posicionamento por horário de host com suavização, pois o jitter do microfone torna inviável posicionar buffer a buffer. Reaproveitar a reação à troca de microfone (reinicia o motor de áudio, volta ao padrão) e à troca de saída (reconstrói o tap só se os buffers pararem). A correção de deriva só entra se o A8 pedir.
- **08 · recuperação.** Gravar a linha do tempo de forma incremental, não só no fim (observação 4).

**Muda a estimativa?** Provisório: não. A captura funciona nos três métodos com o mesmo custo de integração, e o posicionamento e a escrita à prova de queda já existem e são portáveis para o `TimbroKit`. A resposta final depende do A5 e do A8.

## Como reproduzir

```bash
cd spikes/capture
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
swift test                                         # 52 testes: posicionamento, pausas, CAF, correlação, análise
swift build -c release
.build/release/timbro-spike selftest               # tom do afplay pelo tap-pid, com microfone
.build/release/timbro-spike list
.build/release/timbro-spike record --method tap-app --source org.mozilla.firefox --out ~/TimbroProvas/A/_x --minutes 0.2
.build/release/timbro-spike analyze ~/TimbroProvas/A/_x
```
