# 31 · Parakeet Ultra com termos preferidos

**Status:** feito, menos o download real pelo botão do app, que é do Kauan. Evidência em [docs/evidencias/31/README.md](../evidencias/31/README.md).

Contexto: [especificação](../ESPECIFICACAO.md) (seção 4.1) · [ticket 23](23-motor-parakeet.md) · [ticket 28](28-transcricao-durante-a-gravacao.md) · [backlog](../BACKLOG.md) · [glossário](../../CONTEXT.md) · [regras para agentes](../../AGENTS.md)

**Por quê.** O motor Parakeet do app é o `parakeet-tdt-0.6b-v3` (ticket 23), que baixa 469 MB e ignora os **Nomes e termos preferidos**. A própria tela diz: "Não usa o idioma nem os termos preferidos." O FluidAudio 0.18.5, que já é a dependência fixada, traz duas melhorias que não pedem biblioteca nova:

- **Parakeet Ultra** (`AsrModelVersion.ultra`, repositório `FluidInference/parakeet-ultra-coreml`, documentado em `Documentation/ASR/ParakeetUltra.md` do checkout do FluidAudio). É um pós-treino do v3 com a mesma arquitetura, os mesmos 25 idiomas e o mesmo tokenizador. Na medida do FluidAudio (FLEURS, 24 idiomas × 100 frases), ganha do v3 em todos: média de 11,67% de WER contra 14,81%, na mesma velocidade. O codificador é int8 e a pasta do modelo tem cerca de 630 MB.
- **Reforço de vocabulário por CTC** (`Documentation/ASR/CustomVocabulary.md`, "Approach 2", um codificador CTC 110M separado de cerca de 100 MB). Ele dá peso às palavras de uma lista sem treinar de novo. As notas de ajuste do FluidAudio são todas em inglês: em pt-BR, falta provar.

**O que entrega.** Quem escolhe o Parakeet passa a usar o Ultra, com menos erros na mesma velocidade. Se a prova em pt-BR mostrar ganho, os **Nomes e termos preferidos** também valem no Parakeet. Quem já tem o v3 baixado não fica sem motor.

## Desenho

- **Troca do modelo.** `.v3` vira `.ultra` em `ParakeetModels` (existência, download, tamanho), `ParakeetTranscriber` (`AsrModels.loadLocal`) e onde mais o v3 aparecer (`ModelInstallation`, o modo ao vivo do ticket 28, o Parakeet falso de `DebugFakes.swift`). O tamanho mostrado no botão vem da soma real dos arquivos do repositório no Hugging Face, arredondada, conferida por uma leitura da API de arquivos, sem baixar.
- **Migração de quem tem o v3** (o Kauan tem o v3 em `~/Library/Application Support/Timbro/Modelos/parakeet-tdt-0.6b-v3`):
  - Enquanto o Ultra não estiver no disco, o v3 instalado continua sendo usado, e a tela oferece **Baixar o Parakeet Ultra**. Nenhuma reunião cai para um motor pior sem aviso.
  - Depois que o download do Ultra conclui e o modelo carrega, a pasta do v3 é apagada: é cache do app.
  - Uma sessão já começada termina com o modelo com que começou. O motor fica congelado na sessão, como hoje (ticket 23).
- **Termos preferidos no Parakeet**, com o CTC do FluidAudio, atrás de uma prova:
  1. Faça uma prova em pt-BR com as faixas sintéticas de `~/TimbroProvas/A2/sintetico` e uma lista de termos que aparecem nelas: nomes próprios, empresas, jargão.
  2. Compare, com e sem reforço: o WER geral, o acerto dos termos da lista e os falsos positivos, isto é, termos da lista que entram onde ninguém os disse.
  3. **Só liga no app se melhorar o acerto dos termos sem piorar o WER geral em mais de 0,5 ponto.** Se não ajudar, fica desligado, o texto da tela continua honesto e a medida vai para a evidência.
  4. O modelo CTC baixa junto com o Ultra, pelo mesmo botão e no mesmo tamanho somado.
  5. A lista vem de `LocalInstructions.vocabulary`, congelada na sessão como hoje.
- **Medida de qualidade.** WER das faixas sintéticas com Apple, Parakeet v3 e Parakeet Ultra, por arquivo e ao vivo (ticket 28), e o tempo de cada um. Vale para o teste opcional `RealParakeetTests` e para a medida do ticket 28 (`RealLive`).
- **Download para medir.** O download real pelo botão do app é do Kauan. Para a medida, baixe o Ultra e o CTC uma vez, pela API do FluidAudio, no cache do spike (`~/Library/Application Support/FluidAudio/Models/`), nunca em `~/Library/Application Support/Timbro/Modelos`. A licença do Ultra (o card `moondream/parakeet-ultra` e o do `FluidInference/parakeet-ultra-coreml`) é conferida e vai para **Licenças**.
- **Configurações.** Mude só os textos do bloco do motor em `InstructionsTab.swift`:
  - o nome "Parakeet Ultra";
  - o tamanho;
  - a nota sobre idioma e termos;
  - a oferta de migração.

  O ticket 35 refaz a janela ao mesmo tempo e herda esses textos: não mexa no resto da aba.

**Bloqueado por.** 23 e 28 (feitos). **Trilha 2 · AFK · 1,5 dia.** **Toca:** `TimbroKit/Processing` (`ParakeetModels`, `ParakeetTranscriber`, `ParakeetSegmenter`, `ModelInstallation`, `TranscriptionEngine` se precisar), o Parakeet falso de `DebugFakes.swift`, o bloco do motor de `InstructionsTab.swift` e **Licenças**. **Não toca** `Session.swift`, o diarizador, nem a estrutura das Configurações: os tickets 33 e 35 andam ao mesmo tempo.

## Critérios de aceite

- [x] Com o Parakeet escolhido e o Ultra no disco, a transcrição por arquivo e a ao vivo usam o Ultra. Testes com o Parakeet falso e o teste opcional real. **O Parakeet não tem modo ao vivo no app** (o ticket 28 deixou para depois): com ele, o texto sai do arquivo ao parar, pelo Ultra.
- [x] Com só o v3 no disco, a sessão usa o v3 e a tela oferece o Ultra. Depois do download do Ultra (falso), a pasta do v3 some. Com nenhum dos dois, o comportamento é o do ticket 23: o Parakeet é recusado e o app volta à Apple.
- [x] Uma sessão começada com o v3 termina com o v3, mesmo que o Ultra chegue no meio, e depois de `kill -9` com recuperação.
- [x] O tamanho do botão confere com a soma dos arquivos do repositório.
- [x] O WER de Apple, v3 e Ultra nas faixas sintéticas, por arquivo e ao vivo, e o tempo de cada um ficam registrados. Ao vivo só existe para a Apple.
- [x] O reforço de termos em pt-BR fica medido (WER geral, acerto dos termos, falsos positivos) e ligado só se passar na regra do desenho. Ligado: a lista chega ao motor, congelada na sessão, e o texto da tela diz que o Parakeet usa os termos. Desligado: o texto continua dizendo que não usa.
- [x] **Licenças** traz o Ultra (e o CTC, se ligado).
- [x] `make test` e `make lint` passam.
- [ ] **O download real pelo botão do app é do Kauan.**

## Resultado (04/12)

- **O Parakeet agora é o Ultra**, por arquivo. Quem só tem o v3 continua nele, com a oferta **Baixar o Parakeet Ultra (735 MB)**; o botão traz o Ultra e o CTC, confere que carregam e só então apaga a pasta do v3. Uma gravação começada com o v3 termina com ele, também depois de `kill -9`: o modelo fica congelado no manifesto, sem mexer em `Session.swift`.
- **Ao vivo:** o Parakeet não tem modo ao vivo no app. A transcrição durante a gravação continua sendo só da Apple.
- **WER (voz sintética, seis faixas somadas):** Apple 7,2 %, v3 5,4 %, Ultra 3,2 %, Ultra com termos 2,9 %, com o Ultra no mesmo tempo do v3. Nas quatro faixas curtas, sozinhas, Ultra e v3 empatam (5,2 % contra 4,9 %); a diferença vem das duas longas.
- **Termos preferidos: ligados no Ultra,** com o resgate acústico do FluidAudio desligado e similaridade mínima de 0,75. Nas oito faixas da prova, o WER caiu de 10,3 % para 7,2 % e os termos certos subiram de 48 para 81 de 116, sem falso positivo, também com uma lista de uns 80 nomes. Os padrões do FluidAudio não passariam: com lista grande, punham no texto 42 nomes que ninguém disse. O v3 de quem ainda não baixou o Ultra não usa os termos, e a tela diz isso.
- **Fica para o Kauan:** o download real pelo botão e a primeira reunião real com o Ultra e os termos.
- **`make test` e `make lint` passam.** Com outras sessões ocupando o Mac, testes antigos que medem o relógio caem, no commit base também ([evidência](../evidencias/31/make-test-sob-carga.txt)).
- **Fora do ticket:** `site/index.html` ainda fala em "Parakeet v3" e "469 MB"; muda na próxima publicação.

## Evidência

`docs/evidencias/31/`: a tabela de WER e de tempo, a prova do vocabulário (com a lista de termos usada, sintética), as capturas do bloco do motor (claro e escuro) e `make test` e `make lint`. Nenhum áudio nem texto de reunião real.
