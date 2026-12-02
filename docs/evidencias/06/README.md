# Evidências do ticket 06 · Áudio da reunião em faixa separada

O agente que fez o ticket trabalhou com o Kauan dormindo: **sem rodar captura real**. O `Timbro.app` nunca recebeu a permissão de áudio do sistema, e o agente não aceita diálogos do macOS pelo Kauan. Por isso **a evidência que o ticket pede, o `.md` de uma chamada de WhatsApp, ainda não existe e é a primeira coisa da seção "Para o Kauan conferir de manhã"**. Todo o resto foi verificado sem permissões, pelos arquivos desta pasta.

## O que está aqui

| Arquivo | O que prova |
|---|---|
| `make-test.txt` | Saída do `make test`, exit 0: 160 testes do `TimbroKit` (Swift Testing) e 217 da extensão (vitest). |
| `assinatura.txt` | `codesign -dvv` do `Timbro.app` (e-mail e team omitidos) e as frases de privacidade do `Info.plist`, entre elas a de áudio do sistema. |
| `telas/` | As telas do painel desenhadas fora da tela em 2x (`Timbro --render-states`): controles sem e com origem, gravando (só microfone, duas fontes, reunião muda), preparando, salvo, as quatro permissões, falha e o ícone gravando. |
| `comparacao-gravando-duas-fontes.png` | Quadro 03 (Figma 6-97), render e diferença, lado a lado em 3x. Texto igual, posições dentro de 1 a 2 pt. |
| `verificar-fluxo.sh` e `fluxo-com-falsos/` | O app inteiro com falsos no lugar das fontes, da permissão, do motor e das pastas: `saida.txt` (estado, tela, permissão que falta, subtítulo e aviso a cada passo), um JSON de estado por passo, `manifesto.json` e `exemplo-gerado.md`. |
| `verificar-captura-real.sh` e `captura-real/` | O `Timbro.app` de verdade (sem falsos) com o ScreenCaptureKit e um Firefox de teste: a faixa remota com o Firefox abrindo depois do início e já aberto, no build corrigido e no antigo. Só níveis. Veja "Captura real em 02/12". |

O `exemplo-gerado.md` vem de tons sintéticos e de falas combinadas (`CannedTranscriber`). **Não é fala real nem chamada real.**

## O que a verificação sem permissões prova

**Pelos testes** (`SessionMeetingAudioTests`, `TrackPlacerTests`, `TrackRecorderTests`, `MeetingAudioTests`), com duas fontes falsas que entregam áudio com horário de host, como as de verdade:

- **Sessão → Markdown com duas fontes:** arquivo-ouro `reuniao-microfone-e-remota.md` com **Você** e **Participante 1** intercalados por tempo, `origem: Firefox`, `falantes: [Você, Participante 1]` e a lacuna da faixa remota. Sem falas remotas, o Participante 1 não entra em `falantes`.
- **Alinhamento:** um bipe aos 2 s cai no mesmo quadro (±1 ms) nas duas faixas, mesmo com a remota começando 300 ms depois da origem e acabando 1 s antes do fim; as duas faixas têm exatamente a duração da gravação (6 s, 96 000 quadros).
- **Lacunas:** o manifesto guarda a partir de 100 ms (150 ms, 1,9 s e 2 s), o Markdown só a partir de 2 s, com o motivo certo ("áudio da reunião indisponível" ou "microfone indisponível"); começo atrasado (`startup`), queda no meio (`interruption`) e fim antecipado (`tail`).
- **Permissões:** áudio do sistema negado leva a `needsPermission(missing: [.systemAudio])`; as duas negadas, às duas; não decidida pede só a que falta; sem origem escolhida o áudio do sistema não é exigido; **Tentar novamente** depois de permitir nos Ajustes grava com as duas fontes; com o ScreenCaptureKit o que se exige é a gravação de tela.
- **Checagem de nível:** faixa remota muda depois do prazo vira o aviso "Sem áudio do Firefox"; some sozinho quando o som chega e ao encerrar; com som, não avisa; só microfone, não vigia.
- **Falha da fonte remota ao abrir:** `failed(capture)` com o nome do app, microfone parado, pasta apagada.
- **Escopo:** "Todo o áudio do Firefox: outras abas com som entram na gravação" para navegadores, "Todo o áudio do WhatsApp" para os outros.

**Pelo `verificar-fluxo.sh`** (o app de verdade com `--fake-session`):

- **A:** áudio do sistema negado → painel **Permitir áudio da reunião** (317×198, `faltam=['systemAudio']`) → permitido → **Tentar novamente** → Gravando "Microfone e áudio da reunião ativos" → a fonte da reunião cai por 2,6 s → volta → Encerrar → `.md` com Você e Participante 1 intercalados e a lacuna `> Lacuna de 00:00:04 a 00:00:08: áudio da reunião indisponível.`; o manifesto tem as duas faixas, a origem, o método (`tapApp`) e a lacuna da faixa remota.
- **B:** reunião muda → depois de 2 s (4 s no app de verdade) o subtítulo vira "Microfone ativo" com o aviso "Sem áudio do Firefox" → o som volta → "Microfone e áudio da reunião ativos".
- **C:** sem origem: "Microfone ativo" e uma só faixa.

**Um teste de leitura no Mac, sem diálogo** (programa descartável, fora do git): a consulta ao serviço `kTCCServiceAudioCapture` pelo framework TCC do sistema responde neste macOS 27.2.1 (para o processo que a chamou, `notDetermined`), e a lista de apps com áudio agrupa os processos auxiliares pelo `.app` mais externo e resolve o nome (Claude, Control Center). É a prova de que o símbolo privado existe e de que a listagem do Core Audio funciona sem permissão. **Não é prova de que o diálogo abre** para o `Timbro.app`.

### Diferenças em relação ao quadro, de propósito

- **Indicadores das duas fontes:** o quadro 03 mostra só o subtítulo de texto, "Microfone e áudio da reunião ativos". É o que está implementado. Com a reunião muda o subtítulo vira "Microfone ativo" e uma segunda frase avisa "Sem áudio do Firefox" (o quadro não tem este estado). Os indicadores moram em `SourceIndicators`, uma view própria, separada do vínculo com a reunião.
- **Permissão:** o quadro 02 não tem o link "Abrir Ajustes do Mac" (por isso 198 pt de altura, contra 182). Os textos novos: "Permitir áudio da reunião" (o do quadro), "Permitir microfone e áudio" (faltam as duas, com a frase dizendo qual é cada uma) e, no ScreenCaptureKit, a mesma tela com "gravação de tela e áudio do sistema".
- **Chip "Áudio da reunião":** mostra o nome do app escolhido (Firefox) em vez do rótulo fixo quando há uma escolha. O escopo real ("Todo o áudio do Firefox: outras abas com som entram na gravação") aparece **no menu do chip** (linha abaixo da lista, sem clique) e na dica ao parar o ponteiro; não cabe numa linha do painel de 317 pt. Mostrá-lo sempre visível pede uma linha a mais (cerca de 28 pt): decisão de design, fica para o Kauan.
- **O menu do chip não pode ser desenhado fora da tela** (o `ImageRenderer` não desenha o `Menu` do AppKit). `telas/01` e `telas/02` usam um chip igual no lugar. O menu de verdade só se confere clicando (roteiro, passo 3).
- Fonte do sistema no lugar da do quadro e pausa desligada até o ticket 07, como no ticket 05.

## Para o Kauan conferir de manhã

A primeira gravação real **vai abrir diálogos do macOS**, e só você pode aceitá-los: **Microfone**, **Gravação de áudio do sistema** (o tap), **Documentos** na primeira exportação e, talvez, **Reconhecimento de Fala** (veja `docs/evidencias/05/MOTOR-PROVISORIO.md`).

```bash
make run
```

**1. Uma chamada curta de WhatsApp** (ou, no lugar, qualquer chamada com uma segunda pessoa; o que vai para o git é só conteúdo de teste):

1. Combine com alguém, ou use outro celular, e **comece a chamada antes de abrir o painel**: o WhatsApp só aparece na lista depois que a chamada abre o áudio.
2. Clique no ícone do Timbro: abre **Gravar reunião**. Clique no chip **Áudio da reunião**. A lista mostra os apps com áudio agora, com **WhatsApp** entre eles; escolha. O menu mostra "Todo o áudio do WhatsApp" abaixo da lista, e o chip passa a dizer **WhatsApp**. Se o WhatsApp não aparece, feche o painel, fale ou toque algo na chamada e abra de novo.
3. Clique em **Iniciar gravação**. O macOS pede o microfone e o áudio do sistema: **Permitir**. Se o diálogo do áudio do sistema não aparecer e o painel pedir **Permitir áudio da reunião**, clique em **Abrir Ajustes do Mac**: o painel certo é Privacidade e Segurança → **Gravação de Tela e Áudio do Sistema** → **Somente Áudio do Sistema**. Ligue o Timbro lá e clique em **Tentar novamente**. (Se o link abrir só a janela de Privacidade, sem o painel certo, anote: a âncora é uma suposição.)
4. O painel vira **Gravando**: "Microfone e áudio da reunião ativos". Se em 4 s aparecer "Sem áudio do WhatsApp", **quem estiver na chamada precisa falar**; se continuar mesmo com a pessoa falando, a permissão de áudio do sistema não valeu: é o que a checagem de nível existe para mostrar.
5. Converse por uns 30 s, com as duas pessoas falando, uma de cada vez e uma vez as duas juntas.
6. Clique em **Encerrar gravação**. Aparece **Preparando transcrição** (duas faixas: a barra faz a primeira metade, depois a segunda), depois **Transcrição salva**.
7. **Confira o arquivo:**

   ```bash
   cat "$(ls -t ~/Documents/Reuniões/*.md | head -1)"
   ```

   Procure: `origem: WhatsApp`, `falantes: [Você, Participante 1]`, falas em ordem de tempo, cada uma de **Você** ou **Participante 1**, sem a sua voz duplicada como Participante 1 (se a outra pessoa estiver no alto-falante do Mac, o microfone pode ouvi-la: aí a mesma fala aparece nos dois; é o eco, tratado no ticket 08) e, se o WhatsApp caiu, a linha `> Lacuna de …`.
8. **As duas faixas devem ter a mesma duração** e a lacuna, se houve, aparece no manifesto. Faça isto com o painel ainda em **Transcrição salva**, antes de clicar em **Ver destino** ou no **X** (que apagam a pasta da sessão):

   ```bash
   s="$(ls -dt ~/Library/Application\ Support/Timbro/Sessoes/*/ | head -1)"
   afinfo "$s/microfone.caf" | grep "estimated duration"
   afinfo "$s/remota.caf" | grep "estimated duration"
   python3 -c "import json,sys; m=json.load(open(sys.argv[1])); print(m['sourceApp'], m['captureMethod'], m.get('gaps'))" "$s/manifesto.json"
   ```

9. **Guarde a evidência**, se o conteúdo puder ir para o git (só conteúdo de teste):

   ```bash
   cp "$(ls -t ~/Documents/Reuniões/*.md | head -1)" docs/evidencias/06/chamada-whatsapp.md
   ```

**2. Um vídeo no Firefox:**

1. Abra um vídeo com fala no Firefox e deixe tocando. Abra o painel, escolha **Firefox** no chip. O menu diz **"Todo o áudio do Firefox: outras abas com som entram na gravação"**: é o escopo real (decisão D13, o Firefox toca tudo por um único processo de áudio).
2. Grave uns 30 s e encerre. O `.md` deve ter as falas do vídeo como **Participante 1**. Se outra aba tocar som no meio, ele entra também: é o esperado.

**3. Se o tap não funcionar**, tente o ScreenCaptureKit (alternativa da D5), que pede a permissão de **Gravação de Tela** em vez da de áudio do sistema:

```bash
defaults write com.kauanbarateli.timbro capture.method screenCaptureKit
make run
```

Para voltar ao tap: `defaults delete com.kauanbarateli.timbro capture.method`. O ScreenCaptureKit exige o app aberto e visível para o macOS; **não foi testado** com o app real.

**4. Se algo falhar**, anote a mensagem exata do painel e veja o motivo técnico no log (textos e caminhos são privados):

```bash
log stream --level debug --predicate 'subsystem == "com.kauanbarateli.timbro"'
```

Ao terminar, apague o que sobrou de teste em `~/Library/Application Support/Timbro/Sessoes/` e o `.md` de teste, se não quiser guardá-lo.

## Reproduzir o que o agente rodou

```bash
make test
make lint
make build
docs/evidencias/06/verificar-fluxo.sh        # o fluxo com falsos, uns 50 s; feche o Timbro antes
build/DerivedData/Build/Products/Debug/Timbro.app/Contents/MacOS/Timbro --render-states /tmp/telas 2
```

## Captura real em 02/12 (ScreenCaptureKit)

Depois da noite, o agente do ticket 02 rodou o `Timbro.app` de verdade com `-capture.method screenCaptureKit` (o `claude` e o `Timbro.app` têm Microfone e Gravação de Tela; o áudio do sistema continua sem decisão, então o tap não foi testado). A faixa remota do Firefox saía **com som, muda, com som, muda** em rodadas seguidas, e o manifesto não mostrava lacuna: os buffers chegavam, todos com zeros. Só números e níveis aqui; nenhum áudio foi guardado (as pastas de sessão são apagadas ao dispensar, e `verificar-captura-real.sh` confere isso).

### A causa

Estava no Timbro, em `ScreenCaptureAudioSource`, e também no spike. O filtro por app do ScreenCaptureKit é uma lista de `SCRunningApplication`, **um por processo principal**. Duas coisas juntas deixavam a faixa muda:

1. **`first(where: bundleIdentifier)` escolhia um só.** Com o Firefox do dia a dia aberto e um segundo Firefox em outro perfil (`--no-remote --profile`), o macOS lista **duas** entradas `org.mozilla.firefox`, com PIDs diferentes. A ordem da lista não é estável: em 12 chamadas seguidas, uma veio invertida. Quem tocava era o outro processo, e o filtro não o incluía.
2. **O filtro era montado só ao começar.** Um Firefox aberto depois da gravação nunca entrava: 16 s de −∞ dBFS.

É por isso que "uma rodada sim, outra não": depende de qual instância a lista põe primeiro e de qual abriu depois. Não é a tela (há uma só), nem permissão (o mesmo processo gravou som em outras rodadas), nem o momento em que o Firefox cria o processo de áudio: os processos auxiliares (`plugin-container`, GPU) não aparecem como entradas à parte, o som deles sai pela entrada do processo principal.

### O que foi medido

Sonda descartável (fora do git), uma estratégia por vez, com o Firefox do dia a dia calado e um Firefox de teste com som. Na primeira e na última linha o Firefox de teste abre depois de a captura começar; nas duas do meio, os dois já estavam abertos:

| Filtro | Faixa remota |
|---|---|
| só a entrada que a lista trouxe ao começar (o que o código fazia) | −∞ dBFS nos 16 s |
| todas as entradas do bundle ID, montadas ao começar (com as duas já abertas) | −7 dBFS |
| só o PID que toca | −7 dBFS |
| todas, **refeito quando o conjunto de PIDs muda** (a correção) | −∞ até 4 s; filtro refeito aos 4,0 s; −7,3 a −9,7 dBFS dali em diante |

O spike (`timbro-spike record --method sck --source org.mozilla.firefox`), 27 s, mesmo cenário (Firefox de teste abre 5 s depois): antes, 1 327 buffers, **−120 dBFS o tempo todo**, 0 lacunas. Depois: evento `sck-filter-updated (PIDs 50449, 66426)` aos 5,4 s, som do 6º ao 26º segundo (21 s de 27), pico −17,5 dBFS, 0 lacunas e uma ressincronização de 20 ms na faixa remota logo depois do evento.

No app de verdade, `verificar-captura-real.sh` (níveis RMS de 0 a 1 de `session.levels.remote`, uma amostra por segundo, 12 s por cenário; "com som" é ≥ 0,002):

| Cenário | Build antigo (`main` de antes) | Build com a correção |
|---|---|---|
| **A** · o Firefox de teste abre 3 s depois de a gravação começar | 0 de 10 amostras com som, pico 0, nas duas rodadas | 8 de 10, pico 0,118 (primeira rodada: 6 de 10) |
| **B** · o Firefox de teste já estava aberto e tocando | 10 de 10 (primeira rodada: 9 de 10) | 8 de 9, pico 0,138 (primeira rodada: 9 de 10) |

As amostras sem som no começo do A são o intervalo até a página abrir e tocar; o `sck-filter-updated` aparece no log do app uma vez em cada cenário A e nenhuma no B (`log show --predicate 'eventMessage CONTAINS "Fonte: sck"'`; o detalhe com os PIDs é dado privado e não aparece). O B antigo deu som porque a lista pôs o processo certo primeiro naquelas rodadas: é a metade do problema que depende da ordem. As quatro sessões de cada build terminaram em `saved`.

### A correção

- `ScreenCaptureAudioSource` monta o filtro com **todos** os processos do bundle ID (e `appNotRunning` só se não houver nenhum) e, durante a gravação, confere de 1 em 1 s se o app ganhou ou perdeu processos. Só quando muda lista o ScreenCaptureKit e chama `updateContentFilter`. Cada refeita vira o evento de fonte `sck-filter-updated` (ou `sck-filter-failed`, que não derruba a gravação) no log.
- A decisão de quando refazer mora em `ScreenCaptureTargets`, uma estrutura pura com 8 testes (`ScreenCaptureTargetsTests`): sem mudança não consulta; processo novo entra; o filtro nunca fica vazio se o app inteiro fecha; se o ScreenCaptureKit ainda não lista um processo que o `NSRunningApplication` já vê, insiste até 5 ciclos; falha ao aplicar propõe de novo.
- **Custo medido:** a conferência de todo segundo, pelo `NSRunningApplication`, gasta 0,04 % de um núcleo (7,7 ms de CPU em 20 s). Listar o ScreenCaptureKit todo segundo, que é o que uma versão ingênua faria, gasta 0,77 % (155 ms em 20 s, uns 20 vezes mais), por isso só se lista quando o conjunto muda.
- O spike ganhou a mesma lógica quando a origem é um bundle ID. Com PID, o filtro continua sendo só aquele processo, para isolar um deles.

### O contrato da captura mudou?

O texto do escopo não muda: "Todo o áudio do Firefox: outras abas com som entram na gravação". O que muda é que isso passa a ser verdade para **todas as instâncias** do app com o mesmo bundle ID, como já era no tap: se o Kauan tiver dois perfis do Firefox abertos, o som dos dois entra. Antes, no `sck`, entrava o de uma instância só, sem aviso e sem critério. A interface não precisa de texto novo; vale uma frase na especificação (veja o relatório do agente).

### O que ainda não foi feito

- **O tap de processo no `Timbro.app`** continua sem execução real: ele depende de "Gravação de Áudio do Sistema" para o `Timbro.app`, que o Kauan não liberou. O agente não acionou o diálogo para o processo `claude` por conta própria.
- O WhatsApp (A7) e a troca de saída de som (A5) seguem como na Prova A.
- Rodar `verificar-captura-real.sh` depois do passo 3 do roteiro, quando a permissão existir, com `defaults write … capture.method tapApp` no lugar do argumento, é a comparação que falta entre os dois métodos.

### Reproduzir

```bash
docs/evidencias/06/verificar-captura-real.sh                # o build deste worktree, A e B, uns 3 min
docs/evidencias/06/verificar-captura-real.sh /caminho/Timbro # outro build, só informativo (a falha no antigo)
```

Feche qualquer Timbro antes. O Firefox de teste usa um perfil descartável e é encerrado pelo PID; o Firefox de quem usa a máquina não é tocado. `captura-real/resultado.txt` e `captura-real/resultado-build-informado.txt` são as saídas desta rodada.

## Tap numa reunião real (02/12, 09h10)

Depois que o Kauan liberou a Gravação de Áudio do Sistema, o orquestrador gravou pelo tap (`tapApp`) 1 min 31 s de uma reunião de verdade no Meet, no Firefox de uso diário. Usou o build da `main`, com preferências descartáveis e **Manter áudio** desligado. Aqui ficam só contagens; o `.md` fica em `~/TimbroProvas/tap/`, fora do git.

- A faixa da reunião teve som em 21 de 25 amostras (~1 por s) na segunda metade. O nível ficou entre 0,1 e 0,45 de RMS, com quedas só nas pausas de fala.
- O microfone ficou perto de 0,01 e virou uma fala de 1 palavra (**Você**): o Kauan quase não falou.
- O arquivo salvou 10 s depois de encerrar, pela Apple: 2 falas e 234 palavras de **Participante 1**. Sem o modelo de vozes na pasta do app, a reunião não foi separada em vozes.
- O manifesto traz `captureMethod` `tapApp`, a origem Firefox e uma lacuna. O detalhe da lacuna se perdeu com a pasta da sessão, apagada ao dispensar.

**Como abrir o app para o tap.** Executado direto do shell (`.../Timbro.app/Contents/MacOS/Timbro`), o Timbro herda as permissões do app que o lançou, e o tap caiu em **Permissão necessária** (`systemAudio`) mesmo com a permissão dada ao Timbro. Aberto pelo `open -n -a .../Timbro.app --args …` (LaunchServices, como o Finder e o `make run`), ele usa as próprias permissões, e o tap gravou. Os roteiros que abrem o binário direto (`verificar-captura-real.sh`, os fluxos) usam as permissões de quem os roda.

## O que a verificação sem permissões não cobre

- **O tap com o WhatsApp e com a troca de saída de som.** O tap de processo (`ProcessTapSource`, `CoreAudioHAL`) gravou uma reunião real no Firefox (seção acima). O WhatsApp (mais de um processo possível) e a troca de saída de som seguem como na Prova A, sem refazer.
- **O ScreenCaptureKit** (`ScreenCaptureAudioSource`): rodou de verdade em 02/12, na seção acima, com o Firefox. O WhatsApp e uma chamada longa ficam para o roteiro da manhã.
- **O diálogo de permissão de áudio do sistema** abrir de fato pelo `TCCAccessRequest` (símbolo privado), e a âncora `Privacy_AudioCapture` dos Ajustes. Se algum dos dois falhar, o painel de permissão aparece com **Tentar novamente** e o caminho manual acima.
- **O menu do chip** e o clique real do mouse (veja "Diferenças").
- **Eco do microfone** (a outra pessoa no alto-falante, ouvida pelo microfone): não é tratado aqui, é o ticket 08.
