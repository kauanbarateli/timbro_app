# Evidências do ticket 07 · Pausa, quedas de fonte e troca de dispositivo

O agente que fez o ticket trabalhou **sem rodar captura real**: o `Timbro.app` não recebeu permissão de microfone nem de áudio do sistema, e o agente não aceita diálogos do macOS pelo Kauan. Por isso **a verificação manual que o ticket pede, desconectar o headset no meio da gravação, ainda não foi feita e é a primeira coisa da seção "Para o Kauan conferir"**. O resto foi verificado sem permissões, pelos arquivos desta pasta.

## O que está aqui

| Arquivo | O que prova |
|---|---|
| `make-test.txt` | Saída do `make test`, exit 0: 266 testes do `TimbroKit` (Swift Testing), 217 da extensão (vitest) e os testes do instalador da ponte. |
| `telas/` | As telas do painel desenhadas fora da tela em 2x (`Timbro --render-states`). As novas do ticket: `05b` a `05d` (microfone sem sinal, reunião sem sinal, microfone trocado) e `05e` a `05g` (pausado só com o microfone, com as duas fontes, e por causa do repouso do Mac). |
| `verificar-fluxo.sh` e `fluxo-com-falsos/` | O app inteiro com falsos no lugar das fontes, do repouso e do disco: `saida.txt` (estado, tela, motivo da pausa, subtítulo, aviso e nível a cada passo), um JSON de estado por passo e dois exemplos gerados, `exemplo-pausas-e-lacuna.md` e `exemplo-disco-cheio.md`, cada um com o seu manifesto. |

Os `.md` de exemplo vêm de tons sintéticos e de falas combinadas (`CannedTranscriber`). **Não são fala real.** Por isso, no exemplo do disco cheio, as falas do modo falso têm sempre os mesmos tempos.

## O que a verificação sem permissões prova

**Pelos testes** (`SessionPauseTests`, `TrackRecorderPauseTests`), com fontes falsas que entregam áudio com horário de host como as de verdade:

- **Três pausas** (30 s, 5 min e 5 s, no meio de 65 s gravados), uma vez com a fonte que **para** ao pausar e outra com a que **teima em entregar** durante a pausa. Arquivo-ouro `tres-pausas.md`: o Markdown diz `duracao: "00:01:05"`, não os 400 s do relógio, e as falas ficam nos tempos da linha do tempo. A faixa tem exatamente 65 s (1 040 000 quadros), cada bipe cai na sua posição (5, 15, 35 e 45 s) e o bipe que a fonte teimosa entregou dentro da pausa não aparece. A pausa **não vira lacuna**; o manifesto a registra com posição, duração e motivo.
- **Pausar e continuar:** `paused(elapsed:)` leva o tempo gravado e o contador parado; ao continuar, o início efetivo anda para a frente. Ações fora de lugar (pausar sem gravar, continuar gravando, pausar duas vezes) são ignoradas e não tocam nas fontes. As duas fontes são pausadas e retomadas, em ordem. Encerrar com a gravação pausada salva o que foi gravado. O vínculo com a extensão recebe `paused` e `recording`.
- **Quedas de fonte:** 4 s sem buffers do microfone → aviso "Microfone sem sinal", lacuna de 4 s no manifesto e `> Lacuna de 00:00:20 a 00:00:24: microfone indisponível.` no Markdown; o aviso some quando a fonte volta. A queda da reunião cita o app ("Firefox sem sinal"). Menos de 3 s não é queda, e a vigília não confere pausada nem acusa queda logo depois de continuar.
- **Troca de microfone:** o aviso "Microfone trocado" (com o nome do novo dispositivo na explicação) dura até o fim da gravação; a lacuna do intervalo da troca fica no manifesto. A regra de qual microfone grava (`MicrophoneSelection`) tem os quatro casos: sem escolha, escolhido presente, escolhido ausente e nenhum.
- **Repouso do Mac:** a sessão pausa com `systemSleep` no manifesto, **continua pausada depois de uma hora de repouso** até a pessoa continuar, e o Markdown não conta essa hora nem anota lacuna. Repouso com a pessoa já pausada, ou sem gravar, não muda nada.
- **Disco:** abaixo de 500 MB no início, a gravação não começa e o painel diz quanto precisa (`failed(storage)`); com 500 MB começa; sem como medir, começa. Abaixo de 200 MB a gravação encerra sozinha, preserva o trecho (faixa com os 30 s gravados) e escreve a nota `> Gravação encerrada em 00:00:30: pouco espaço livre no disco.` (arquivo-ouro `disco-cheio.md`, `endReason: diskFull` no manifesto). Entre 200 e 500 MB continua. Pausada, o disco não encerra, mas **continuar** com o disco abaixo de 200 MB encerra.
- **Amplitude:** `Session.levels` traz o RMS de cada faixa, separado do estado; o limitador (`LevelThrottle`) publica no máximo 30 vezes por segundo sem perder o que chegou no intervalo; pausada ou parada, a amplitude cai a zero.
- **Gravador (`TrackRecorder`):** a pausa descarta o que cai nela pelo horário de host, entregue ou não; um pedaço que atravessa o começo ou o fim da pausa fica só com as partes de fora; encerrar durante a pausa completa a faixa até onde a pausa começou; uma queda depois de uma pausa fica na posição certa da linha do tempo.
- **Deriva:** a Prova A mediu menos de 0,1 ms por minuto. A regra de 20 ms da seção 6 já estava no `TrackPlacer` (tolerância de 20 ms com suavização, `TrackPlacerTests`), e a pausa não a atrapalha: o posicionador vê o relógio parado. **Não foi preciso código novo de deriva.**

**Pelo `verificar-fluxo.sh`** (o app de verdade com `--fake-session`, cerca de 2 minutos):

- **A:** pausa pelo gancho (com a fonte teimando) → Pausado, `motivo=user`, nível zero → continua → repouso do Mac (`sleep`) → Pausado, `motivo=systemSleep` → "acorda" e continua pausado → continua → o microfone cai por 4,5 s → aviso "Microfone sem sinal" e o subtítulo vira "Áudio da reunião ativo" → volta → terceira pausa → Encerrar. O `.md` tem duração só do gravado (23 s para 23 s + 15 s de pausas) e `> Lacuna de 00:00:11 a 00:00:17: microfone indisponível.`; o manifesto tem as três pausas (`user`, `systemSleep`, `user`) com posição e duração.
- **B:** a fonte da reunião cai → "Firefox sem sinal" e o subtítulo vira "Microfone ativo" → volta.
- **C:** disco abaixo de 200 MB → a gravação encerra sozinha em até 1 s (no app de verdade a checagem é a cada minuto) → salvo, com a nota de encerramento no fim do `.md` e `endReason: diskFull`.
- **D:** Encerrar com a gravação pausada → salvo.

## Diferenças em relação à especificação e aos quadros, de propósito

- **Quadro Pausado (Figma 6-99).** Esta sessão não tinha acesso ao Figma. O painel **Gravação pausada** foi feito em código com a estrutura do quadro 03 "Gravando" (D10): título "Gravação pausada" com anel no lugar do ponto, contador parado e apagado, o mesmo botão **Encerrar gravação**, e o quadrado de pausa vira **Continuar** (triângulo). Abaixo do contador: "Microfone e áudio da reunião pausados" e a linha do vínculo, ou "O Mac entrou em repouso. Continue quando quiser." quando a pausa veio do repouso. **Falta a comparação com o quadro 6-99** e o seu aceite.
- **`recording(startedAt:)` é o início efetivo.** A cada pausa ele anda para a frente, para o contador do painel (agora menos o início) mostrar só o tempo gravado. O início real da sessão fica no manifesto (`startedAt`).
- **`AudioSource` ganhou `pause()` e `resume()`** com implementação padrão que não faz nada: o gravador descarta o que cai na pausa pelo horário de host, então uma fonte que não pare não estraga a faixa. O **microfone** de verdade para o `AVAudioEngine` (o indicador de microfone do macOS apaga na pausa). O **tap de processo e o ScreenCaptureKit seguem abertos** durante a pausa, e o gravador descarta o áudio.
- **Pausa do repouso abre o painel sozinha** (como salvo, falha e permissão): sem isso a reunião seguiria sem gravar e a pessoa não saberia ao acordar o Mac.
- **Início sem espaço:** a especificação não tem estado para "menos de 500 MB". O painel usa `failed(storage, recoverable: false)` com o texto "O Mac tem menos de 500 MB livres. Libere espaço para gravar."
- **Nota de disco no Markdown:** `Gap.Reason.diskFull` é um ponto, e o renderizador o escreve como "> Gravação encerrada em HH:MM:SS: pouco espaço livre no disco." em vez de "Lacuna de … a …".
- **Manifesto:** campos novos `pauses` (posição, duração e motivo de cada pausa) e `endReason`.
- **Ganchos de depuração:** `session pause` e `session resume` agora pausam e retomam a **sessão** (que avisa o vínculo, e o `collect` da ponte sai por aí), e não só o vínculo. O e2e do ticket 11 continua valendo. Novos: `mic-drop`, `mic-sound`, `sleep`, `disk-full` e `disk-ok`.

## Para o Kauan conferir de manhã

Estas verificações **abrem diálogos do macOS** e só você pode aceitá-los (microfone e áudio do sistema, se ainda não aceitou; Documentos na primeira exportação).

```bash
make run
```

**1. Desconectar o headset no meio da gravação (o critério que falta do ticket).** Use um headset ou AirPods com microfone. Para ver também a faixa remota, deixe uma chamada (Meet no Firefox, WhatsApp) tocando e escolha o app no chip **Áudio da reunião**; sem isso, o teste vale só para o microfone.

1. Conecte o headset. Clique no ícone do Timbro e, no chip **Microfone**, escolha o headset. Escolha também a origem do áudio da reunião, se for testar com chamada.
2. **Iniciar gravação**. Fale uma frase ("primeira frase, com o headset").
3. **Desligue o headset** (desconecte o Bluetooth ou tire o cabo). Espere uns 3 s.
4. O painel Gravando deve mostrar o aviso **Microfone trocado**; passe o ponteiro sobre ele: a dica diz que passou a gravar com o microfone do Mac. A gravação continua, e o contador não para.
5. Fale outra frase ("segunda frase, com o microfone do Mac") e **Encerrar gravação**.
6. Abra o `.md`: as **duas frases** devem estar lá, a segunda depois da primeira, com os tempos certos. A lacuna da troca dura uma fração de segundo e **não aparece** no Markdown (só lacunas de 2 s ou mais); ela fica no `manifesto.json` (`gaps`, tipo `interruption`).
7. Para ver o manifesto, abra a pasta **antes** de fechar o painel de resultado (fechar apaga a pasta da sessão, salvo com **Manter áudio**): `open ~/Library/Application\ Support/Timbro/Sessoes`.

Repita com o headset como **microfone padrão do Mac** (chip em "Padrão do sistema" e o headset escolhido em Ajustes do Sistema → Som → Entrada): o resultado deve ser o mesmo. Se a gravação **parar de captar** depois de desligar o headset (o aviso "Microfone sem sinal" aparece e não sai), me avise: é o `AVAudioEngineConfigurationChange` que a fonte trata em `MicrophoneSource.reconfigure`, e eu só pude testar a regra de escolha, não o motor.

**2. Pausar e continuar, de verdade.** Grave uns 20 s, clique no botão de **pausa** (o quadrado ao lado de **Encerrar gravação**). O painel vira **Gravação pausada** com o contador parado, e **o indicador laranja de microfone do macOS apaga**. Espere 15 s, clique em **Continuar** (o triângulo) e fale mais 20 s. O `.md` deve dizer `duracao` perto de 40 s, não de 55 s, e as falas devem seguir sem buraco.

**3. Repouso do Mac.** Com uma gravação em andamento, use o menu Apple → **Repouso**, espere uns 10 s e acorde o Mac. O painel deve abrir sozinho em **Gravação pausada** com "O Mac entrou em repouso. Continue quando quiser." **Continuar** é manual.

**4. Compare o painel Pausado com o quadro 6-99 do Figma** (`telas/05e`, `05f` e `05g`) e diga o que ajustar.

## O que ficou de fora

- **Disco de verdade.** O disco cheio é simulado (a checagem é injetada). O número que o app usa é o espaço do volume da pasta das sessões, com o que o macOS libera sozinho.
- **Erros de escrita no arquivo da faixa.** Se o disco encher entre uma checagem e outra e a escrita falhar, o `TrackRecorder` só registra no log e a faixa fica mais curta. A checagem de 200 MB a cada minuto existe para isso não acontecer; gravar um erro de escrita em `Session.warning` ficou para depois.
- **O tap de processo não "pausa".** Segue aberto, e o macOS mostra o indicador de gravação de áudio do sistema durante a pausa.
- **Relógio depois do repouso.** O horário de host (`mach_absolute_time`) não anda com o Mac dormindo, e o relógio de parede anda. O `Link` converte pelo relógio de parede, com as suas próprias pausas, e fica certo; já `Timeline.recordingTime(atWallClock:)` (que ninguém usa ainda) erraria depois de um repouso. Quem for usá-la (tickets 13 e 14) precisa saber.
- **Ícones.** O ícone flutuante e o da barra de menus mostram a pausa como "não gravando". As poses de pausa e a amplitude real são do ticket 17, que já tem `Session.levels`.
