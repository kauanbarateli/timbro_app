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

## O que a verificação sem permissões não cobre

- **O tap de processo de verdade** (`ProcessTapSource`, `CoreAudioHAL`): foi portado da Prova A e compila, mas não rodou dentro do `Timbro.app`. O comportamento com o Firefox (um processo só), com o WhatsApp (mais de um processo possível) e com a troca de saída de som são os da Prova A, e não foram refeitos.
- **O ScreenCaptureKit** (`ScreenCaptureAudioSource`): compila e é a alternativa selecionável, sem execução real.
- **O diálogo de permissão de áudio do sistema** abrir de fato pelo `TCCAccessRequest` (símbolo privado), e a âncora `Privacy_AudioCapture` dos Ajustes. Se algum dos dois falhar, o painel de permissão aparece com **Tentar novamente** e o caminho manual acima.
- **O menu do chip** e o clique real do mouse (veja "Diferenças").
- **Eco do microfone** (a outra pessoa no alto-falante, ouvida pelo microfone): não é tratado aqui, é o ticket 08.
