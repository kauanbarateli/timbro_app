# 40 · Filtro e nivelamento

**Status:** feito

Contexto: [especificação](../ESPECIFICACAO.md) (seções 6 e 7) · [estudo do VoxtMini](../estudos/voxtmini.md) (seções 2.2 e 4) · [ticket 28](28-transcricao-durante-a-gravacao.md) · [ticket 31](31-parakeet-ultra-com-termos-preferidos.md) · [ticket 33](33-separacao-de-vozes-durante-a-gravacao.md) · [ticket 39](39-corte-de-silencio.md) · [ticket 41](41-cancelamento-de-eco.md) · [backlog](../BACKLOG.md) · [regras para agentes](../../AGENTS.md)

**Por quê.** Hoje a faixa vai crua ao motor, a 16 kHz. Microfone de notebook longe da boca, zumbido de 60 Hz e ronco são comuns em reunião, e o volume da faixa remota varia de pessoa para pessoa. O VoxtMini filtra, nivela e limita uma cópia antes do motor, mas não publica o ganho isolado, e o Parakeet foi treinado com áudio variado: pode não ganhar nada. Por isso a regra é medir antes de ligar.

**O que entrega.** Uma cópia preparada da faixa vai ao motor, com passa-altas, nivelamento da fala e limitador. O CAF gravado nunca muda. Vem ligado por padrão só se a medição passar; senão, fica construído e desligado.

## Desenho

- **Um tipo só no TimbroKit** (`AudioPreparation`, em `Processing/Prep/`), testável com áudio sintético e compartilhado com os tickets 39 e 41. A cadeia: eco → passa-altas → detecção de voz → nível → corte → motor.
- **Passa-altas** Butterworth de 4ª ordem em 80 Hz: dois biquads (RBJ), Q de 0,5412 e 1,3066. Cerca de −16 dB em 50 Hz, −10 dB em 60 Hz e nada acima de 200 Hz.
- **Nivelamento**, um ganho só por arquivo:
  - quadros de 20 ms; o piso de ruído é o percentil 10 dos quadros, sem os de silêncio digital;
  - o nível da fala é a média de potência dos quadros pelo menos 6 dB acima do piso e de −60 dBFS;
  - fala abaixo de −23 dBFS sobe até −23, no máximo +12 dB, sem levantar o piso acima de −50 dBFS;
  - fala acima de −12 dBFS desce em direção a −12, no máximo −6 dB;
  - ganho de menos de 0,5 dB não se aplica; sem fala, nada muda.
- **Limitador** de pico em −1 dBFS: ataque instantâneo e soltura de 50 ms.
- **Só na cópia.** A cópia vai para a pasta da sessão e some depois que o motor a lê.
- **Ligação:** `defaults write com.kauanbarateli.timbro processing.audioPrep.filter -bool true|false`.
- **Caminho ao vivo** (Apple ao vivo do ticket 28, vozes do 33): só entra se for barato e ajudar na medida.

**Bloqueado por.** O [backlog](../BACKLOG.md) põe o 36 (avaliação versionada) antes. Por decisão do orquestrador (05/12), o 36 anda ao mesmo tempo em outra sessão, e este ticket mede com o próprio roteiro, que o orquestrador pode levar ao `make eval`. **Trilha 1 · AFK · 1 dia.** **Toca:** `TimbroKit/Processing` (o preparo novo), `Session.swift` (só o ponto que entrega a faixa ao motor), `Settings/Preferences.swift` (as chaves), `DebugFakes.swift` e `dump-state`. Nenhuma tela de Configurações.

## Medição (antes de construir) e regra, fixadas antes de medir

- **Material:** só sintético. As faixas de `~/TimbroProvas/A2/sintetico` e as de `docs/evidencias/40/gerar-material.py` em `~/TimbroProvas/39/`: vozes novas do `say` (com `-o`, sem tocar som), fala a −35 dBFS, zumbido de 60 Hz, ruído a −45 dBFS e a combinação das três.
- **Motores:** Parakeet Ultra e Apple por arquivo, e a separação de vozes do ticket 33 para ver o efeito nos grupos.
- **Conjuntos:** *limpo* (as faixas sem degradação) e *degradado* (todas as variantes degradadas). O WER de um conjunto é a soma dos erros sobre a soma das palavras da referência.
- **Regra:** liga por padrão se, **nos dois motores**, o WER do degradado melhora pelo menos **5% relativo** e o do limpo não piora mais que **0,3 ponto**.
- **Ao vivo:** medido só se o por arquivo passar, ou se o custo for desprezível.

## Critérios de aceite

- [x] As medições ficam em [docs/evidencias/40/medicoes.md](../evidencias/40/medicoes.md): método, máquina, números e decisão.
- [x] O passa-altas, o nivelamento e o limitador têm testes com sinais sintéticos: a resposta em frequência, as regras do ganho e o teto de −1 dBFS.
- [x] O CAF gravado não muda, e a cópia some depois do motor.
- [x] O padrão segue a regra, e `processing.audioPrep.filter` o troca.
- [x] O modo falso e os roteiros continuam funcionando; `dump-state` e `pedidos-ao-motor.jsonl` dizem quais preparos rodaram.
- [x] `make test` e `make lint` passam.

## Resultado (05/12)

- **Medida:** não passou. No degradado, o filtro melhora o Parakeet Ultra em 2,8% relativo (pedia 5%) e piora a Apple em 3,5%; no limpo, piora o Ultra em 0,9 ponto (pedia no máximo 0,3). **Construído e desligado por padrão.**
- **Custo:** cerca de 0,2 ms de preparo por segundo de áudio (0,12 s numa faixa de 10 min); o tempo do motor não muda.
- **Ao vivo:** não integrado, porque o por arquivo não ajuda.
- **O que ficou:** `AudioPreparation` (passa-altas, nivelamento e limitador) na cópia que vai ao motor por arquivo, ao resto depois do ao vivo, à recuperação e à nuvem; a faixa gravada não muda; um passo que falha é pulado.
- **Para o `make eval` (ticket 36):** a coluna "com filtro" é um `EvalPreparation` que chama `AudioPreparation(filter: true).prepare(track:in:)` por faixa e entrega `prepared.url`.

## Evidência

`docs/evidencias/40/`: o gerador do material sintético (que também faz o dos tickets 39 e 41), as medidas e `verificar-fluxo.sh`, que roda uma cópia isolada do app com `--fake-session`: desligado, o motor lê as faixas gravadas; ligado, lê as cópias, inclusive ao **Transcrever de novo** com a Apple e o Parakeet, e as faixas gravadas não mudam (`fluxo-com-falsos/resultado.txt`). Nenhum áudio de reunião real.

**Não verificado:** a primeira reunião real com o filtro ligado, que é do Kauan (ele vem desligado).
