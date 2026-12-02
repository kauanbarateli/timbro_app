# Evidências do ticket 09 · Separar participantes

O agente trabalhou com o Kauan dormindo: **sem permissões do macOS, sem microfone, sem áudio do sistema, sem Reconhecimento de Fala e sem rede nos testes**. Por isso **a evidência que o ticket pede, o `.md` de uma call real de 3 pessoas, ainda não existe**. Ela é o roteiro no fim deste arquivo. Também **não foi rodado o download real do modelo** (veja "O que não foi verificado"). O resto foi verificado pelos arquivos desta pasta.

## O que está aqui

| Arquivo | O que prova |
|---|---|
| `make-test.txt` | `make test` com exit 0: 271 testes do `TimbroKit` (Swift Testing, nenhum baixa modelo nem usa rede) e 217 da extensão (vitest). Os 3 testes do modelo real aparecem como "skipped": só rodam com variável de ambiente. |
| `modelo-real.txt` | Os 3 testes opcionais com o FluidAudio 0.18.5 e o modelo que o spike deixou em cache, sobre as 3 vozes do `say` da prova A2: 3 grupos, e cada pessoa da verdade vira um só Participante. |
| `3vozes-sinteticas.md` | O Markdown que a montagem escreveu a partir da diarização real, com as falas combinadas da verdade da prova (textos "Fala N", não é fala real). 3 Participantes, numerados pela ordem da primeira fala. |
| `sem-rede.txt` | Os mesmos testes mais os do modelo (pasta e download explícito), dentro de `sandbox-exec` com `(deny network*)`. O `curl` do mesmo sandbox não resolve o host, o de fora devolve 200. |
| `telas/` | O painel desenhado fora da tela em 2x (`Timbro --render-states`): `01` controles sem origem (inalterados), `14` nome e modelo, `15` baixando, `16` falha no download, `17` controles com nome, `18` preparando com a etapa "Separando as vozes", `19` salvo com a nota de que as vozes não foram separadas. |
| `verificar-fluxo.sh` e `fluxo-com-falsos/` | O app inteiro com `--fake-session` (fontes, permissão, transcrição, diarizador, modelo e pastas falsos): `saida.txt`, um JSON de estado por passo e o `.md` de cada gravação. |

Nada aqui é áudio, transcrição ou sinal de reunião real. As falas são fixtures sintéticas.

## O que a verificação prova

**Pelos testes do `TimbroKit`** (`VoiceAssemblyTests`, `SessionVoicesTests`, `DiarizationModelsTests`):

- **Sessão → Markdown com 3 vozes:** arquivo-ouro `reuniao-tres-participantes.md`, com **Você** e **Participante 1, 2 e 3** numerados pela ordem da primeira fala (o diarizador falso chama o primeiro a falar de "S2"; o `.md` o chama de Participante 1), `falantes: [Você, Participante 1, Participante 2, Participante 3]`, e as marcas `[falas sobrepostas]`.
- **Só a faixa remota é diarizada**; microfone sozinho e faixa remota sem fala transcrita nem chamam o diarizador.
- **Etapas reais do painel:** `transcribing`, `separatingVoices`, `writingMarkdown`, nessa ordem; sem diarizador, não há a etapa do meio.
- **Turnos guardados** em `turnos-de-voz.json` na pasta da sessão (reprocessar sem diarizar de novo) e **as marcas de revisão** (`uncertainVoice`, `overlap`) em `documento.json`, para o ticket 10.
- **Sem modelo ou com falha, a sessão não falha**: sai como antes, com Participante 1, e a nota "As vozes não foram separadas: o modelo ainda não foi baixado." (ou o motivo da falha) aparece no painel de resultado e some quando ele fecha.
- **Chamada individual:** com um só grupo remoto o nome informado vale para toda a fala remota; com três vozes ele não vai para ninguém.
- **Pasta do modelo:** instalado só com todos os arquivos; `install` com tudo no lugar não faz nada e não precisa de rede; sem o modelo, `diarize` falha com `modelMissing` sem criar a pasta; pasta corrompida não dispara download (o FluidAudio a descarta e o painel volta a oferecer **Baixar**).

### Regras da montagem (`VoiceAssembly`)

| Situação | O que o `.md` faz |
|---|---|
| Trecho dentro de um turno | Vai para o grupo do turno de **maior sobreposição**. |
| Trecho com tempo por palavra que cruza dois turnos | Divide na fronteira: cada pedaço vai para o seu grupo. Sem tempo por palavra (ou tempo que não bate com o texto), não divide. |
| Duas vozes juntas por mais de 0,25 s | Fica com o grupo de maior sobreposição e leva `[falas sobrepostas]` (`Flag.overlap`). |
| Trecho sem nenhum turno por baixo (o diarizador descarta turnos de menos de 1,2 s, como "Sim.") | Herda o grupo do turno **mais próximo** (o anterior, no empate) e leva `Flag.uncertainVoice`, que **só vai para o `documento.json`**, não aparece no `.md`. **Desvio da proposta de 1 s:** vale para qualquer distância, para o texto nunca se perder e nenhum grupo ser inventado. |
| Sem tempo por palavra, trecho que cobre duas vozes em sequência | Fica com a maior; leva `uncertainVoice` se a menor cobre 0,5 s ou mais. |
| Mesma voz, mesma marca e menos de 2 s entre duas falas seguidas | As falas se juntam, também com o **Você**. |
| Numeração | Participante 1, 2 e 3 pela ordem da primeira fala de cada voz. |
| Diarizador sem turnos | Tudo vira Participante 1, como antes do ticket. |

### Pelo `verificar-fluxo.sh` (o app de verdade com `--fake-session`)

- **A, modelo não baixado:** o painel mostra o campo do nome e a linha "Modelo de vozes não baixado · Baixar (21 MB)" (317×242); grava; a sessão **não falha** e o painel de resultado diz "As vozes não foram separadas: o modelo ainda não foi baixado."; o `.md` sai com Participante 1 e a pasta da sessão **não** ganha `turnos-de-voz.json`.
- **B, Baixar:** o clique roda o "download" falso (cinco passos), a linha some (317×219), a gravação passa por `transcribing → separatingVoices` (a leitura do estado a cada 0,2 s pode perder a etapa `writingMarkdown`, que o teste unitário garante), o `.md` sai com Participante 1 e 2 e a pasta da sessão ganha `turnos-de-voz.json`.
- **C, chamada individual:** uma voz e o nome "Bernardo": todas as falas remotas saem como Bernardo, `falantes: [Você, Bernardo]`; ao fechar o painel, o campo volta vazio.
- **D, só o microfone:** nenhuma etapa de separar vozes.

## Quanto o FluidAudio acrescenta ao app (MB de 1 048 576 bytes)

| Medida | Antes | Depois | Diferença |
|---|---|---|---|
| Release, `Timbro.app` (bundle) | 4,08 MB | 18,96 MB | **+14,9 MB** |
| Release, binário `Contents/MacOS/Timbro` | 2,26 MB | 9,75 MB | +7,5 MB |
| Release, `Contents/Helpers/timbro-bridge` | 1,38 MB | 8,78 MB | **+7,4 MB** |
| Debug, bundle | 6,64 MB | 33,42 MB | +26,8 MB |
| Modelo de vozes (baixado à parte, fora do app) | | 21 MB | |

O FluidAudio entra por **ligação estática** no `TimbroKit`. O `timbro-bridge` também liga o `TimbroKit`, então **leva uma cópia dos 7,4 MB sem nunca diarizar**. Separar o que a ponte usa do que a diarização usa (dois produtos no `Package.swift`) tira esses 7,4 MB; fica como proposta, porque mexe no `Package.swift` e nos alvos do `project.yml`, em conflito provável com os tickets 07 e 13.

Memória e tempo, da prova A2 (`docs/provas/RESULTADOS-A2.md`): cerca de 0,005 do tempo real, pico de 673 a 863 MB. Com as 3 vozes do `say`, o modelo real acerta 89,8% da fala no grupo certo.

## Separação real pelo tap (02/12, 09h17 a 09h23)

O Kauan baixou o modelo pelo botão **Baixar (21 MB)** às 09h10: os sete arquivos estão em `~/Library/Application Support/Timbro/Modelos/speaker-diarization`. Em seguida, o orquestrador gravou com o Timbro da `main`, aberto pelo `open`, com o tap e o Parakeet.

- **A faixa sintética `3vozes`, com gabarito.** Ela tocou num tocador próprio (um `.app` mínimo com bundle ID próprio), escolhido como origem por `timbro-debug.swift session choose-app:<bundle ID>`. Assim o som não se mistura com o Firefox de quem usa a máquina. Resultado:
  - 3 grupos e 13 turnos de voz;
  - 91,1% da fala do gabarito no grupo certo, 0% no errado e 8,9% sem grupo (os turnos curtos, como no spike, que deu 89,8%);
  - no `.md`, **Participante 1**, **2** e **3**.

  O atraso da faixa dentro da gravação foi estimado pelo melhor alinhamento com o gabarito (3,65 s). A lacuna `startup` de 4,1 s é o tempo até o tocador começar a tocar.
- **2 minutos de uma reunião real no Meet (Firefox).** Tudo saiu num grupo só, com 5 turnos e 363 palavras de **Participante 1**. O Kauan lembra de uma pessoa falando, mas podem ter sido duas: o resultado é **inconclusivo**. A pasta da sessão foi apagada ao dispensar (**Manter áudio** desligado), então não dá para refazer a separação nesse trecho. Só as contagens ficam aqui; o `.md` está em `~/TimbroProvas/tap/`.
- **A faixa `3vozes-sobreposicao`** foi interrompida no meio: o som do tocador saía no fone do Kauan, que estava na reunião. A pasta da sessão interrompida foi apagada.

**Os testes que tocam som saem na saída do Mac.** Com fones, quem ouve é a pessoa na frente do Mac. Não rode durante uma reunião, e avise antes.

## O que não foi verificado

- **O download de verdade** pelos testes e fluxos: `DiarizationModels.install` chama `ModelHub.download` do FluidAudio, e nenhum teste abriu a rede. O primeiro download real foi o do Kauan, às 09h10 de 02/12 (seção acima).
- **Digitar no campo do nome.** O painel não é uma janela "ativa" (não rouba o foco do Firefox ou do Meet). `ControlsPanel.allowsKey` liga o teclado só quando a linha do nome existe, mas só dá para ver se digitar funciona com o painel aberto sobre o Firefox, no Mac de verdade.
- **O tempo por palavra do `SpeechTranscriber` da Apple.** `AppleSpeechTranscriber.words(in:)` lê `audioTimeRange` de cada trecho do texto atribuído, mas nunca rodou com o motor real (pede Reconhecimento de Fala). A montagem usa o tempo por palavra só se as palavras juntas dão o texto do trecho; senão ignora, e o trecho cai na regra de maior sobreposição.
- **A deduplicação de eco**, que espera o resultado da call da prova A (o ticket pede "se a Prova A mostrou vazamento").
- **Os diálogos do macOS**, a transcrição real, a ponte com a extensão.

## Para o Kauan conferir

**1. Uma call de 3 pessoas** (Meet no Firefox, ou WhatsApp). O que vai para o git é só o resultado, nunca áudio, `.md` ou transcrição real: guarde tudo em `~/TimbroProvas/09/`.

1. **Fones de ouvido.** Sem fones, o microfone capta as outras vozes pelo alto-falante (eco), e o ticket de deduplicação ainda não existe: o resultado sairia pior que o do app.
2. `make run`. Clique no ícone, escolha o **Firefox** (ou **WhatsApp**) no chip **Áudio da reunião**. Aparecem a linha **Nome da outra pessoa (chamada individual)** e **Modelo de vozes não baixado · Baixar (21 MB)**.
3. Com a rede ligada, clique **Baixar (21 MB)** **uma vez**. A linha vira "Baixando o modelo… N%" e some. Se virar "Falha ao baixar o modelo", anote o texto e clique em **Tentar de novo**. Depois, para provar o "sem rede", desligue o Wi-Fi.
4. Entre na call com duas pessoas. **Deixe o campo do nome vazio** (com 3 vozes ele é ignorado). Confira se dá para **digitar nele** com o Firefox em frente: anote o resultado, é o ponto não verificado acima.
5. **Iniciar gravação.** Conversem uns 3 minutos, **uma pessoa de cada vez**, e cada uma com pelo menos duas falas de uns 10 s. Inclua: um "sim" ou "uhum" curto, solto, de cada pessoa (trecho sem turno, vira `uncertainVoice`), e **uns 3 s com duas pessoas falando juntas**.
6. **Encerrar gravação.** Veja as etapas "Transcrevendo…" e "Separando as vozes…" e o `.md` salvo.
7. Abra o `.md` e confira, **anotando só as contagens**:
   - os participantes remotos aparecem como **Participante 1, 2 e 3** pela ordem de quem falou primeiro? Pessoas demais ou de menos é o erro que importa;
   - as falas longas estão com a pessoa certa? Quantas de quantas;
   - os "sim" curtos estão com a pessoa certa ou com a vizinha (não aparecem marcados no `.md`: a marca `uncertainVoice` está no `documento.json`);
   - o trecho com duas pessoas juntas saiu com `[falas sobrepostas]`?
   - o seu eco aparece como fala de um Participante? Se sim, a deduplicação do ticket 09 passa a valer (anote quantas falas).
8. Uma segunda gravação, **chamada individual**: com uma pessoa só, digite o nome no campo antes de gravar. O `.md` precisa ter `falantes: [Você, <nome>]` e todas as falas remotas com o nome.
9. Com o Wi-Fi desligado, grave de novo (30 s bastam): tem de separar igual, sem pedir rede.

Guarde o `.md` e os números em `~/TimbroProvas/09/`. Para o git, traga só o resultado, por exemplo: "3 pessoas, 3 grupos; 18 de 20 falas longas certas; 2 de 4 'sim' trocados; sobreposição marcada; eco: 0 falas".

### Para repetir os testes do modelo real (opcionais, nunca no `make test`)

```bash
TIMBRO_DIARIZATION_MODELS="$HOME/Library/Application Support/FluidAudio/Models" \
TIMBRO_DIARIZATION_AUDIO="$HOME/TimbroProvas/A2/sintetico/3vozes.caf" \
TIMBRO_DIARIZATION_TRUTH="$HOME/TimbroProvas/A2/sintetico/3vozes.verdade.json" \
swift test --package-path Packages/TimbroKit --filter RealDiarization
```

`TIMBRO_DIARIZATION_DUMP=arquivo.md` guarda o Markdown que a montagem escreveu. Com a pasta de modelos em outro lugar, `TIMBRO_DIARIZATION_MODELS` aponta para a pasta que **contém** `speaker-diarization/`.

### Para repetir o fluxo com falsos

```bash
docs/evidencias/09/verificar-fluxo.sh
```

Antes, feche qualquer Timbro aberto: as notificações de depuração chegam a todos.
