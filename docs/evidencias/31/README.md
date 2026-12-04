# Evidências do ticket 31 · Parakeet Ultra com termos preferidos

A prova tem três camadas:

1. testes no `TimbroKit`, com o disco e a rede do Parakeet falsos: os modelos no disco, o download e a migração do v3, o modelo congelado na sessão (também depois de `kill -9`), as janelas do reforço e o texto das Configurações;
2. o Timbro de verdade (build Debug, `--fake-session`) numa cópia isolada, com pesos de mentira;
3. os modelos de verdade (v3, Ultra e CTC), pelo caminho do app, sobre voz sintética.

**Nenhum download pelo botão do app, nenhum som tocado, nenhuma reunião real, nada em `~/Library/Application Support/Timbro`.** O Ultra e o CTC foram baixados uma vez pela API do FluidAudio, só no cache do spike (`~/Library/Application Support/FluidAudio/Models/`).

## WER e tempo: Apple, Parakeet v3 e Ultra

Medido em 4/12 pelo caminho do app (`RealParakeetTests`, "medida: Apple, v3, Ultra e Ultra com termos"), por arquivo, um motor logo depois do outro e com a ordem invertida a cada faixa. Cada motor aqueceu antes numa faixa que não entra na conta. A carga da máquina (média de 1 min) ficou entre **6,2 e 8,1**: outras sessões compilavam e testavam ao mesmo tempo. A tabela crua está em [`motores.md`](motores.md). "Ultra com termos" usa a lista dos termos que o roteiro das faixas diz (Timbro, Markdown, Mac, Firefox, Meet, WhatsApp, Orbe, Figma).

| faixa (sintética, pt-BR) | duração | Apple | Parakeet v3 | Parakeet Ultra | Ultra com termos |
|---|---:|---:|---:|---:|---:|
| 1voz | 79 s | 7,7 % · 1,0 s | 4,7 % · 0,7 s | **2,4 %** · 1,1 s | 1,8 % · 2,1 s |
| 1voz com ruído | 79 s | 10,1 % · 1,0 s | **2,4 %** · 0,7 s | 4,1 % · 0,6 s | 3,0 % · 1,7 s |
| 3 vozes | 77 s | 17,2 % · 1,1 s | **4,7 %** · 1,0 s | 7,1 % · 0,9 s | 7,1 % · 1,7 s |
| 3 vozes com ruído | 77 s | 20,1 % · 0,9 s | 7,7 % · 0,6 s | **7,1 %** · 0,6 s | 5,9 % · 1,8 s |
| longa | 10 min 25 s | 7,1 % · 7,0 s | 5,6 % · 4,0 s | **3,1 %** · 4,6 s | 3,0 % · 8,8 s |
| hora | 1 h 2 min | 6,7 % · 47,8 s | 5,4 % · 27,5 s | **3,0 %** · 27,4 s | 2,8 % · 43,9 s |
| **as seis somadas** | 1 h 18 min | 7,2 % · 58,7 s | 5,4 % · 34,6 s | **3,2 %** · 35,2 s | 2,9 % · 60,1 s |

Cada célula é WER · tempo. Negrito: o menor WER entre os três motores sem termos. A soma é por palavra, então a faixa de uma hora pesa mais.

- **Ultra contra v3, sem termos:** nas quatro faixas curtas, as do roteiro do spike, os dois empatam (5,2 % contra 4,9 % somadas) e cada um ganha em duas. Nas duas longas o Ultra erra bem menos (3,0 % a 3,1 % contra 5,4 % a 5,6 %), no mesmo tempo.
- **Com termos,** o reforço custa uma segunda passada pelo CTC: de 1,6 a 1,9 vez o tempo nas faixas longas (44 s para uma hora de áudio nesta carga).
- Voz sintética não é reunião: serve para comparar os motores entre si, não para prometer um número.

## Ao vivo

A transcrição durante a gravação (ticket 28) é **só da Apple**: o Parakeet, v3 ou Ultra, não tem modo ao vivo no app (o ticket 28 deixou para depois) e transcreve o arquivo inteiro ao parar. Então, para o Parakeet, o texto "ao vivo" não existe: o que o app entrega é a coluna por arquivo acima, e o tempo dela é a espera depois de parar, mais a separação de vozes. Escolhido o Parakeet, o app não liga o transcritor ao vivo (teste "com o Parakeet congelado ao iniciar, nada é transcrito ao vivo").

Para a Apple, o `RealLiveTranscriptionTests` do ticket 28 foi rodado de novo, sem mudança no caminho dela:

| faixa sintética | Apple ao vivo | Apple por arquivo | palavras diferentes | maior desvio de tempo |
|---|---:|---:|---:|---:|
| 1voz | 7,69 % | 7,69 % | 0 | 0 ms |
| 1voz com ruído | 10,06 % | 10,06 % | 0 | 0 ms |
| 3 vozes | 17,16 % | 17,16 % | 0 | 0 ms |
| 3 vozes com ruído | 20,12 % | 20,12 % | 0 | 0 ms |
| longa (625 s) | 7,10 % | 7,10 % | 0 | 0 ms |

Texto e tempos idênticos ao caminho por arquivo, como no ticket 28.

Do parar ao documento, 30 min em duas faixas, com a separação de vozes de verdade, as duas medidas uma logo depois da outra (carga de 9,7 caindo a 4,2):

| caminho | do parar ao documento | transcrição | separação de vozes |
|---|---:|---:|---:|
| Apple ao vivo (padrão) | 34,1 s | 0,1 s | 33,9 s |
| Apple só ao parar | 55,8 s | 27,2 s | 28,5 s |

No Parakeet, a espera é a de "só ao parar": a leitura das faixas mais a separação de vozes. Pela tabela por arquivo (outra rodada, não somar como medida), o Ultra lê uma hora de áudio, as duas faixas de 30 min, em cerca de 27 s, 44 s com termos. Saídas do teste: [`ao-vivo-qualidade.txt`](ao-vivo-qualidade.txt) e [`ao-vivo-espera.txt`](ao-vivo-espera.txt).

## O reforço de termos em pt-BR

Medido em [`prova-vocabulario.md`](prova-vocabulario.md) e **ligado no Ultra**, com o resgate acústico desligado e similaridade mínima de 0,75:

| lista (Ultra, 8 faixas sintéticas) | WER geral | termos | falsos positivos |
|---|---|---|---|
| sem reforço | 10,3 % | 48/116 | 0 |
| certa | 7,2 % | 81/116 | 0 |
| errada (nada dela é dito) | 10,3 % | — | 0 |
| grande (uns 80 nomes) | 7,2 % | 81/116 | 0 |

Passa na regra do ticket (acerta mais termos sem piorar o WER em mais de 0,5 ponto): o WER cai 3,1 pontos. Os padrões do FluidAudio, pensados para inglês, não passariam com uma lista grande: punham no texto 42 nomes que ninguém disse.

## Do v3 ao Ultra, no app

[`verificar-fluxo.sh`](verificar-fluxo.sh) monta uma cópia do Timbro com outro nome de executável, outro identificador e outro prefixo de depuração (os comandos não chegam ao Timbro de quem usa a máquina), com preferências, pasta de trabalho e socket próprios, sem microfone e sem som. Os pesos são pastas de mentira que passam pela migração de verdade.

```bash
make build
```

```bash
docs/evidencias/31/verificar-fluxo.sh
```

As 20 conferências passaram em 4/12 (macOS 27.2.1): [`fluxo-com-falsos/resultado.txt`](fluxo-com-falsos/resultado.txt), com os pedidos que chegaram ao motor ([`pedidos-ao-motor.jsonl`](fluxo-com-falsos/pedidos-ao-motor.jsonl)) e os manifestos das três gravações que importam.

| cenário | o que se vê |
|---|---|
| A · só o v3 no disco | o Parakeet continua escolhível e usa o v3; a tela oferece o Ultra e diz que o v3 não usa os termos |
| B · o download do Ultra falha | a falha vira mensagem, o v3 e a pasta dele ficam |
| C · gravação começa com o v3 e o Ultra chega no meio | o manifesto congelou o v3, as duas faixas saem por ele, sem termos; a pasta do v3 só sai depois de salva |
| D · gravação nova | o manifesto congelou o Ultra, e os termos chegam a ele |
| E · `kill -9` com o v3 congelado e o Ultra já baixado | ao reabrir, a pasta do v3 fica; a recuperação transcreve pelo v3; na abertura seguinte, a pasta sai |
| F · nenhum modelo | o Parakeet é recusado e a sessão sai pela Apple, com o aviso, como no ticket 23 |
| G · capturas | o bloco do motor em claro e escuro, inclusive com o v3 em uso e baixando o Ultra |

Capturas do bloco do motor, em claro e escuro: [`telas/`](telas/). As da janela de verdade, em cada cenário: [`fluxo-com-falsos/janela-real/`](fluxo-com-falsos/janela-real/).

## Como a troca funciona

- **Modelo em uso:** o Ultra, se está no disco (com o CTC) e já carregou, ou se não há v3; senão o v3. O botão **Baixar** traz o que falta do Ultra e do CTC, confere que carregam neste Mac, grava uma marca na pasta do Ultra e só então apaga a pasta do v3.
- **A pasta do v3** só sai se nenhuma gravação que começou com o v3 está por transcrever (gravando, pausada, processando, ou com falha de transcrição ou de exportação). Se alguma segura, sai ao abrir o app ou as Configurações depois.
- **Modelo congelado:** o manifesto ganha `instructions.parakeetModel` ao iniciar (`SessionConfiguration.frozenInstructions`), e o `ParakeetTranscriber` lê o `manifesto.json` ao lado da faixa. Um manifesto do Parakeet sem o campo é de antes deste ticket: v3. `Session.swift` não mudou.
- **Termos:** chegam só ao Ultra, congelados na sessão como o resto das instruções. A faixa é reconhecida inteira e depois conferida em janelas pelo CTC; se o reforço falhar, o texto sai sem ele.

## Tamanho do botão

**Baixar (735 MB)**: 632 314 500 B do `parakeet-ultra-coreml` mais 102 803 869 B do `parakeet-ctc-110m-coreml`, os arquivos que o app baixa, pela API de arquivos do Hugging Face em 4/12/2026, sem baixar ([`tamanho-hf.txt`](tamanho-hf.txt), [`tamanho-hf.py`](tamanho-hf.py)). O que o download pela API do FluidAudio deixou no cache do spike tem exatamente esses bytes.

## Licenças

- **Parakeet Ultra:** o card `moondream/parakeet-ultra` diz CC-BY-4.0 e que é um pós-treino do `nvidia/parakeet-tdt-0.6b-v3` (CC-BY-4.0) com uma cabeça de detecção de fala a mais. O `FluidInference/parakeet-ultra-coreml` diz CC-BY-4.0: convertido para Core ML, com o codificador em 8 bits.
- **Parakeet CTC 110M:** o cabeçalho do card `FluidInference/parakeet-ctc-110m-coreml` diz `cc-by-4.0`, mas a seção "License" do mesmo card diz Apache 2.0. O modelo de origem, `nvidia/parakeet-tdt_ctc-110m`, é CC-BY-4.0, e é essa a licença que **Licenças** mostra.
- **Parakeet TDT 0.6B v3** continua em **Licenças**, para quem o tem.

## Testes

- `make test`: [`make-test.txt`](make-test.txt), 1085 testes do `TimbroKit`, 392 da extensão (2 pulados) e os scripts do host.
- `make lint`: [`make-lint.txt`](make-lint.txt).
- Com os modelos de verdade (opcionais): `RealParakeetTests` e `RealVocabularyBoostTests`, com os comandos no [AGENTS.md](../../../AGENTS.md) ("Do ticket 31"). A saída do `RealParakeetTests` está em [`testes-reais.txt`](testes-reais.txt).

**Testes de tempo instáveis sob carga.** Com outras sessões ocupando o Mac, o `make test` cai em testes antigos que medem o relógio de parede, principalmente "quando o transcritor não acompanha" (ticket 28, limite de 4 s), os de retomada e diagnóstico da organização (ticket 26) e o do disco cheio (ticket 07). O commit base, sem este ticket, cai do mesmo jeito: [`make-test-sob-carga.txt`](make-test-sob-carga.txt) compara os dois em pares. Em série (`swift test --no-parallel`), os 1085 passaram com carga 18; com o Mac folgado, o `make test` passou na primeira rodada.

## O que é do Kauan

1. **O download pelo botão** (**Baixar o Parakeet Ultra (735 MB)** em Configurações › Instruções). Depois dele, a pasta `parakeet-tdt-0.6b-v3` em `~/Library/Application Support/Timbro/Modelos` deve sumir.
2. **A primeira reunião real com o Ultra e os termos:** conferir se os nomes saem certos e se algum termo apareceu onde ninguém o disse.
