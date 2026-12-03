# 27 · Ícone ao transmitir a tela

**Status:** a fazer

Contexto: [ticket 17](17-icones-flutuantes-e-aparencia.md) (ícones) · [ticket 19](19-acessibilidade-e-acabamento.md) (monitores e Spaces) · [backlog](../BACKLOG.md) · [glossário](../../CONTEXT.md) · [regras para agentes](../../AGENTS.md)

**Por quê.** Em 03/12, por volta das 14h, numa reunião real gravada com o formato **Timbro**, o Kauan transmitia a tela para outra tela e achou estranho o comportamento do ícone flutuante. Ele mandou uma captura e pediu para verificar depois, sem mexer no app em uso. O sintoma exato ainda precisa ser confirmado com ele (primeiro critério abaixo).

**O que já se sabe (conferido só lendo arquivos, sem tocar no app).**

- A gravação estava sã: as duas faixas cresciam a cada segundo, as duas tinham som nos 10 minutos medidos (a remota em silêncio 11% do tempo, o normal numa reunião), os sinais do Meet chegavam e o manifesto dizia `recording`.
- O microfone não captava o som da reunião: a correlação dos envelopes entre as faixas no último minuto foi 0,05.
- Na captura, o ícone estava na pose de gravação, com as duas barras altas (como os quadros de 70 a 90% em `docs/evidencias/17/quadros/07-amplitude-timbro.png`), e não na de repouso.

**Hipóteses a verificar.**

1. **O ícone aparece no que é transmitido.** O `FloatingIconPanel` (e o `ControlsPanel`) não define `sharingType`, então entra em qualquer captura de tela: o compartilhamento do Meet, o espelhamento, o AirPlay. Quem assiste vê o ícone por cima do conteúdo. Verificar se `sharingType = .none` tira o ícone da transmissão no macOS 27. O ScreenCaptureKit das versões recentes pode ignorar isso, então meça; não suponha. Se der para esconder, mostrar ou não aos participantes que a reunião está sendo gravada é decisão do Kauan.
2. **O ícone para de acompanhar a voz, ou vai para a tela errada, ao transmitir.** O relógio do ícone é um `TimelineView(.animation)`, preso à tela onde a janela está. Espelhar, estender ou mandar a tela por AirPlay muda as telas (`didChangeScreenParameters`), e o quadro pode congelar no último nível ou o ícone pode mudar de lugar. O ícone flutuante não pausa por oclusão (isso é só da prévia da aba Aparência), então um ícone parado aponta para o relógio da tela.
3. **A pose mostrada não bate com a sessão.** Comparar `icon.pose` e `session.state` do `dump-state` durante a transmissão.

**Bloqueado por.** 17 e 19 (feitos). **Trilha 2 · HITL · 0,5 dia.** **Toca:** `App/Sources/Timbro/FloatingIcon` (painel, relógio e posição do ícone) e, se a hipótese 1 for adiante, a janela do `ControlsPanel`. Não toca `TimbroKit` nem a gravação.

## Critérios de aceite

- [ ] O sintoma confirmado com o Kauan: o ícone aparece na transmissão, fica parado, muda de tela, mostra a pose errada, ou outra coisa.
- [ ] A causa encontrada, com evidência: captura, `dump-state` (`icon.frames`, `clockRate`, `pose`, `screens`) e o log.
- [ ] A correção, com teste onde der, ou a decisão registrada (por exemplo, manter o ícone visível na transmissão).
- [ ] A gravação continua igual: nenhuma mudança em captura, faixas ou sinais.

## Como verificar

- Numa cópia isolada do app (`docs/evidencias/19/isolar.sh`), com `--fake-session` e sem tocar som: a regra de não rodar teste com áudio durante uma reunião do Kauan vale aqui.
- `timbro-debug.swift screens …` simula ligar e desligar monitores. O espelhamento e o AirPlay de verdade, e o compartilhamento de tela no Meet, são do Kauan (HITL).
- Para a hipótese 1, um teste com ScreenCaptureKit numa janela de teste mede se o ícone sai na captura com e sem `sharingType = .none`.

## Evidência

`docs/evidencias/27/`: o sintoma confirmado, as capturas e o `dump-state` antes e depois, e `make test` e `make lint`. Nenhuma captura de reunião ou de tela real com conteúdo de outras pessoas entra no git.
