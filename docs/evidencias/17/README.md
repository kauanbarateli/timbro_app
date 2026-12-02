# Evidência · ticket 17 · Ícones flutuantes e Aparência

O que está aqui, o que ficou para o Kauan fazer e como repetir. Tudo foi verificado **sem gravação de tela, sem acessibilidade e sem diálogo de permissão**: com PNGs desenhados fora da tela, com capturas da janela de verdade pelo próprio app, com o `dump-state` do build Debug e com o `top`. A parte que precisa do Instruments e de uma gravação de tela está no [roteiro do Kauan](#o-que-falta-para-o-kauan).

## O que foi feito

- **Cinco formatos** do ícone flutuante: Redondo (o de antes, e o padrão), Pílula, Quadrado, Orbe e Timbro. Todos reagem ao áudio real da captura (`Session.levels`, o maior entre microfone e áudio da reunião).
- **Sete poses**, uma por estado da sessão: repouso, gravando, pausado, processando, escrevendo o Markdown, salvo e falha. "Salvo" dura 2,5 s e o ícone volta ao repouso (o painel do resultado segue aberto). Falha cobre falta de permissão, falha, gravação interrompida e pasta indisponível: o ícone só sinaliza, o painel diz o quê.
- **Reduzir Movimento**: cada pose é uma imagem fixa e o ícone não tem relógio. Sobra só o fio de opacidade da troca de pose.
- **Aba Aparência** das Configurações: cartões dos cinco formatos, prévia na tela com **Simular gravação** (amplitude simulada só ali), **Usar este formato** (troca na hora, no mesmo lugar, e guarda em `appearance.iconStyle`). O tema escuro, que já estava lá, continua embaixo.
- **Camadas.** O ícone são três camadas: corpo (forma, cor, sombra), glifo (a onda, o balão ou o orbe, um `Canvas`) e selo (✓ e !). A amplitude só passa pelo `Canvas` do glifo:

  ```text
  Session.levels ──withObservationTracking──▶ AppDelegate.trackLevels ──▶ AmplitudeSource.setTarget
                                                      (um Float, fora do @Observable)
  TimelineView(.animation(minimumInterval: 1/30)) ──▶ AmplitudeSource.frame ──▶ IconMotion ──▶ Canvas
  ```

  Nada de `@Observable` guarda o nível: o corpo e o selo não são reavaliados quando a amplitude muda, e o glifo desenha no próprio relógio. O relógio só existe quando a pose se mexe (`IconMotion.frameRate`): gravando, processando e escrevendo, 30 quadros por segundo; em qualquer outra pose, nenhum. Pausado, salvo, falha, repouso e Reduzir Movimento são imagens paradas.
- **Núcleo testável** em `TimbroKit/Interface`: `IconStyle` (formatos, geometria e onde o mouse responde), `IconPose` (estado da sessão → pose), `IconAmplitude` (RMS → decibéis → medidor com subida de 50 ms, queda de 280 ms e uma trilha por barra), `IconMotion` (a altura de cada barra e o tamanho do orbe, como função pura, com as poses fixas de Reduzir Movimento) e `SimulatedAmplitude` (frases de 2,4 s com 0,7 s de pausa). 34 testes novos; a suíte inteira tem 535 de Swift e 246 da extensão, todos verdes (`make-test.txt`).

## Quadros desenhados (`quadros/`)

Gerados por `Timbro --render-icons pasta 2`, a partir do mesmo código do app.

| Arquivo | O que mostra |
|---|---|
| `01-estilos-e-poses.png` | Os cinco formatos nas sete poses. Compare com as pranchas 04, 05, 09 e 10. |
| `02-reduzir-movimento.png` | O mesmo, com Reduzir Movimento: a pose de gravando é a fixa, no meio da faixa. |
| `03` a `07-amplitude-*.png` | Folha de contato de cada formato gravando: 16 quadros, de 0,2 em 0,2 s, de uma frase simulada e da pausa depois dela. O Timbro repete as três amplitudes da prancha 10 (baixa, média e alta). |

## Janela de Configurações › Aparência (`abas/`)

Gerado por `Timbro --render-settings pasta 2`: um cartão marcado por formato (`01-aparencia-*.png`), o Orbe gravando com um quadro fixo da amplitude simulada (`01b`) e o Timbro em uso com a Pílula marcada (`01c`, o ponto verde e **Em uso** no cartão do Timbro e a marca no da Pílula).

## O ícone de verdade, no app aberto (`telas/`)

Capturas do `NSPanel` do ícone, em 4×, feitas pelo próprio app durante `verificar-fluxo.sh`: cada formato em repouso, e Orbe e Redondo gravando (com o tom do microfone falso), pausados, salvos e em falha. `reduzir-movimento-*-gravando.png` são as três poses fixas com Reduzir Movimento ligado.

## Verificação ao vivo (`fluxo-com-falsos/`)

`verificar-fluxo.sh` abre o app com `--fake-session` e preferências descartáveis, e confere pelo `dump-state` (o JSON de cada passo fica na pasta; `saida.txt` é a saída):

| | O que confere |
|---|---|
| **A** | Marcar um cartão só muda a prévia; **Usar este formato** troca o ícone no mesmo lugar (o centro não anda), muda a janela (74 × 74 pt; 106 × 70 na Pílula), guarda a escolha, e ela sobrevive a fechar e abrir o app. A área que responde ao mouse acompanha a forma: centro e borda sim, canto e fora não. Parado, nenhum formato desenha quadro. |
| **B** | No Orbe e no Redondo: gravando, o nível da captura chega ao ícone e ele desenha a 30 quadros por segundo; pausado, a pose muda e os quadros param; ao parar, passa por processando até salvo; salvo volta ao repouso sozinho; falta de permissão vira a pose de falha. |
| **C** | A prévia para quando sai de vista: janela fechada, minimizada, outra aba, ou em repouso. Volta ao reabrir, restaurar e voltar à aba. |
| **D** | Com `TIMBRO_REDUCE_MOTION=1` (Orbe, Timbro e Redondo): repouso e gravando sem relógio e sem quadros, mesmo com o microfone tocando. |

Resultado da última execução, no build final: **57 verificações, nenhuma falhou** (`fluxo-com-falsos/saida.txt`).

## CPU

Medida com o `top` (`medir-cpu.sh`), porque o Instruments pede a permissão de depuração de processos que um agente não tem. Cada célula é a média de quatro amostras de 2 s, em % de um núcleo (M5), com o painel recolhido; entre parênteses, acordares por segundo. **Gravando** é a sessão inteira: microfone falso tocando um tom, medidores, relógio da sessão e o ícone a 30 quadros por segundo. **Sem relógio** é a mesma gravação com Reduzir Movimento forçado: a diferença entre as duas colunas é o custo da animação do ícone.

| Formato | Repouso | Gravando | Gravando, sem relógio | Custo da animação |
|---|---|---|---|---|
| **Build Debug** (teto) | | | | |
| Redondo | 0,0% | 5,8% | 2,1% | 3,7 pontos |
| Pílula | 0,0% | 7,2% | 2,3% | 4,9 pontos |
| Quadrado | 0,0% | 7,2% | 2,1% | 5,1 pontos |
| Orbe | 0,0% | 7,1% | 2,2% | 4,9 pontos |
| Timbro | 0,0% | 5,9% | 2,1% | 3,8 pontos |
| **Mesmo código com `-O`** (estimativa) | | | | |
| Redondo | 0,0% | 4,8% | 1,1% | 3,7 pontos |
| Pílula | 0,0% | 5,5% | 1,1% | 4,4 pontos |
| Quadrado | 0,0% | 5,2% | 1,1% | 4,1 pontos |
| Orbe | 0,0% | 6,1% | 1,2% | 4,9 pontos |
| Timbro | 0,0% | 4,8% | 1,1% | 3,7 pontos |

Os arquivos brutos estão em `cpu/` (`cpu.txt`, `cpu-otimizado.txt`). Eles também trazem os acordares por segundo do `top` (IDLEW), mas esse número oscila de zero a centenas entre execuções iguais e não serve de conclusão; vale o % de CPU.

Como ler:

- **O ícone parado custa zero.** Em repouso, nenhum formato desenha nem acorda a CPU. Esta conta foi corrigida no meio do ticket: o Orbe tinha um balanço de repouso a 12 quadros por segundo, e custava 4,5% de um núcleo no build Debug (`cpu/cpu-antes-do-ajuste.txt`). Um ícone que fica à vista o dia todo não pode gastar isso com enfeite, então o repouso do Orbe passou a ser uma imagem parada.
- **Gravando, o ícone custa de 3,7 a 5 pontos de um núcleo a 30 quadros por segundo** (cerca de 1,3 ms por quadro), contra 1 a 2% da sessão sozinha. O Redondo e o Timbro são os mais leves; o Orbe pesa mais (gradientes e sombra a cada quadro) e a Pílula e o Quadrado ficam no meio. O `--fake-session` só existe no build Debug; por isso há duas medidas, a do build Debug (sem otimização, um teto) e a do mesmo código compilado com `SWIFT_OPTIMIZATION_LEVEL=-O` (uma estimativa mais próxima do app final). A otimização tirou cerca de 1 ponto da sessão e quase nada do ícone, que gasta o tempo no SwiftUI e no Core Animation, não no nosso desenho. **Se o Instruments mostrar que isso pesa, a primeira alavanca é baixar os 30 quadros para 20** (`IconMotion.frameRate`, uma constante, e um teste): corta um terço sem mudar mais nada, ao preço de barras um pouco menos suaves. Não mexi nisto sem o Instruments e sem os olhos do Kauan.
- **A amplitude não paga por redesenhar o resto:** o contador `icon.frames` do `dump-state` conta os quadros do glifo, e o corpo e o selo não têm contador porque não são reavaliados (a amplitude não passa por `@Observable`).

## Skills, adaptadas ao nativo

- **`animate`** (decidir antes de animar): o ícone fica à vista o dia todo, então o repouso não anima (frequência alta, propósito nenhum). Gravando, a barra e o orbe têm um propósito: **estado** (a captura está viva). A troca de formato na prévia é rara, e entra em 0,22 s (de escala 0,9 para 1, com opacidade); "salvo" é raro e ganha um pulo curto.
- **`emil-design-eng`**: o toque no ícone encolhe a 0,96 em 120 ms, ease-out (a faixa de 0,95 a 0,98, de 100 a 160 ms); nenhuma entrada parte de escala 0 (a prévia entra a partir de 0,9 com opacidade, em 0,22 s); a troca de pose é um fio de opacidade de 0,2 s; Reduzir Movimento tira o que se mexe (escala, barras, pulo) e deixa o fio de opacidade, que ajuda a entender a mudança.
- **`animation-performance`**: só o que muda é redesenhado (o `Canvas` do glifo); o nível de áudio nunca passa por estado observado (o equivalente de escrever no `ref` em vez de no `setState`); o relógio só existe quando a pose se mexe e para quando a prévia sai de vista; nenhuma sombra é animada, exceto a do orbe, que cresce com o raio e por isso mora dentro do `Canvas`. A medida acima responde ao "nunca conclua que está bom numa máquina rápida": ela vale para este Mac (M5) e a conta no Instruments fica para o Kauan.
- **`impeccable`** (modo Operate: janela de ajustes, onde pesam o escaneamento, a consistência e as convenções do Mac): a aba segue a linguagem das outras três da janela (cartões, pílulas e botões de `SettingsComponents`); os cartões têm ícone sobre um pedaço de tela clara, porque o ícone é grafite e some num cartão escuro; "em uso" não é só um ponto verde, o cartão diz o texto **Em uso**; cada cartão é um botão com rótulo e valor para o VoiceOver. O lançador de linha de comando da skill (`impeccable context`) **não foi executado**: ele baixa um executável na primeira vez, e um agente não executa arquivos baixados. A crítica foi feita à mão, com os princípios da skill.

## Desvios e escolhas

- **Sem Figma, em código, com aprovação por captura (D10).** Não havia ferramentas do Figma nesta sessão. As pranchas exportadas estão em `Timbro - Documentação visual/visuais/` e foram usadas para medir barras, formas e legendas. O orbe é o ponto mais subjetivo: a fita é uma pincelada que afina de uma ponta à outra, com um fio claro ao lado, sobre uma esfera cinza com brilho. Confira com a prancha 10.
- **O Figma é claro; a janela de Ajustes do ticket 18 é escura.** A Aparência segue a janela (escura), e os cartões ganham uma faixa de tela clara atrás do ícone, como a miniatura da prévia. O ticket 18 anotou que as pranchas 04 a 07 não estavam à mão; elas estão (e são claras). Vale decidir se a janela inteira muda de tema.
- **Sem o título grande "Aparência".** As outras abas não têm título grande; a aba abre com "Ícone flutuante" no estilo das seções delas.
- **Simular gravação em todos os formatos.** A prancha 04 mostra "Visível sobre a reunião" nas formas clássicas e o botão só nos animados. A prévia simulada vale para os cinco (o ticket pede a amplitude simulada na prévia de cada estilo); as formas clássicas em repouso mostram a legenda da prancha 04.
- **Repouso do Orbe parado**, depois da medida (acima). A prancha 10 mostra o Orbe em repouso como uma pose, não como animação.
- **"Falha" no Redondo, Pílula, Quadrado e Timbro** é a onda ou os traços esmaecidos mais o selo ! (a prancha 10 só desenha a falha do Orbe: "A variante visual do Orbe usa uma marca de atenção"). O Timbro volta ao repouso ao concluir, sem selo, como na prancha 09.
- **O ícone é redimensionado ao trocar de formato** ao redor do centro, e a nova posição é guardada; o painel de controles se ancora no retângulo do ícone (`iconFrame`), não mais num círculo.
- **`debugHit`/`hits`**: o `dump-state` diz onde o mouse responde (centro, borda, canto, fora). Só desenvolvimento.

## O que falta para o Kauan

1. **Instruments** (Time Profiler e Animation Hitches) com o app instalado, gravando uma reunião de verdade, em cada um dos cinco formatos, com o painel recolhido. A conta a conferir: CPU gravando, e quadros perdidos a 30 por segundo. O `top` acima é só uma estimativa.
2. **Gravação de tela** dos cinco formatos gravando, e da pose com Reduzir Movimento ligado em Ajustes do Sistema › Acessibilidade › Tela (o ticket pede isso como evidência; um agente não grava a tela nem muda o ajuste).
3. **Aprovar a comparação com as pranchas 04, 05, 08, 09 e 10**:
   - [ ] Redondo, Pílula e Quadrado em repouso e gravando (prancha 04 e 03)
   - [ ] Orbe, em repouso e nas seis poses (05, 08 e 10)
   - [ ] Timbro, em repouso, nas três amplitudes e nas poses (05, 09 e 10)
   - [ ] A aba Aparência (04 e 05), com o tema escuro da janela
4. Decidir se a janela de Configurações passa a seguir o tema claro das pranchas.

## Como repetir

```bash
make build
build/DerivedData/Build/Products/Debug/Timbro.app/Contents/MacOS/Timbro --render-icons /tmp/icones 2
build/DerivedData/Build/Products/Debug/Timbro.app/Contents/MacOS/Timbro --render-settings /tmp/abas 2
docs/evidencias/17/verificar-fluxo.sh        # fecha qualquer Timbro antes
docs/evidencias/17/medir-cpu.sh              # idem
```

Para a medida otimizada, compile o mesmo código com otimização e aponte o script para ele:

```bash
xcodebuild -project App/Timbro.xcodeproj -scheme Timbro -configuration Debug \
  -destination 'platform=macOS,arch=arm64' -derivedDataPath build/DerivedDataOtimizado \
  -clonedSourcePackagesDirPath build/DerivedData/SourcePackages -disableAutomaticPackageResolution \
  SWIFT_OPTIMIZATION_LEVEL=-O build
TIMBRO_APP=$PWD/build/DerivedDataOtimizado/Build/Products/Debug/Timbro.app/Contents/MacOS/Timbro \
  TIMBRO_CPU_NAME=cpu-otimizado docs/evidencias/17/medir-cpu.sh
```
